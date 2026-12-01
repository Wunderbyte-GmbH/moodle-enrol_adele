#!/bin/bash
# Each mutation must turn its tests red (pgsql). The site's copies are restored afterwards.
# Test kinds: tool PHPUnit file, LOCAL:<local_adele PHPUnit file>, PLAYWRIGHT:<spec> (browser run).
S=/tmp/claude-0/-home-claude/de0bba9f-befc-51ef-8a1d-618fae4c7428/scratchpad/mut1202
cd /home/claude/moodlefix
OUT=$S/results.txt
: > $OUT
restore() {
  rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report \
    --exclude results.json /home/claude/gh/moodle-tool_adeleautogroup/ admin/tool/adeleautogroup/
  rsync -a --delete --exclude .git --exclude node_modules --exclude 'vue3/node_modules' --exclude 'tests/e2e/node_modules' \
    --exclude coverage --exclude test-results --exclude playwright-report /home/claude/gh/moodle-local_adele/ local/adele/
}
python3 -I $S/mutate.py --list | while read -r m files; do
  [ -n "${ONLY:-}" ] && [[ " $ONLY " != *" $m "* ]] && continue
  restore
  python3 -I $S/mutate.py $m >> $OUT || { echo "NOT APPLIED $m" >> $OUT; continue; }
  red=0
  for f in $files; do
    case $f in
      PLAYWRIGHT:*)
        spec=${f#PLAYWRIGHT:}
        log=$(NO_SYNC=1 PW_ARGS="$spec" bash $S/pw_nosync.sh 2>&1)
        echo "$log" | grep -aE "✓|✘|passed|failed" | sed "s|^|  $spec: |" >> $OUT
        echo "$log" | grep -q "^exit 0$" || red=1 ;;
      LOCAL:*)
        log=$(vendor/bin/phpunit local/adele/${f#LOCAL:} 2>&1)
        echo "$log" | grep -E "^[0-9]+\) |^Tests:|^OK" | sed "s|^|  $f: |" >> $OUT
        echo "$log" | grep -qE "^OK \(" || red=1 ;;
      *)
        log=$(vendor/bin/phpunit admin/tool/adeleautogroup/$f 2>&1)
        echo "$log" | grep -E "^[0-9]+\) |^Tests:|^OK" | sed "s|^|  $f: |" >> $OUT
        echo "$log" | grep -qE "^OK \(" || red=1 ;;
    esac
  done
  [ $red = 1 ] && echo "RESULT $m: RED (detected)" >> $OUT || echo "RESULT $m: GREEN (NOT DETECTED)" >> $OUT
  echo >> $OUT
done
restore
echo restored >> $OUT
