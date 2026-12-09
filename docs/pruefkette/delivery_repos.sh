#!/bin/bash
# Local repositories of the three ADELE companions as they will be after the delivery is pushed:
# the current GitHub history (read only) plus one commit with exactly the overlay content of the
# working copy (git add -A, .gitignore honoured - as a push of the unpacked overlay does). Prints
# component and tree id; the replay clones the companions from here (ADELE_REPO_BASE).
#   delivery_repos.sh OUT_DIR
set -euo pipefail
out=${1:?out dir}
mkdir -p "$out"
for p in local mod enrol; do
  bare="$out/moodle-${p}_adele.git"
  if [[ ! -d $bare ]]; then git clone -q --mirror "https://github.com/ralferlebach/moodle-${p}_adele" "$bare"; else git -C "$bare" fetch -q origin '+refs/heads/*:refs/heads/*'; fi
  wt=$(mktemp -d)
  git clone -q "$bare" "$wt/r"; git -C "$wt/r" checkout -q development
  rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report \
    --exclude coverage --exclude blob-report --exclude .nyc_output --exclude results.json \
    "/home/claude/gh/moodle-${p}_adele/" "$wt/r/"
  # Modes as the upload sets them (02.12.2026: the push kept the repository's modes, new files 644):
  git -C "$wt/r" -c core.fileMode=false add -A
  git -C "$wt/r" -c user.name=delivery -c user.email=delivery@example.invalid commit -q --allow-empty -m "delivery (local replay)"
  git -C "$wt/r" push -q -f origin HEAD:development
  printf '%s_adele\t%s\t%s\n' "$p" "$(git -C "$wt/r" rev-parse HEAD)" "$(git -C "$wt/r" rev-parse 'HEAD^{tree}')"
  rm -rf "$wt"
done
