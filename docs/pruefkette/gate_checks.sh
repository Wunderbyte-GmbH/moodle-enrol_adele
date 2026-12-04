#!/bin/bash
# Gate counter-checks (re-audit 2026120101, N01): the release gate on the commit under test with
# fixtures of green runs (gh stand-in), then one deliberate defect per case - each must be refused.
#   gate_checks.sh OUT_DIR
set -uo pipefail
OUT=${1:?out}; rm -rf "$OUT"; mkdir -p "$OUT"
SRC=/home/claude/gh/moodle-tool_adeleautogroup
BASE=/home/claude/cmp_main/tool
export ADELE_REPO_BASE=${ADELE_REPO_BASE:-https://github.com/ralferlebach} GITHUB_REPOSITORY=ralferlebach/moodle-tool_adeleautogroup \
  GITHUB_REPOSITORY_OWNER=ralferlebach GITHUB_STEP_SUMMARY=/dev/null REF=development
export PATH=/home/claude/replay/gatecheck/bin:$PATH
commit() {  # $1 dir: the overlay committed on the repository's history; prints the sha
  git clone -q "$BASE" "$1" && git -C "$1" checkout -q -B gate origin/main
  rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report \
    --exclude results.json "$SRC/" "$1/"
  git -C "$1" add -A && git -C "$1" -c user.name=g -c user.email=g@example.invalid commit -q -m gate && git -C "$1" rev-parse HEAD
}
case_run() {  # $1 name, $2 expected GREEN|RED, $3 dir, $4 fixtures
  local name=$1 want=$2 dir=$3 fx=$4
  (cd "$dir" && GHSTUB="$fx" GITHUB_SHA=$(git rev-parse HEAD) bash .github/scripts/release-gate.sh) > "$OUT/$name.log" 2>&1
  local got; got=$(grep -oE 'RELEASE GATE (GREEN|RED)' "$OUT/$name.log" | tail -1 | awk '{print $3}')
  local why; why=$(grep -E '^RED ' "$dir/gate/gate.txt" 2>/dev/null | head -3 | tr '\n' ';')
  if [[ $got == "$want" ]]; then echo "PASS $name: gate $got ${why:+($why)}"; else echo "FAIL $name: gate ${got:-?}, expected $want"; fi | tee -a "$OUT/00-summary.txt"
  rm -rf "$dir/gate"
}
fixtures() {  # $1 dir of the commit, $2 out
  (cd "$1" && PIN_DIR=$(mktemp -d) bash -c 'set -a; . .github/adele-pins.env; set +a; VERSION_PHP=$PWD/version.php OWNER=ralferlebach \
    bash .github/scripts/adele-companions.sh check >/dev/null 2>&1; cp "$PIN_DIR/adele-shas.txt" '"$2.expected"'') 
  (cd "$1" && python3 -I /tmp/gate_fixture.py "$2" "$(git rev-parse HEAD)" "$2.expected" "$(git rev-parse 'HEAD^{tree}')" >/dev/null)
}
W=$OUT/work; mkdir -p "$W"
commit "$W/ok" >/dev/null
fixtures "$W/ok" "$W/fx"
cp "$W/fx.expected" "$OUT/resolved-companions.tsv"
fx() { rm -rf "$W/fx-$1"; cp -a "$W/fx" "$W/fx-$1"; echo "$W/fx-$1"; }

case_run 00-all-green GREEN "$W/ok" "$W/fx"

# 1 a helper the workflows call is not in the commit
commit "$W/nohelper" >/dev/null; git -C "$W/nohelper" rm -q tests/integration/ci/site.sh
git -C "$W/nohelper" -c user.name=g -c user.email=g@example.invalid commit -q -m "without site.sh"
fixtures "$W/nohelper" "$W/fx-nohelper"
case_run 01-helper-missing RED "$W/nohelper" "$W/fx-nohelper"

# 2 pins unset / wrong
commit "$W/nopins" >/dev/null; sed -i 's/^\(LOCAL\|MOD\|ENROL\)_ADELE_\(SHA\|TREE\)=.*/\1_ADELE_\2=/' "$W/nopins/.github/adele-pins.env"
git -C "$W/nopins" -c user.name=g -c user.email=g@example.invalid commit -qam "no pins"
f=$(fx nopins); (cd "$W/nopins" && python3 -I /tmp/gate_fixture.py "$f" "$(git rev-parse HEAD)" "$W/fx.expected" "$(git rev-parse 'HEAD^{tree}')" >/dev/null)
case_run 02a-pins-unset RED "$W/nopins" "$f"
commit "$W/wrongpin" >/dev/null; sed -i 's/^MOD_ADELE_TREE=.*/MOD_ADELE_TREE=0000000000000000000000000000000000000001/' "$W/wrongpin/.github/adele-pins.env"
git -C "$W/wrongpin" -c user.name=g -c user.email=g@example.invalid commit -qam "wrong pin"
f=$(fx wrongpin); (cd "$W/wrongpin" && python3 -I /tmp/gate_fixture.py "$f" "$(git rev-parse HEAD)" "$W/fx.expected" "$(git rev-parse 'HEAD^{tree}')" >/dev/null)
case_run 02b-pin-wrong RED "$W/wrongpin" "$f"

# 3 a required job skipped; a required step skipped
f=$(fx jobskipped); jq '.jobs |= map(if .name == "Scenarios / mariadb" then .conclusion = "skipped" else . end)' "$f/jobs-103.json" > "$f/j" && mv "$f/j" "$f/jobs-103.json"
case_run 03a-job-skipped RED "$W/ok" "$f"
f=$(fx stepskipped); jq '.jobs |= map(if .name == "CI / MOODLE_405_STABLE / PHP 8.3 / mariadb" then .steps |= map(if .name == "Behat features" then .conclusion = "skipped" else . end) else . end)' "$f/jobs-101.json" > "$f/j" && mv "$f/j" "$f/jobs-101.json"
case_run 03b-behat-step-skipped RED "$W/ok" "$f"
f=$(fx jobmissing); jq '.jobs |= map(select(.name != "Upgrade from 2026120100 / pgsql"))' "$f/jobs-103.json" > "$f/j" && mv "$f/j" "$f/jobs-103.json"
case_run 03c-job-missing RED "$W/ok" "$f"

# 4 the MariaDB job tested another companion commit
f=$(fx divergent); sha=$(git -C "$W/ok" rev-parse HEAD); r="$f/artifacts/adele-shas-scenarios-mariadb-$sha/scenarios-mariadb.tsv"
awk -F'\t' 'BEGIN{OFS="\t"} $1 == "local_adele" {$3 = "1111111111111111111111111111111111111111"} {print}' "$r" > "$r.n" && mv "$r.n" "$r"
case_run 04-mariadb-other-commit RED "$W/ok" "$f"

# 5 a report artefact missing; a record missing
f=$(fx noreport); jq '.artifacts |= map(select(.name | startswith("playwright-report-tool_adeleautogroup-mariadb") | not))' "$f/artifacts-102.json" > "$f/a" && mv "$f/a" "$f/artifacts-102.json"
case_run 05a-browser-report-missing RED "$W/ok" "$f"
f=$(fx norecord); jq --arg n "adele-shas-t20-mariadb-$sha" '.artifacts |= map(select(.name != $n))' "$f/artifacts-103.json" > "$f/a" && mv "$f/a" "$f/artifacts-103.json"
case_run 05b-record-missing RED "$W/ok" "$f"

# 6 flaky / skipped browser tests; fewer than 19
for v in "flaky:1" "skipped:1" "expected:18"; do
  k=${v%%:*}; n=${v#*:}
  f=$(fx "browser-$k"); res="$f/artifacts/playwright-report-tool_adeleautogroup-pgsql-102-1/results.json"
  jq --arg k "$k" --argjson n "$n" '.stats[$k] = $n' "$res" > "$res.n" && mv "$res.n" "$res"
  case_run "06-browser-$k" RED "$W/ok" "$f"
done

# 7 the upgrade ran from another previous build than integration.yml names
f=$(fx prev); p="$f/artifacts/adele-shas-upgrade-2026120100-mariadb-$sha/upgrade-2026120100-mariadb.previous.tsv"
sed -i 's/^\(mod_adele\t[^\t]*\t\)[0-9a-f]*/\1aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/' "$p"
case_run 07-upgrade-other-previous RED "$W/ok" "$f"

# 8 the tool record names another commit
f=$(fx tool); r="$f/artifacts/adele-shas-browser-pgsql-$sha/browser-pgsql.tsv"
sed -i "s/$sha/2222222222222222222222222222222222222222/" "$r"
case_run 08-browser-other-tool-commit RED "$W/ok" "$f"
# 9 (02.12.2026) what ran: PHPUnit did not run in a PHP x DB job; a scenario missing; Behat failed;
#   T18 not run (setup failed: the record has no T18 line)
f=$(fx nophpunit); c="$f/artifacts/adele-shas-ci-8.3-mariadb-$sha/ci-8.3-mariadb.counts"; sed -i '/^phpunit/d' "$c"
case_run 09a-phpunit-not-run RED "$W/ok" "$f"
f=$(fx noscenario); c="$f/artifacts/adele-shas-scenarios-pgsql-$sha/scenarios-pgsql.counts"; sed -i '/\tC02\t/d' "$c"
case_run 09b-scenario-c02-missing RED "$W/ok" "$f"
f=$(fx behatfail); c="$f/artifacts/adele-shas-ci-8.2-pgsql-$sha/ci-8.2-pgsql.counts"; sed -i 's/^behat\tscenarios\t4\tok/behat\tscenarios\t3\tnot-ok/' "$c"
case_run 09c-behat-one-failed RED "$W/ok" "$f"
f=$(fx not18); c="$f/artifacts/adele-shas-t20-mariadb-$sha/t20-mariadb.counts"; sed -i '/t18-phpunit/d' "$c"
case_run 09d-t18-not-run RED "$W/ok" "$f"
f=$(fx nocounts); rm "$f/artifacts/adele-shas-upgrade-2026112800-pgsql-$sha/upgrade-2026112800-pgsql.counts"
case_run 09e-record-without-counts RED "$W/ok" "$f"
echo; cat "$OUT/00-summary.txt" | grep -c '^PASS' | xargs echo "passed:"; grep -c '^FAIL' "$OUT/00-summary.txt" | xargs echo "failed:"
