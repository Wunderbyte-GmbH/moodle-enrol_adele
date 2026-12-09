#!/bin/bash
# Browser run of tool_adeleautogroup with the CI's input (28.11.2026, run 124859891677): the seed's
# variables reach the tests ONLY through the workflow's own transfer line (read from playwright.yml),
# not by sourcing the seed - sourcing hid that the CI dropped ADELEAUTOGROUP_G1_ID.
# Usage: run_tool_e2e_ci.sh [workflow.yml]   (default: the repository's playwright.yml)
# MariaDB (since 2026120200): SITE=itgm BASE_URL=http://127.0.0.1:8004 ADMIN_PASS=... - the disposable
# MariaDB site of the same code base; its web server is started here with ADELE_SITE=itgm, the seed
# and the CLI calls of the tests reach the same site (ADELE_SITE is passed to the test process).
set -u
GH=/home/claude/gh/moodle-tool_adeleautogroup
WF=${1:-$GH/.github/workflows/playwright.yml}
M=/home/claude/moodlefix
pgrep -f "playwright test" >/dev/null && { echo "a Playwright run is active"; exit 3; }
bash /tmp/ensure.sh >/dev/null
rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report \
  --exclude results.json "$GH/" "$M/admin/tool/adeleautogroup/"
cd "$M/admin/tool/adeleautogroup/tests/playwright"
[ -d node_modules ] || npm ci --no-audit --no-fund >/dev/null
rm -rf test-results playwright-report results.json
SITE=${SITE:-}
BASE_URL=${BASE_URL:-http://127.0.0.1:8000}
if [ -n "$SITE" ]; then
  port=${BASE_URL##*:}
  pkill -f "php -S 127.0.0.1:$port" 2>/dev/null; sleep 1
  (cd "$M" && ADELE_SITE=$SITE PHP_CLI_SERVER_WORKERS=8 setsid php -S 127.0.0.1:$port -t "$M" > /tmp/moodle-server-$SITE.log 2>&1 < /dev/null &)
  for i in $(seq 1 40); do [ "$(curl -s -o /dev/null -w %{http_code} --max-time 20 $BASE_URL/login/index.php)" = 200 ] && break; sleep 2; done
fi
ADELE_SITE=$SITE php seed.php > /tmp/tool-seed${SITE:+-$SITE}.env
# The transfer line exactly as the workflow has it: the sed before '>> "$GITHUB_ENV"'.
transfer=$(grep -B1 '>> "\$GITHUB_ENV"' "$WF" | grep "sed -n" | head -1 | sed -E 's/^ *//; s/ *\\$//; s#\$GITHUB_ENV##')
[ -n "$transfer" ] || { echo "no transfer line in $WF"; exit 2; }
echo "transfer: $transfer"
eval "$transfer /tmp/tool-seed${SITE:+-$SITE}.env" > /tmp/tool-github-env
echo "printed $(grep -c '^export ' /tmp/tool-seed.env), transferred $(wc -l < /tmp/tool-github-env)"
set -a; . /tmp/fix.env; set +a
[ -n "${ADMIN_PASS:-}" ] && ADELE_ADMIN_PASSWORD=$ADMIN_PASS
vars=()
while IFS= read -r line; do vars+=("$line"); done < /tmp/tool-github-env
env -i PATH="$PATH" HOME="$HOME" CI=1 PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers \
  ADELEAUTOGROUP_BASE_URL=$BASE_URL ${SITE:+ADELE_SITE=$SITE} ADELEAUTOGROUP_ADMIN_USER="$ADELE_ADMIN_USER" \
  ADELEAUTOGROUP_ADMIN_PASS="$ADELE_ADMIN_PASSWORD" "${vars[@]}" \
  npx playwright test ${PW_ARGS:-} > /tmp/tool-pw-run.log 2>&1
rc=$?
sed "s/\x1b\[[0-9;]*[A-Za-z]//g" /tmp/tool-pw-run.log | grep -aE "✓|✘|  -  |passed|failed|skipped|Error:" | head -30
echo "exit $rc"
exit $rc
