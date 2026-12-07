#!/bin/bash
# Self-check for the pre-push hook: it passes the pushed range to eval.sh and never blocks a push.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fails=0
bad() { echo "FAIL: $*"; fails=$((fails + 1)); }
S=$(mktemp -d); log="$S/args"
printf '#!/bin/bash\necho "$*" >> %q\nexit 1\n' "$log" > "$S/eval.sh"; chmod +x "$S/eval.sh"
export EVAL_SH="$S/eval.sh" EVAL_HOOK_FOREGROUND=1
z=0000000000000000000000000000000000000000
push() { printf '%s\n' "$@" | "$here/pre-push" origin https://example.invalid/repo.git >/dev/null 2>&1; }

push "refs/heads/feat aaa111 refs/heads/feat bbb222"
[ $? -eq 0 ] || bad "hook blocked a push when evals failed"
grep -q -- '--no-baseline --changed bbb222..aaa111' "$log" || bad "existing branch: range remote..local ($(cat "$log"))"

: > "$log"; push "refs/heads/new ccc333 refs/heads/new $z"
grep -q -- '--changed origin/main..ccc333' "$log" || bad "new branch: range from origin/main ($(cat "$log"))"

: > "$log"; push "(delete) $z refs/heads/old ddd444"
[ -s "$log" ] && bad "branch delete should run nothing"

: > "$log"; EVAL_SKIP=1 push "refs/heads/feat aaa111 refs/heads/feat bbb222"
[ -s "$log" ] && bad "EVAL_SKIP=1 should run nothing"

EVAL_SH="$S/missing.sh" push "refs/heads/feat aaa111 refs/heads/feat bbb222" || bad "missing eval.sh blocked a push"

echo "pre-push self-check: $fails failed"
[ $fails -eq 0 ]
