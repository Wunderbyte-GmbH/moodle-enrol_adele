#!/bin/bash
# Final runs after the counter-checks: the test site reinstalled from the work copies, both DBs.
cd /home/claude/moodlefix
bash /tmp/sync_work.sh >/dev/null
rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report /home/claude/gh/moodle-tool_adeleautogroup/ admin/tool/adeleautogroup/
for db in pgsql mariadb; do
  if [ $db = mariadb ]; then export ADELE_DB=mariadb; else unset ADELE_DB; fi
  php admin/tool/phpunit/cli/util.php --drop > /tmp/pu_drop_$db.log 2>&1
  php admin/tool/phpunit/cli/init.php > /tmp/pu_init_$db.log 2>&1; echo "== $db init: $(tail -1 /tmp/pu_init_$db.log)"
  for s in tool_adeleautogroup_testsuite mod_adele_testsuite; do
    vendor/bin/phpunit --testsuite $s > /tmp/pu21_${db}_$s.log 2>&1; echo "== $db $s: $(grep -E '^OK|^Tests:' /tmp/pu21_${db}_$s.log | tail -1)"
  done
  vendor/bin/phpunit local/adele/tests/issue21_output_guard_test.php > /tmp/pu21_${db}_issue21.log 2>&1; echo "== $db local issue21: $(grep -E '^OK|^Tests:' /tmp/pu21_${db}_issue21.log | tail -1)"
  vendor/bin/phpunit --filter legacy_test admin/tool/adeleautogroup/tests/legacy_test.php > /dev/null 2>&1
done
echo ALLDONE
