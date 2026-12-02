#!/bin/bash
# Full integration set on both disposable sites (itg = PostgreSQL, itgm = MariaDB), after the upgrade.
cd /home/claude/moodlefix
for site in itg itgm; do
  if [ $site = itg ]; then AGD=pgsql; AGC="-h 127.0.0.1 -U ag_audit"; out=/tmp/itg_0200_pg; else AGD=mariadb; AGC="--defaults-extra-file=/root/ag_ro.cnf"; out=/tmp/itg_0200_maria; fi
  echo "== upgrade $site"
  ADELE_SITE=$site php admin/cli/upgrade.php --non-interactive > /tmp/itg_upgrade_$site.log 2>&1; echo "exit $?"; tail -2 /tmp/itg_upgrade_$site.log
  rm -rf $out; mkdir -p $out
  echo "== scenarios $site"
  ADELE_SITE=$site ADELEAUTOGROUP_INTEGRATION=writes-test-data AG_DRIVER=$AGD AG_DATABASE=moodle AG_CONNECTION="$AGC" \
    bash admin/tool/adeleautogroup/tests/integration/run.sh /home/claude/moodlefix $out \
    M01 M02 M03 M04 M05 M06 M07 M08 L01 P01 G01 X01 C01 C02 C03 X02 X03 > $out.log 2>&1
  echo "exit $?"; cat $out/00-summary.txt
done
echo ALLDONE
