#!/bin/bash
# Final tool suite with T18 at full size (25/100/500/2000), PostgreSQL then MariaDB, plus the
# adele_release group; nothing else runs meanwhile (timings).
cd /home/claude/moodlefix
rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report --exclude results.json /home/claude/gh/moodle-tool_adeleautogroup/ admin/tool/adeleautogroup/
for db in pgsql mariadb; do
  if [ $db = mariadb ]; then export ADELE_DB=mariadb; else unset ADELE_DB; fi
  echo "== $db tool_adeleautogroup_testsuite (T18 full)"
  ADELEAUTOGROUP_PERF_FULL=1 ADELEAUTOGROUP_PERF_REPORT=/tmp/t18full_$db.txt vendor/bin/phpunit --testsuite tool_adeleautogroup_testsuite > /tmp/pu_full_${db}_tool.log 2>&1
  grep -E "^[0-9]+\) |^OK|^Tests:" /tmp/pu_full_${db}_tool.log
  echo "== $db adele_release"
  vendor/bin/phpunit --group adele_release > /tmp/pu_full_${db}_release.log 2>&1; grep -E "^OK|^Tests:" /tmp/pu_full_${db}_release.log
done
echo ALLDONE
