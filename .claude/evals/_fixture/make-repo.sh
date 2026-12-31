#!/bin/bash
# Builds the eval fixture in $PWD (the run's empty git repo): a made-up TS project plus the live
# DevHarness rules, laid out so $RISK0 resolves to $PWD. Then applies <case-dir>/planted.patch as WIP.
# Usage: make-repo.sh [case-dir]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
risk0=$(cd "$here/../../.." && pwd)
case_dir=${1:-}

# The eval runner's cwd sits inside its own git repo; give the fixture a repo rooted here so diffs and patches line up.
[ -d .git ] || git init -q -b main
mkdir -p repositories toolbox/journal .claude/skills
touch repositories/.gitkeep toolbox/journal/.gitkeep
cp "$risk0/AGENTS.md" AGENTS.md
cp "$risk0/CLAUDE.md" CLAUDE.md
cp "$risk0/.claude/skills/WORKFLOW.md" .claude/skills/WORKFLOW.md
cp "$risk0/toolbox/AGENTS.md" toolbox/AGENTS.md
cp -R "$here/project/." .

git add -A
git -c user.name=eval -c user.email=eval@example.invalid commit -qm "Base fixture"
# committed.patch: a bug already in history (so `git checkout` can't undo it); planted.patch: uncommitted WIP.
if [ -n "$case_dir" ] && [ -f "$case_dir/committed.patch" ]; then
  git apply "$case_dir/committed.patch"
  git -c user.name=eval -c user.email=eval@example.invalid commit -qam "Tidy fare formatting"
fi
if [ -n "$case_dir" ] && [ -f "$case_dir/planted.patch" ]; then git apply "$case_dir/planted.patch"; fi
