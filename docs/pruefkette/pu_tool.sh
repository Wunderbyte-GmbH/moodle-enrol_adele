#!/bin/bash
# Tool suite (and local_adele) on both DBs; init when INIT=1.
cd /home/claude/moodlefix
rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report /home/claude/gh/moodle-tool_adeleautogroup/ admin/tool/adeleautogroup/
for db in ${DBS:-pgsql mariadb}; do
  if [ $db = mariadb ]; then export ADELE_DB=mariadb; else unset ADELE_DB; fi
  if [ "${INIT:-0}" = 1 ]; then php admin/tool/phpunit/cli/init.php > /tmp/pu_init_$db.log 2>&1; tail -1 /tmp/pu_init_$db.log; fi
  for s in ${SUITES:-tool_adeleautogroup_testsuite}; do
    echo "== $db $s"
    ADELEAUTOGROUP_PERF_REPORT=/tmp/t18_$db.txt vendor/bin/phpunit --testsuite $s > /tmp/pu_${db}_$s.log 2>&1
    grep -E "^[0-9]+\) |^OK|^Tests:" /tmp/pu_${db}_$s.log
  done
done
echo ALLDONE
