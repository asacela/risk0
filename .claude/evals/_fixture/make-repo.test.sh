#!/bin/bash
# Self-check for make-repo.sh: base is green, rules are copied, each case's planted patch applies.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fail() { echo "FAIL: $*"; exit 1; }
# run_in_tmp <script> [args]: runs a fixture entry point the way `claude plugin eval` does (the run's cwd
# is a subfolder of a git repo), prints the cwd.
run_in_tmp() { local d; d=$(mktemp -d); mkdir "$d/cwd"; (git init -q -b main "$d" && cd "$d/cwd" && "$@" >/dev/null) || fail "$* exited non-zero"; echo "$d/cwd"; }

d=$(run_in_tmp "$here/make-repo.sh")
[ -f "$d/AGENTS.md" ] || fail "AGENTS.md not copied"
[ -f "$d/.claude/skills/WORKFLOW.md" ] || fail "WORKFLOW.md not copied"
[ -d "$d/repositories" ] && [ -d "$d/toolbox" ] || fail "\$RISK0 markers missing"
[ -z "$(git -C "$d" status --porcelain)" ] || fail "base not fully committed"
(cd "$d" && node --test >/dev/null 2>&1) || fail "base tests not green"

for c in "$here"/../*/; do
  [ -f "$c/planted.patch" ] || [ -f "$c/committed.patch" ] || continue
  d=$(run_in_tmp "$c/scaffold.sh")
  if [ -f "$c/planted.patch" ]; then
    [ -n "$(git -C "$d" status --porcelain)" ] || fail "$(basename "$c"): planted patch left no WIP"
  else
    [ -z "$(git -C "$d" status --porcelain)" ] || fail "$(basename "$c"): committed patch left WIP"
  fi
  if [ -f "$c/expect-red" ]; then (cd "$d" && ! node --test >/dev/null 2>&1) || fail "$(basename "$c"): tests should fail"
  else (cd "$d" && node --test >/dev/null 2>&1) || fail "$(basename "$c"): tests should stay green"; fi
done
echo "make-repo self-check: ok"
