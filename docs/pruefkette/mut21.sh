#!/bin/bash
# local_adele #21: counter-checks. Each variant breaks one part in the test site's copy; the tests
# that hold it must go red. The copy is restored from the work copy after each variant.
set -u
OUT=$1; mkdir -p $OUT; M=/home/claude/moodlefix
cd $M
run() { # name file pattern tests...
  local name=$1 file=$2 py=$3; shift 3
  python3 -I -c "import sys; p=sys.argv[1]; s=open(p).read(); exec(sys.argv[2]); open(p,'w').write(s)" "$M/$file" "$py"
  if diff -q "$M/$file" "/home/claude/gh/moodle-$(echo $file | cut -d/ -f1)_adele/$(echo $file | cut -d/ -f3-)" >/dev/null; then echo "$name: NOT APPLIED" | tee -a $OUT/ergebnis.txt; return; fi
  vendor/bin/phpunit "$@" > $OUT/$name.log 2>&1; rc=$?
  echo "$name: exit $rc $(grep -E '^OK|^Tests:' $OUT/$name.log | tail -1)" | tee -a $OUT/ergebnis.txt
  bash /tmp/sync_work.sh >/dev/null
}
: > $OUT/ergebnis.txt
T=local/adele/tests/issue21_output_guard_test.php
run G1-relation-ohne-guard local/adele/classes/learning_paths.php \
  "s=s.replace('\$record->json = output_guard::clean_path_json(\$record->json);','')" $T
run G2-learningpath-ohne-guard local/adele/classes/external/get_learningpath.php \
  "s=s.replace(\"\$learningpath['json'] = output_guard::clean_path_json(\$learningpath['json']);\",'')" $T
run G3-guard-fuer-editoren-auch local/adele/classes/external/get_learningpath.php \
  "s=s.replace(\"if (!isset(\$learningpaths[\$params['learningpathid']]) && isset(\$learningpath['json'])) {\",\"if (isset(\$learningpath['json'])) {\")" $T
run G4-ohne-vorlagen local/adele/classes/output_guard.php \
  "s=s.replace('\$cleaned = self::clean_templates(\$condition[\'data\']);','\$cleaned = \$condition[\'data\'];')" $T
run G5-ohne-user_path_relation local/adele/classes/output_guard.php \
  "s=s.replace('\$cleaned = self::clean_feedback(\$relation[\'feedback\']);','\$cleaned = \$relation[\'feedback\'];')" $T
run G6-ohne-kursbeschreibung local/adele/classes/output_guard.php \
  "s=s.replace(\"\$data['course_node_id_description'][\$key]['description'] = self::clean(\$course['description']);\",'')" $T
run G7-timed-mitgereinigt local/adele/classes/output_guard.php \
  "s=s.replace(\"if (is_string(\$key) && substr(\$key, -6) === '_timed') {\",'if (false) {')" $T
run G8-text-wird-gereinigt local/adele/classes/output_guard.php \
  "s=s.replace(\"if (strpbrk(\$html, '<>&') === false) {\",'if (false) {')" $T
run A1-fremder-pfad-erlaubt local/adele/classes/external/get_learningpath.php \
  "s=s.replace('!\$issubscribed\n            && ','false && ')" $T
echo DONE >> $OUT/ergebnis.txt
