#!/bin/bash
# Counter-check of the companions' verify step (CI 01.12.2026: the generated phpunit.xml failed it):
# installed exactly as committed -> verified; plus Moodle's generated phpunit.xml -> verified with a
# note; plus a stray file / a changed file -> refused.
#   verify_check.sh OUT_DIR
set -uo pipefail
OUT=${1:?out}; rm -rf "$OUT"; mkdir -p "$OUT"
SRC=/home/claude/gh/moodle-tool_adeleautogroup
export ADELE_REPO_BASE=file:///home/claude/replay/repos OWNER=ralferlebach REF=development VERSION_PHP=$SRC/version.php
export PIN_DIR=$OUT/pins M=$OUT/moodle; mkdir -p "$PIN_DIR" "$M"
set -a; . "$SRC/.github/adele-pins.env"; set +a
bash "$SRC/.github/scripts/adele-companions.sh" copy "$M" > "$OUT/copy.log" 2>&1
v() { bash "$SRC/.github/scripts/adele-companions.sh" verify "$M" > "$OUT/$1.log" 2>&1; local rc=$?
  [[ ( $rc -eq 0 && $2 == ok ) || ( $rc -ne 0 && $2 == refused ) ]] && r=PASS || r=FAIL
  echo "$r $1: exit $rc (expected $2) $(grep -E '::error::|generated|installed only|differs' "$OUT/$1.log" | head -3 | tr '\n' ' ')"; }
{
v 01-as-committed ok
for p in local mod enrol; do
  printf '<?xml version="1.0"?>\n<phpunit bootstrap="../../lib/phpunit/bootstrap.php"></phpunit>\n' > "$M/$p/adele/phpunit.xml"
done
v 02-with-generated-phpunit-xml ok
echo stray > "$M/mod/adele/stray.txt"; v 03-stray-file refused; rm "$M/mod/adele/stray.txt"
echo "// changed" >> "$M/enrol/adele/version.php"; v 04-changed-file refused
} | tee "$OUT/00-summary.txt"
rm -rf "$M" "$PIN_DIR"
