#!/bin/bash
# Replay every job of integration.yml for one database locally (ci_replay.py), as GitHub would run
# it on the delivered commit: separate DB service instances (ci_services.sh), reset before each job,
# companions from the local delivery repositories (ADELE_REPO_BASE), the tool overlay committed on
# the repository's history (--base). Large work trees are removed after each job, logs stay.
#   [JOBS="scenarios upgrade-2026112800 upgrade-2026120100 t20"] replay_integration.sh pgsql|mariadb OUT_ROOT
set -uo pipefail
db=${1:?db}; root=${2:?out}
mkdir -p "$root"
export ADELE_REPO_BASE=${ADELE_REPO_BASE-file:///home/claude/replay/repos}
SRC=${SRC:-/home/claude/gh/moodle-tool_adeleautogroup} BASE=/home/claude/cmp_main/tool
bash /tmp/ci_services.sh start
run() {  # job key matrix...
  local job=$1 key=$2; shift 2
  local w="$root/$key"
  if [[ $job == t20 ]]; then
    [[ $db == pgsql ]] && bash /tmp/ci_services.sh reset-pg postgres '' '' || bash /tmp/ci_services.sh reset-my ''
  else
    [[ $db == pgsql ]] && bash /tmp/ci_services.sh reset-pg moodle moodle moodle || bash /tmp/ci_services.sh reset-my root
  fi
  local t0=$(date +%s)
  python3 -I /tmp/ci_replay.py integration.yml "$job" "$@" --src "$SRC" --work "$w" --base "$BASE" > "$root/$key.log" 2>&1
  local rc=$?
  echo "$key: exit $rc ($(( $(date +%s) - t0 ))s)" | tee -a "$root/00-summary.txt"
  rm -rf "$w/moodle" "$w/plugin/node_modules" "$w/_tree"
}
want() { [[ -z "${JOBS:-}" || " $JOBS " == *" $1 "* ]]; }
want scenarios && run scenarios "scenarios-$db" database=$db
want upgrade-2026112800 && run upgrade "upgrade-2026112800-$db" database=$db from=2026112800
want upgrade-2026120100 && run upgrade "upgrade-2026120100-$db" database=$db from=2026120100
want t20 && run t20 "t20-$db" database=$db
echo "DONE $db"
