#!/usr/bin/env bash
# Put images on the ticket's screenshots/<key> branch and print a Markdown embed for each,
# for PR comments. The branch only holds images, is never
# merged, and is cut from main so it keeps the repo's deploy-skip config (e.g. vercel.json). No checkout is touched:
# the commit is built in a throwaway index from the branch tip (or origin/main) and pushed.
# Usage (from any checkout or worktree of the repo):
#   pr-screenshots.sh <TICKET-KEY> <folder-in-branch> <image>...
#   pr-screenshots.sh PROJ-123 pr-456/ab12cd3 /tmp/shots/order-list.png
set -euo pipefail
[ $# -ge 3 ] || { echo "usage: $0 <TICKET-KEY> <folder-in-branch> <image>..." >&2; exit 2; }
key=$(printf %s "$1" | tr '[:lower:]' '[:upper:]'); dest=${2%/}; shift 2
branch="screenshots/$(printf %s "$key" | tr '[:upper:]' '[:lower:]')"
repo=$(git remote get-url origin | sed -E 's#^.*github\.com[:/]##; s#\.git$##')

git fetch -q origin main
if git ls-remote --exit-code -q origin "refs/heads/$branch" >/dev/null; then
  git fetch -q origin "+refs/heads/$branch:refs/remotes/origin/$branch"; base="origin/$branch"
else
  base=origin/main
fi

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_INDEX_FILE="$tmp/index"
git read-tree "$base"
for f in "$@"; do
  name=$(basename "$f")
  case "$name" in *[!A-Za-z0-9._-]*) echo "rename $name to kebab-case first (it goes in a URL)" >&2; exit 2;; esac
  git update-index --add --cacheinfo "100644,$(git hash-object -w "$f"),$dest/$name"
done
commit=$(git commit-tree "$(git write-tree)" -p "$base" -m "$key: Add screenshots for $dest")
git push -q origin "$commit:refs/heads/$branch"

for f in "$@"; do
  name=$(basename "$f")
  echo "![${name%.*}](https://github.com/$repo/blob/$commit/$dest/$name?raw=true)"
done
