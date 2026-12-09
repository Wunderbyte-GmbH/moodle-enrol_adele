#!/bin/bash
# Work copy (all files, .gitignore applied, modes as in the repository) against origin/development.
p=$1; r=/home/claude/gh/moodle-${p}_adele; cd $r
export GIT_INDEX_FILE=$(mktemp -u)
git read-tree origin/development
git -c core.fileMode=false add -A
t=$(git write-tree)
echo "$p worktree tree $t vs origin/development $(git rev-parse --short origin/development)"
git diff-tree -r --name-status origin/development $t
rm -f $GIT_INDEX_FILE
