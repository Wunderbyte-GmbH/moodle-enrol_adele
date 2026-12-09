#!/bin/bash
# Pin counter-checks (re-audit 2026120101, N01): set-pins.sh and the resolution of adele-companions.sh
# against local delivery repositories - tree pin resolves to the delivered commit even when a later
# commit exists; wrong tree, a commit pin of another version, a commit pin whose tree differs and an
# unknown commit are refused; set-pins writes nothing when it refuses.
#   pin_checks.sh OUT_DIR
set -uo pipefail
OUT=${1:?out}; rm -rf "$OUT"; mkdir -p "$OUT"
SRC=/home/claude/gh/moodle-tool_adeleautogroup
T=$OUT/work; mkdir -p "$T/repos"
for r in local mod enrol; do git clone -q --bare /home/claude/replay/repos/moodle-${r}_adele.git "$T/repos/moodle-${r}_adele.git"; done
delivered=$(git -C "$T/repos/moodle-mod_adele.git" rev-parse development)
older=$(git -C "$T/repos/moodle-mod_adele.git" rev-parse development~1)
# A later commit on development with other content (README changed) - not the delivered tree.
git clone -q "$T/repos/moodle-mod_adele.git" "$T/w"; git -C "$T/w" checkout -q development
echo "later change" >> "$T/w/README.md"; git -C "$T/w" -c user.name=g -c user.email=g@example.invalid commit -qam later
git -C "$T/w" push -q origin development; later=$(git -C "$T/w" rev-parse HEAD)
export ADELE_REPO_BASE=file://$T/repos OWNER=ralferlebach REF=development
fresh() { rm -rf "$T/p"; mkdir -p "$T/p"; cp -a "$SRC/.github" "$SRC/version.php" "$T/p/"; }
setpin() { sed -i "s/^$1=.*/$1=$2/" "$T/p/.github/adele-pins.env"; }
check() {  # name expect(ok|refused) command...
  local name=$1 want=$2; shift 2
  (cd "$T/p" && "$@") > "$OUT/$name.log" 2>&1; local rc=$?
  local got=ok; [[ $rc -ne 0 ]] && got=refused
  local line; line=$(grep -E '::error::|_ADELE_SHA=' "$OUT/$name.log" | grep -v '^[A-Z]*_ADELE_SHA=$' | head -2 | tr '\n' ' ')
  [[ $got == "$want" ]] && echo "PASS $name: $got $line" || echo "FAIL $name: $got, expected $want $line"
}
resolve() { PIN_DIR=$(mktemp -d) VERSION_PHP=$PWD/version.php bash -c 'set -a; . .github/adele-pins.env; set +a; bash .github/scripts/adele-companions.sh check'; }
{
echo "delivered mod_adele $delivered, older $older, later (other tree) $later"
fresh; check 01-set-pins-by-tree ok bash .github/scripts/set-pins.sh
grep -q "MOD_ADELE_SHA=$delivered" "$T/p/.github/adele-pins.env" && echo "PASS 01b: set-pins wrote the delivered commit, not the later one" || echo "FAIL 01b"
fresh; setpin MOD_ADELE_TREE 0000000000000000000000000000000000000001
check 02-set-pins-wrong-tree refused bash .github/scripts/set-pins.sh
grep -q '^MOD_ADELE_SHA=$' "$T/p/.github/adele-pins.env" && echo "PASS 02b: nothing written on refusal" || echo "FAIL 02b"
fresh; setpin MOD_ADELE_SHA "$older"; check 03-commit-pin-older-version refused resolve
fresh; setpin MOD_ADELE_SHA "$later"; check 04-commit-pin-other-tree refused resolve
fresh; setpin MOD_ADELE_SHA 1111111111111111111111111111111111111111; check 05-commit-pin-unknown refused resolve
fresh; setpin MOD_ADELE_SHA "$delivered"; check 06-commit-and-tree-pin ok resolve
fresh; setpin MOD_ADELE_TREE ''; check 07-no-pin-moving-branch ok resolve
} | tee "$OUT/00-summary.txt"
echo "(07: without any pin the CI takes the newest commit that reaches the version - that is what the release gate refuses, see gate counter-check 02a)" >> "$OUT/00-summary.txt"
rm -rf "$T"
