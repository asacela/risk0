#!/bin/bash
# Self-check for eval.sh. Builds a throwaway $RISK0 with two eval-covered skills (cr, fix) and a stub
# `claude`, so nothing here calls the real CLI or spends money. Run: toolbox/scripts/eval.test.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pass=0; fails=0
ok() { pass=$((pass + 1)); }
bad() { echo "FAIL: $*"; fails=$((fails + 1)); }
has() { grep -qE -- "$2" <<<"$1" && ok || bad "$3 (wanted /$2/ in: $1)"; }
lacks() { grep -qE -- "$2" <<<"$1" && bad "$3 (did not want /$2/ in: $1)" || ok; }

# Fake $RISK0: two skills with cases, one without, committed so --changed has history.
R=$(mktemp -d)
mkdir -p "$R/.claude/skills/cr" "$R/.claude/skills/fix" "$R/.claude/skills/log" "$R/.claude/evals/_fixture" \
  "$R/.claude/evals/cr-01-a" "$R/.claude/evals/cr-02-b" "$R/.claude/evals/fix-01-c" "$R/toolbox/journal"
for f in .claude/skills/cr/SKILL.md .claude/skills/fix/SKILL.md .claude/skills/log/SKILL.md \
  .claude/skills/WORKFLOW.md AGENTS.md .claude/evals/_fixture/make-repo.sh .claude/evals/cr-02-b/case.yaml; do echo v1 > "$R/$f"; done
git -C "$R" init -q -b main && git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t commit -qm base
change() { echo v2 >> "$R/$1"; git -C "$R" -c user.name=t -c user.email=t@t commit -qam "touch $1"; }

# Fake installed ponytail, so eval.sh can vendor it.
P=$(mktemp -d); mkdir -p "$P/ponytail/.claude-plugin"; echo '{"name":"ponytail"}' > "$P/ponytail/.claude-plugin/plugin.json"
export EVAL_PONYTAIL_DIR="$P/ponytail" RISK0="$R"
run() { "$here/eval.sh" "$@" 2>&1; }

# Selection (dry run prints the command, runs nothing)
out=$(run --dry-run);            has "$out" '--tag cr fix' "no args: every skill with cases"
                                 lacks "$out" 'log' "no args: skills without cases are skipped"
out=$(run --dry-run fix);        has "$out" '--tag fix$' "named skill only"
out=$(run --dry-run nope);       has "$out" 'no eval cases for: nope' "unknown skill is reported"
change .claude/skills/fix/SKILL.md
out=$(run --dry-run --changed HEAD~1..HEAD); has "$out" '--tag fix$' "--changed: only the changed skill"
change .claude/evals/cr-02-b/case.yaml
out=$(run --dry-run --changed HEAD~1..HEAD); has "$out" '--tag cr$' "--changed: an edited case selects its skill"
change .claude/skills/WORKFLOW.md
out=$(run --dry-run --changed HEAD~1..HEAD); has "$out" '--tag cr fix' "--changed: WORKFLOW.md selects all"
change AGENTS.md
out=$(run --dry-run --changed HEAD~1..HEAD); has "$out" '--tag cr fix' "--changed: AGENTS.md selects all"
change .claude/skills/log/SKILL.md
out=$(run --dry-run --changed HEAD~1..HEAD); rc=$?
has "$out" 'no eval-covered skill changed' "--changed: unrelated change runs nothing"; [ $rc -eq 0 ] && ok || bad "unrelated change exits 0"

# Flags that carry decisions: pass bar, cost cap, local reports, tool grants, baseline
out=$(run --dry-run)
has "$out" '--threshold 0\.66' "pass bar is 2 of 3"
has "$out" '--max-cost-usd 8' "cost cap"
has "$out" '--no-publish' "reports stay local"
has "$out" '--allow-tools Bash Edit Write' "skills can run shell and edit"
lacks "$out" '--ablation none' "baseline arm on by default"
out=$(run --dry-run --no-baseline); has "$out" '--ablation none' "--no-baseline drops the baseline arm"
[ -f "$R/.claude/eval-plugins/ponytail/.claude-plugin/plugin.json" ] && ok || bad "ponytail vendored into .claude/eval-plugins"

# Real run against a stub claude: summary line, exit codes
S=$(mktemp -d); export PATH="$S:$PATH"
cat > "$S/claude" <<'STUB'
#!/bin/bash
json=""; while [ $# -gt 0 ]; do [ "$1" = --json ] && json=$2; shift; done
case $json in *.json) ;; *) echo "Error: --json output path must end in .json" >&2; exit 1 ;; esac  # real CLI rule
cat > "$json" <<JSON
{"costUsd": 4.2, "cases": [
 {"name": "cr-01-multi-word-slug","aggregates": {"score": 1, "passRate": 1}, "arms": {"with": [{"score": 1}], "without": [{"score": 0}]}},
 {"name": "cr-02-b", "aggregates": {"score": 0.33, "passRate": 0.33}, "arms": {"with": [{"score": 0.33}], "without": [{"score": 0.33}]}},
 {"name": "fix-01-c", "aggregates": {"score": 1, "passRate": 1}, "arms": {"with": [{"score": 1}]}}]}
JSON
exit ${STUB_EXIT:-1}
STUB
chmod +x "$S/claude"
out=$(run); rc=$?
[ $rc -eq 1 ] && ok || bad "a failing case makes eval.sh exit 1 (got $rc)"
line=$(cat "$R/toolbox/journal/eval-latest.md")
has "$line" '⚠️' "failure is flagged in eval-latest.md"
has "$line" 'cr 1/2' "cr summary counts passed cases"
has "$line" 'cr-02-b' "failing case is named"
has "$line" 'fix 1/1' "fix summary"
has "$line" '\$4\.20' "cost is reported"
STUB_EXIT=0 run >/dev/null; [ $? -eq 0 ] && ok || bad "all-pass run exits 0"

printf '#!/bin/bash\necho "Not logged in" >&2\nexit 3\n' > "$S/claude"
out=$(run); rc=$?
[ $rc -ne 0 ] && ok || bad "CLI failure is not silent"
has "$(cat "$R/toolbox/journal/eval-latest.md")" '⚠️ eval run failed' "CLI failure written to eval-latest.md"

# No node (e.g. launchd, where nvm isn't loaded): fail loudly instead of letting every case fail quietly.
out=$(PATH="$S:/usr/bin:/bin" HOME=$(mktemp -d) "$here/eval.sh" 2>&1); rc=$?
[ $rc -ne 0 ] && ok || bad "missing node is not silent"
has "$(cat "$R/toolbox/journal/eval-latest.md")" '⚠️ eval run failed: node not found' "missing node written to eval-latest.md"

echo "eval.sh self-check: $pass passed, $fails failed"
[ $fails -eq 0 ]
