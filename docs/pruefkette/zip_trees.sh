#!/bin/bash
# The tree pins name the content the repositories will have after the push. Check it from the ZIPs
# themselves: each ADELE overlay unpacked over a clone of development (everything else deleted, as
# the repository comparison lists), git add -A -> its tree must be the tree pinned in the tool.
#   V=2026120200 zip_trees.sh
set -uo pipefail
V=${V:?version}; OUT=${OUT:-/mnt/user-data/outputs}
pins=$(mktemp -d); unzip -q -o "$OUT/tool_adeleautogroup-$V.zip" .github/adele-pins.env -d "$pins"
rc=0
for p in local mod enrol; do
  want=$(grep "^$(echo $p | tr a-z A-Z)_ADELE_TREE=" "$pins/.github/adele-pins.env" | cut -d= -f2)
  w=$(mktemp -d); git clone -q /home/claude/replay/repos/moodle-${p}_adele.git "$w/r" 2>/dev/null
  git -C "$w/r" checkout -q "$(git -C "$w/r" rev-list -n1 --before=2026-12-01T00:00 development 2>/dev/null || echo development)" 2>/dev/null
  git -C "$w/r" ls-files -z | xargs -0 rm -f
  unzip -q -o "$OUT/${p}_adele-$V.zip" -d "$w/r"
  git -C "$w/r" -c core.fileMode=false add -A   # modes as the upload sets them
  got=$(git -C "$w/r" write-tree)
  if [[ $got == "$want" ]]; then echo "PASS ${p}_adele: ZIP over development -> tree $got = pin"; else echo "FAIL ${p}_adele: ZIP gives $got, pin $want"; rc=1; fi
  rm -rf "$w"
done
rm -rf "$pins"; exit $rc
