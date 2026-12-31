#!/usr/bin/env bash
# Self-check for pr-screenshots.sh against a local bare "origin" (nothing leaves the machine).
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/pr-screenshots.sh"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
git init -q --bare "$t/origin.git"
git init -q -b main "$t/work"; cd "$t/work"
git config user.email t@t; git config user.name t
echo '{}' > vercel.json; git add .; git commit -qm init
git remote add origin "$t/origin.git"; git push -q origin main
printf png > "$t/a.png"; printf png2 > "$t/b-2.png"

out=$("$script" proj-9 pr-1/abc "$t/a.png")
grep -q '/blob/[0-9a-f]\{40\}/pr-1/abc/a.png?raw=true)$' <<<"$out" || { echo "FAIL embed: $out"; exit 1; }
"$script" PROJ-9 pr-1/def "$t/b-2.png" >/dev/null
files=$(git ls-tree -r --name-only origin/screenshots/proj-9 2>/dev/null || { git fetch -q origin; git ls-tree -r --name-only origin/screenshots/proj-9; })
[ "$files" = "$(printf 'pr-1/abc/a.png\npr-1/def/b-2.png\nvercel.json')" ] || { echo "FAIL tree: $files"; exit 1; }
[ "$(git log --format=%s -1 origin/screenshots/proj-9)" = "PROJ-9: Add screenshots for pr-1/def" ] || { echo "FAIL msg"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "FAIL: touched the checkout"; exit 1; }
if "$script" PROJ-9 x "$t/a b.png" 2>/dev/null; then echo "FAIL: accepted a space"; exit 1; fi
echo "pr-screenshots: ok"
