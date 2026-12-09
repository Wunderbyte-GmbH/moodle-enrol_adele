#!/bin/bash
# Logic check of the client bootstrap of tests/integration/ci/site.sh (CI-02) without network:
# the function client() is taken from site.sh as it is and run with stand-ins for sudo, apt-get and
# dpkg-query on a PATH without a database client: present; two transient failures then success;
# permanent failure (clear stop, apt output shown). Not a fresh-runner test (no packages installed).
#   site_client_check.sh SITE_SH OUT_DIR
set -uo pipefail
site=${1:?site.sh}; out=${2:?out}; rm -rf "$out"; mkdir -p "$out"
fn=$(sed -n '/^client() {/,/^}/p' "$site")
run() {  # name, failures before success (99 = never), client present?
  local name=$1 fails=$2 present=$3 d; d=$(mktemp -d)
  mkdir -p "$d/bin" "$d/tmp"; echo 0 > "$d/count"
  cat > "$d/bin/sudo" <<S
#!/bin/bash
exec "\$@"
S
  cat > "$d/bin/apt-get" <<S
#!/bin/bash
n=\$(cat $d/count)
if [[ \$1 == update ]]; then echo "Hit:1 http://azure.archive.ubuntu.com/ubuntu jammy InRelease"; exit 0; fi
n=\$((n+1)); echo \$n > $d/count
if (( n <= $fails )); then echo "E: Failed to fetch http://azure.archive.ubuntu.com/.../libdbi-perl_1.643-3ubuntu0.4_amd64.deb  404  Not Found"; exit 100; fi
printf '#!/bin/bash\necho "mariadb from 11.8.3-MariaDB, client 15.2 for debian-linux-gnu (x86_64)"\n' > $d/bin/mariadb; chmod +x $d/bin/mariadb
echo "Setting up mariadb-client ..."
S
  cat > "$d/bin/dpkg-query" <<S
#!/bin/bash
echo "  package: mariadb-client 1:10.6.22-0ubuntu0.22.04.1 (stand-in)"
S
  cat > "$d/bin/sleep" <<S
#!/bin/bash
echo "(sleep \$1 s)"
S
  chmod +x "$d/bin/"*
  [[ $present == yes ]] && printf '#!/bin/bash\necho "mariadb  Ver 15.1 Distrib 10.6.22-MariaDB"\n' > "$d/bin/mariadb" && chmod +x "$d/bin/mariadb"
  ( export PATH="$d/bin:/usr/bin:/bin"; tmp=$d/tmp; set -e; eval "$fn"
    # mariadb in /usr/bin of this machine would hide the case - only the stand-in directory counts.
    command() { if [[ $1 == -v && $2 == mariadb ]]; then [[ -x $d/bin/mariadb ]]; else builtin command "$@"; fi; }
    client mariadb mariadb-client ) > "$out/$name.log" 2>&1
  echo "$name: exit $? - $(grep -E 'database client|::error::' "$out/$name.log" | tr '\n' ' ')"
  rm -rf "$d"
}
{
run 01-client-present 0 yes
run 02-two-transient-failures-then-installed 2 no
run 03-permanent-failure 99 no
} | tee "$out/00-summary.txt"
