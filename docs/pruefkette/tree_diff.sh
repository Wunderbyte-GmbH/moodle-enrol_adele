#!/bin/bash
# CI-01 (re-audit 2026120200): the delivered ADELE overlays against what is on GitHub, recursively by
# path, blob id and file mode. Each overlay ZIP is unpacked over its documented starting commit (all
# tracked files removed first, as the repository comparison prescribes) and added with git as it is
# (modes of the ZIP) - the tree the delivery named; then compared with the tree of the pushed
# commit (git diff-tree -r --raw: mode, blob, status per path; symlinks have mode 120000, line
# endings change the blob id). Also: the tree with core.fileMode=false (modes as in the repository).
#   tree_diff.sh OUT_DIR
set -uo pipefail
OUT=${1:?out}; mkdir -p "$OUT"
declare -A base=([local]=3efaff8d [mod]=44261078 [enrol]=13831d4e)
printf 'component\tgithub_branch\tgithub_commit\tgithub_tree\tdelivered_tree_zip_modes\tdelivered_tree_repo_modes\tpinned_commit\tpinned_tree\n' > "$OUT/stände.tsv"
pins=$(mktemp -d); unzip -q -o /mnt/user-data/outputs/tool_adeleautogroup-2026120200.zip .github/adele-pins.env -d "$pins"
for p in local mod enrol; do
  r=/home/claude/gh/moodle-${p}_adele; git -C "$r" fetch -q origin
  gc=$(git -C "$r" rev-parse origin/development); gt=$(git -C "$r" rev-parse 'origin/development^{tree}')
  w=$(mktemp -d); git clone -q "$r" "$w/r"; git -C "$w/r" checkout -q "${base[$p]}"
  git -C "$w/r" ls-files -z | (cd "$w/r" && xargs -0 rm -f)
  unzip -q -o "/mnt/user-data/outputs/${p}_adele-2026120200.zip" -d "$w/r"
  git -C "$w/r" add -A; dz=$(git -C "$w/r" write-tree)
  git -C "$w/r" reset -q; git -C "$w/r" -c core.fileMode=false add -A; dr=$(git -C "$w/r" write-tree)
  P=$(echo $p | tr a-z A-Z)
  pc=$(grep "^${P}_ADELE_SHA=" "$pins/.github/adele-pins.env" | cut -d= -f2); pt=$(grep "^${P}_ADELE_TREE=" "$pins/.github/adele-pins.env" | cut -d= -f2)
  printf '%s_adele\tdevelopment\t%s\t%s\t%s\t%s\t%s\t%s\n' "$p" "$gc" "$gt" "$dz" "$dr" "$pc" "$pt" >> "$OUT/stände.tsv"
  {
    echo "${p}_adele: delivered (ZIP over ${base[$p]}, modes of the ZIP) $dz  ->  GitHub $gc tree $gt"
    echo "format: old-mode new-mode old-blob new-blob status path (git diff-tree -r --raw)"
    git -C "$w/r" diff-tree -r --raw --no-abbrev "$dz" "$gt"
    echo "differences: $(git -C "$w/r" diff-tree -r --raw "$dz" "$gt" | wc -l) (of them content: $(git -C "$w/r" diff-tree -r --raw --no-abbrev "$dz" "$gt" | awk '$3 != $4' | wc -l), mode only: $(git -C "$w/r" diff-tree -r --raw --no-abbrev "$dz" "$gt" | awk '$3 == $4' | wc -l))"
    echo "with core.fileMode=false (modes as in the repository): $dr - $( [[ $dr == "$gt" ]] && echo 'equal to GitHub' || echo "DIFFERENT from GitHub")"
  } > "$OUT/${p}_adele-tree-diff.txt"
  tail -2 "$OUT/${p}_adele-tree-diff.txt"
  rm -rf "$w"
done
rm -rf "$pins"
cat "$OUT/stände.tsv"
