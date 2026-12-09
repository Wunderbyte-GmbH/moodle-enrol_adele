#!/bin/bash
# local_adele #21, one-time evidence on throwaway sites (moodle_upg, PostgreSQL and MariaDB):
#  A  fresh install of the state on GitHub (ADELE development 2026120200, tool main), the
#     security check core_defaultuserrole, role overrides of the site;
#  B  upgrade to the work copies (2026120400) by Moodle's normal upgrade; check, metadata,
#     overrides; a second upgrade run (idempotent);
#  C  fresh install of 2026120400; check; an unrelated risky right for the default role is
#     still reported (CRITICAL).
#   r21_evidence.sh pgsql|mariadb OUTDIR
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)   # the PHP helpers next to this script
DB=$1; OUT=$2; mkdir -p "$OUT"
U=/home/claude/moodle_upg; G=/home/claude/gh
for p in local mod enrol; do git -C $G/moodle-${p}_adele fetch -q origin; done; git -C $G/moodle-tool_adeleautogroup fetch -q origin
if [ "$DB" = mariadb ]; then export ADELE_SITE=upgm; else unset ADELE_SITE; fi
log() { echo "$@" | tee -a "$OUT/ablauf.txt"; }
fresh_db() {
  if [ "$DB" = mariadb ]; then
    mariadb -uroot moodle -N -e "SELECT CONCAT('DROP TABLE \`', table_name, '\`;') FROM information_schema.tables WHERE table_schema='moodle' AND table_name LIKE 'upg\\_%'" | mariadb -uroot moodle
    find /home/claude/moodledata_upgm -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  else
    PGPASSWORD=moodle psql -h 127.0.0.1 -U moodle -d moodle -q -c "DO \$\$ DECLARE r record; BEGIN FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename LIKE 'upg\\_%' LOOP EXECUTE 'DROP TABLE ' || quote_ident(r.tablename) || ' CASCADE'; END LOOP; END \$\$;"
    find /home/claude/moodledata_upg -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  fi
}
# place(component dir, repo, tree-ish)
place() { rm -rf "$U/$1"; mkdir -p "$U/$1"; git -C "$2" archive "$3" | tar -x -C "$U/$1"; }
old_code() {
  for p in local mod enrol; do place $p/adele $G/moodle-${p}_adele origin/development; done
  place admin/tool/adeleautogroup $G/moodle-tool_adeleautogroup origin/main
  for p in local mod enrol; do echo "${p}_adele $(git -C $G/moodle-${p}_adele rev-parse origin/development) (origin/development)"; done
  echo "tool_adeleautogroup $(git -C $G/moodle-tool_adeleautogroup rev-parse origin/main) (origin/main)"
}
new_code() {
  for p in local mod enrol; do t=$(bash /tmp/wt_tree.sh $G/moodle-${p}_adele); place $p/adele $G/moodle-${p}_adele $t; echo "${p}_adele tree $t (work copy, delivery 2026120400)"; done
  t=$(bash /tmp/wt_tree.sh $G/moodle-tool_adeleautogroup origin/main); place admin/tool/adeleautogroup $G/moodle-tool_adeleautogroup $t
  echo "tool_adeleautogroup tree $t (work copy, delivery 2026120400)"
}
state() { # label
  ( cd $U; php "$H/r21_state.php-cli" "$1" ) | tee -a "$OUT/zustand.txt"
}
cd $U
: > "$OUT/ablauf.txt"; : > "$OUT/zustand.txt"
log "== $(date -u +%FT%TZ) $DB"
log "-- A: fresh install, state on GitHub"
fresh_db; old_code | tee -a "$OUT/ablauf.txt"
php admin/cli/install_database.php --agree-license --adminpass="R21-$(head -c6 /dev/urandom | od -An -tx1 | tr -d ' \n')" \
  --adminemail=admin@example.invalid --fullname=R21 --shortname=R21 > "$OUT/A-install.log" 2>&1; log "install exit $?"
php "$H/r21_overrides.php-cli" >> "$OUT/zustand.txt"
state A-installiert-2026120200
php admin/cli/checks.php --type=security --filter=defaultuserrole -v > "$OUT/A-checks.txt" 2>&1; log "checks.php exit $? (A)"
log "-- B: upgrade to 2026120400"
new_code | tee -a "$OUT/ablauf.txt"
php admin/cli/upgrade.php --non-interactive > "$OUT/B-upgrade.log" 2>&1; log "upgrade exit $?"
state B-nach-upgrade
php admin/cli/checks.php --type=security --filter=defaultuserrole -v > "$OUT/B-checks.txt" 2>&1; log "checks.php exit $? (B)"
php admin/cli/upgrade.php --non-interactive > "$OUT/B2-upgrade-erneut.log" 2>&1; log "second upgrade exit $?"
state B2-zweiter-upgrade-lauf
log "-- C: fresh install 2026120400"
fresh_db
php admin/cli/install_database.php --agree-license --adminpass="R21-$(head -c6 /dev/urandom | od -An -tx1 | tr -d ' \n')" \
  --adminemail=admin@example.invalid --fullname=R21 --shortname=R21 > "$OUT/C-install.log" 2>&1; log "install exit $?"
state C-frisch-2026120400
php admin/cli/checks.php --type=security --filter=defaultuserrole -v > "$OUT/C-checks.txt" 2>&1; log "checks.php exit $? (C)"
php "$H/r21_unrelated.php-cli" | tee -a "$OUT/zustand.txt"
php admin/cli/checks.php --type=security --filter=defaultuserrole -v > "$OUT/C2-checks-fremdes-recht.txt" 2>&1; log "checks.php exit $? (C2, unrelated right)"
# Leave no admin password behind in the logs.
sed -i -E 's/R21-[0-9a-f]{12}/R21-<redigiert>/g' "$OUT"/*.log "$OUT"/*.txt
log "== done"
