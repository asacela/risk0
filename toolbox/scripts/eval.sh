#!/bin/bash
# Runs the DevHarness skill evals (.claude/evals/<skill>-NN-<slug>/) with `claude plugin eval` and writes a
# one-line result to toolbox/journal/eval-latest.md, which the /daily refresh shows in daily.md.
#
#   eval.sh                      every skill that has cases
#   eval.sh cr fix               only these skills
#   eval.sh --changed A..B       only skills whose SKILL.md or cases changed in A..B (all if shared rules changed)
#   --no-baseline                skip the no-skill comparison arm (half the cost; used by the pre-push hook)
#   --dry-run                    print the command, run nothing
#
# Self-check: toolbox/scripts/eval.test.sh
set -uo pipefail
RISK0=${RISK0:-$(cd "$(dirname "$0")/../.." && pwd)}
evals="$RISK0/.claude/evals"
latest="$RISK0/toolbox/journal/eval-latest.md"
max_cost=${EVAL_MAX_COST:-8}

dry=0; baseline=1; range=""; wanted=()
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry=1 ;;
    --no-baseline) baseline=0 ;;
    --changed) range=$2; shift ;;
    *) wanted+=("$1") ;;
  esac
  shift
done

# Skills with cases, from the case folder names (<skill>-NN-<slug>).
all=$(find "$evals" -mindepth 1 -maxdepth 1 -type d -name '*-[0-9][0-9]-*' -exec basename {} \; |
  sed -E 's/-[0-9]{2}-.*$//' | sort -u)

if [ -n "$range" ]; then
  changed=$(git -C "$RISK0" diff --name-only "$range" --)
  if grep -qE '^(AGENTS\.md|CLAUDE\.md|\.claude/skills/WORKFLOW\.md|\.claude/evals/_fixture/)' <<<"$changed"; then
    wanted=($all)
  else
    for s in $all; do
      grep -qE "^\.claude/(skills/$s/|evals/$s-[0-9]{2}-)" <<<"$changed" && wanted+=("$s")
    done
  fi
  if [ ${#wanted[@]} -eq 0 ]; then echo "evals: no eval-covered skill changed in $range"; exit 0; fi
elif [ ${#wanted[@]} -eq 0 ]; then
  wanted=($all)
fi

tags=()
for s in "${wanted[@]}"; do
  if grep -qx "$s" <<<"$all"; then tags+=("$s"); else echo "evals: no eval cases for: $s"; fi
done
[ ${#tags[@]} -gt 0 ] || exit 0

# Vendor the installed ponytail: the runner only loads plugins from inside the target folder, and /cr needs it.
src=${EVAL_PONYTAIL_DIR:-$(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/.claude/plugins/installed_plugins.json')))['plugins']['ponytail@ponytail'][0]['installPath'])" 2>/dev/null)}
if [ ! -d "$src" ]; then echo "evals: ponytail plugin not found (install it, or set EVAL_PONYTAIL_DIR)" >&2; exit 1; fi
mkdir -p "$RISK0/.claude/eval-plugins/ponytail"
rsync -a --delete "$src/" "$RISK0/.claude/eval-plugins/ponytail/"

mkdir -p "$evals/results" "$(dirname "$latest")"
# A fresh folder per run, so a failed run never reports an older result (the CLI wants a .json name).
out="$(mktemp -d "$evals/results/run-$(date +%Y-%m-%dT%H-%M-%S)-XXXX")/result.json"
cmd=(claude plugin eval "$RISK0/.claude" --scaffold --trust-plugin --no-publish
  --allow-tools Bash Edit Write --threshold 0.66 --max-cost-usd "$max_cost" -j 3 --json "$out")
[ $baseline -eq 1 ] || cmd+=(--ablation none)
cmd+=(--tag "${tags[@]}")

if [ $dry -eq 1 ]; then rmdir "$(dirname "$out")"; echo "${cmd[*]}"; exit 0; fi

# The fixtures run `node --test`. launchd's login shell doesn't load nvm (it lives in .zshrc), so load it here.
if ! command -v node >/dev/null && [ -s "$HOME/.nvm/nvm.sh" ]; then set +u; . "$HOME/.nvm/nvm.sh" >/dev/null; set -u; fi
if ! command -v node >/dev/null; then
  echo "$(date '+%Y-%m-%d %H:%M') ⚠️ eval run failed: node not found (the eval fixtures run node --test)" | tee "$latest"
  exit 1
fi

"${cmd[@]}"; rc=$?
when=$(date '+%Y-%m-%d %H:%M')
if [ ! -s "$out" ]; then
  echo "$when ⚠️ eval run failed: claude exited $rc with no results (logged in? see the run output)" > "$latest"
  exit $((rc == 0 ? 1 : rc))
fi

python3 - "$out" "$when" "$rc" > "$latest" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1])); when, rc = sys.argv[2], int(sys.argv[3])
mean = lambda xs: sum(xs) / len(xs) if xs else None
skills, failing = {}, []
for c in d.get("cases", []):
    skill = re.sub(r"-\d{2}-.*$", "", c["name"])  # <skill>-NN-<slug>, same rule as the bash side
    s = skills.setdefault(skill, {"passed": 0, "total": 0, "with": [], "without": []})
    s["total"] += 1
    if c["aggregates"]["passRate"] >= 0.66: s["passed"] += 1
    else: failing.append(c["name"])
    s["with"] += [r["score"] for r in c["arms"].get("with", [])]
    s["without"] += [r["score"] for r in c["arms"].get("without", [])]
parts = []
for name, s in skills.items():
    delta = f" Δ{mean(s['with']) - mean(s['without']):+.2f}" if s["without"] else ""
    parts.append(f"{name} {s['passed']}/{s['total']}{delta}")
flag = "⚠️ " if failing or rc else ""
tail = f" · failing: {', '.join(failing)}" if failing else ""
tail += " · stopped at the cost cap (partial)" if rc == 2 else ""
print(f"{when} {flag}evals: {' · '.join(parts)} · ${d.get('costUsd', 0):.2f}{tail} · results: {sys.argv[1]}")
PY
cat "$latest"
exit $rc
