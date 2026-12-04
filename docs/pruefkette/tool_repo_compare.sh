#!/bin/bash
# The tool overlay against the repository's main (read only: fetch, ls-tree, cat-file), re-audit
# P0-01: every file new, changed or to be deleted, byte for byte. Writes the lists next to the log.
V=${V:?version}
OUT=${OUT:-/mnt/user-data/outputs}
R=/home/claude/cmp_main/tool
D=${EVID:-/home/claude/evidence_wip}/repository
mkdir -p $D
git -C $R fetch -q origin main && git -C $R checkout -q origin/main
head=$(git -C $R rev-parse --short=7 HEAD)
git -C $R ls-files | sort > $D/main-files.txt
unzip -Z1 "$OUT/tool_adeleautogroup-$V.zip" | grep -v '/$' | sort > $D/overlay-files.txt
tmp=$(mktemp -d); unzip -q "$OUT/tool_adeleautogroup-$V.zip" -d $tmp
f=$D/tool_adeleautogroup-$head-gegen-$V.txt
{
  echo "tool_adeleautogroup: overlay $V against main $head ($(git -C $R rev-parse HEAD))"
  echo
  echo "== new (in the overlay, not in main): $(comm -13 $D/main-files.txt $D/overlay-files.txt | wc -l)"
  comm -13 $D/main-files.txt $D/overlay-files.txt | sed 's/^/  + /'
  echo
  changed=(); same=0
  while read -r x; do
    if cmp -s "$R/$x" "$tmp/$x"; then same=$((same+1)); else changed+=("$x"); fi
  done < <(comm -12 $D/main-files.txt $D/overlay-files.txt)
  echo "== changed (in both, bytes differ): ${#changed[@]}"
  printf '  ~ %s\n' "${changed[@]}"
  echo
  echo "== unchanged (in both, byte-equal): $same"
  echo
  echo "== to delete in the repository (in main, not in the overlay): $(comm -23 $D/main-files.txt $D/overlay-files.txt | wc -l)"
  comm -23 $D/main-files.txt $D/overlay-files.txt | sed 's/^/  - /'
} > $f
rm -rf $tmp
cat $f | grep "^=="
