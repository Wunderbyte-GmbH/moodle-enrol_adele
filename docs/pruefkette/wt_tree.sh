#!/bin/bash
# The tree of a work copy as it would be committed (.gitignore applied, modes as in the repository).
r=$1; cd $r
export GIT_INDEX_FILE=$(mktemp -u)
base=${2:-origin/development}
git read-tree $base
git -c core.fileMode=false add -A
git write-tree
rm -f $GIT_INDEX_FILE
