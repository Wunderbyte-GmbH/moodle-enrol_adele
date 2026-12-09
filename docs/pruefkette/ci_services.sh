#!/bin/bash
# Separate database instances for replaying GitHub workflow jobs locally (ci_replay.py), so a job's
# "services" never touch the development databases: PostgreSQL on 127.0.0.1:55432, MariaDB on
# 127.0.0.1:33306. Usage: ci_services.sh start|stop|reset-pg <user> <password> <db>|reset-my [root password, default root; '' = none]
set -euo pipefail
PG=/tmp/ci_svc/pg; MY=/tmp/ci_svc/my; BIN=$(ls -d /usr/lib/postgresql/*/bin | tail -1)
case ${1:?} in
  start)
    mkdir -p /tmp/ci_svc
    if [[ ! -d $PG ]]; then mkdir -p $PG; chown postgres $PG; su postgres -c "$BIN/initdb -D $PG -U postgres --auth=trust -E UTF8 >/dev/null"; fi
    su postgres -c "$BIN/pg_ctl -D $PG -o '-p 55432 -k /tmp' -l /tmp/ci_svc/pg.log status >/dev/null" \
      || su postgres -c "$BIN/pg_ctl -D $PG -o '-p 55432 -k /tmp' -l /tmp/ci_svc/pg.log -w start >/dev/null"
    if [[ ! -d $MY ]]; then mkdir -p $MY; chown mysql:mysql $MY; mariadb-install-db --user=mysql --datadir=$MY >/dev/null 2>&1; fi
    if ! mariadb-admin --socket=/tmp/ci_svc/my.sock ping >/dev/null 2>&1; then
      (setsid nohup /usr/sbin/mariadbd --user=mysql --datadir=$MY --port=33306 --bind-address=127.0.0.1 \
        --socket=/tmp/ci_svc/my.sock --pid-file=/tmp/ci_svc/my.pid --character-set-server=utf8mb4 \
        --collation-server=utf8mb4_unicode_ci --skip-log-bin > /tmp/ci_svc/my.log 2>&1 &)
      for i in $(seq 1 60); do mariadb-admin --socket=/tmp/ci_svc/my.sock ping >/dev/null 2>&1 && break; sleep 0.5; done
    fi
    echo "services: pg $(su postgres -c "$BIN/pg_isready -h 127.0.0.1 -p 55432 -q" && echo up) my $(mariadb-admin --socket=/tmp/ci_svc/my.sock ping 2>/dev/null)" ;;
  stop)
    su postgres -c "$BIN/pg_ctl -D $PG -m fast stop" >/dev/null 2>&1 || true
    [[ -f /tmp/ci_svc/my.pid ]] && kill "$(cat /tmp/ci_svc/my.pid)" 2>/dev/null || true ;;
  reset-pg)
    user=${2:?}; pass=${3:-}; db=${4:-}
    psql -h 127.0.0.1 -p 55432 -U postgres -q -v ON_ERROR_STOP=1 <<SQL
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname IS NOT NULL AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS moodle;
DROP ROLE IF EXISTS ag_audit;
DO \$\$ BEGIN IF '$user' <> 'postgres' THEN EXECUTE 'DROP ROLE IF EXISTS $user'; EXECUTE 'CREATE ROLE $user LOGIN SUPERUSER PASSWORD ''$pass'''; END IF; END \$\$;
SQL
    [[ -n "$db" ]] && psql -h 127.0.0.1 -p 55432 -U postgres -q -c "CREATE DATABASE $db OWNER $user ENCODING 'UTF8'" || true ;;
  reset-my)
    rp=${2-root}
    mariadb --socket=/tmp/ci_svc/my.sock -uroot -e "DELETE FROM mysql.global_priv WHERE User = ''; FLUSH PRIVILEGES; DROP DATABASE IF EXISTS moodle; CREATE DATABASE moodle DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
      DROP USER IF EXISTS 'ag_audit'@'%'; CREATE USER IF NOT EXISTS 'root'@'%' IDENTIFIED BY '$rp'; ALTER USER 'root'@'%' IDENTIFIED BY '$rp';
      GRANT ALL ON *.* TO 'root'@'%' WITH GRANT OPTION; ALTER USER 'root'@'localhost' IDENTIFIED VIA mysql_native_password USING PASSWORD('$rp') OR unix_socket; CREATE USER IF NOT EXISTS 'moodle'@'%' IDENTIFIED BY 'moodle';
      GRANT ALL ON moodle.* TO 'moodle'@'%'; FLUSH PRIVILEGES;" ;;
esac
