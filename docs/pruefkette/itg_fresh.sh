#!/bin/bash
# Fresh disposable integration sites (itg = PostgreSQL, itgm = MariaDB): drop the itg_ tables, empty the data roots.
mariadb -uroot moodle -N -e "SELECT CONCAT('DROP TABLE \`', table_name, '\`;') FROM information_schema.tables WHERE table_schema='moodle' AND table_name LIKE 'itg\\_%'" | mariadb -uroot moodle
PGPASSWORD=moodle psql -h 127.0.0.1 -U moodle -d moodle -q -c "DO \$\$ DECLARE r record; BEGIN FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename LIKE 'itg\\_%' LOOP EXECUTE 'DROP TABLE ' || quote_ident(r.tablename) || ' CASCADE'; END LOOP; END \$\$;"
find /home/claude/moodledata_itg /home/claude/moodledata_itgm -mindepth 1 -maxdepth 1 -exec rm -rf {} +
echo fresh
