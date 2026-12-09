#!/bin/bash
set -uo pipefail
U=/home/claude/moodle_upg
DB=${1:-pgsql}
PREV=${2:-2026112800}
if [ "$DB" = mariadb ]; then export ADELE_SITE=upgm; AGD=mariadb; AGC="--defaults-extra-file=/root/ag_ro.cnf"; else unset ADELE_SITE; AGD=pgsql; AGC="-h 127.0.0.1 -U ag_audit"; fi
OUT=/tmp/upg_out_${DB}_$PREV
rm -rf $OUT
cd $U
# a fresh site each time
if [ "$DB" = mariadb ]; then
  mariadb -uroot moodle -N -e "SELECT CONCAT('DROP TABLE \`', table_name, '\`;') FROM information_schema.tables WHERE table_schema='moodle' AND table_name LIKE 'upg\\_%'" | mariadb -uroot moodle
  find /home/claude/moodledata_upgm -mindepth 1 -maxdepth 1 -exec rm -rf {} +
else
  PGPASSWORD=moodle psql -h 127.0.0.1 -U moodle -d moodle -q -c "DO \$\$ DECLARE r record; BEGIN FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename LIKE 'upg\\_%' LOOP EXECUTE 'DROP TABLE ' || quote_ident(r.tablename) || ' CASCADE'; END LOOP; END \$\$;"
  find /home/claude/moodledata_upg -mindepth 1 -maxdepth 1 -exec rm -rf {} +
fi
# previous build again (in case of a rerun)
for p in local mod enrol; do rm -rf $U/$p/adele; mkdir -p $U/$p/adele; unzip -q -o /mnt/user-data/outputs/${p}_adele-$PREV.zip -d $U/$p/adele; done
rm -rf $U/admin/tool/adeleautogroup; mkdir -p $U/admin/tool/adeleautogroup; unzip -q -o /mnt/user-data/outputs/tool_adeleautogroup-$PREV.zip -d $U/admin/tool/adeleautogroup
cp -a /home/claude/gh/moodle-tool_adeleautogroup/tests/integration /home/claude/gh/moodle-tool_adeleautogroup/tests/fixtures $U/admin/tool/adeleautogroup/tests/
php admin/cli/install_database.php --agree-license --adminpass="${ADMINPASS:?set ADMINPASS}" --adminemail=admin@example.invalid --fullname=UPG --shortname=UPG > /tmp/upg_install_$DB.log 2>&1; echo "install exit $?"
ADELEAUTOGROUP_INTEGRATION=writes-test-data AG_DRIVER=$AGD AG_DATABASE=moodle AG_CONNECTION="$AGC" bash admin/tool/adeleautogroup/tests/integration/run.sh $U $OUT U01A U02A U03A
for p in local mod enrol; do rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report --exclude coverage /home/claude/gh/moodle-${p}_adele/ $U/$p/adele/; done
rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report /home/claude/gh/moodle-tool_adeleautogroup/ $U/admin/tool/adeleautogroup/
php admin/cli/upgrade.php --non-interactive > $OUT/00-upgrade.log 2>&1; echo "upgrade exit $?"; tail -3 $OUT/00-upgrade.log
ADELEAUTOGROUP_INTEGRATION=writes-test-data AG_DRIVER=$AGD AG_DATABASE=moodle AG_CONNECTION="$AGC" bash admin/tool/adeleautogroup/tests/integration/run.sh $U $OUT U01B U02B U03B M08
echo "DONE $DB from $PREV"
