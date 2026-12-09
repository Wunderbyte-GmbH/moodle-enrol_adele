"""Counter-checks of 01.12.2026, renewed for 2026120200 (re-audit 2026120101): each mutation re-introduces one
defect an audit named; the tests listed for it must turn red. U (N02 ownership migration), C (N03 cleanup and
privacy under the course lock), I (N04 local_adele node index), N (N05 repair) are new; L2 and I1 are replaced by
U1-U5 and I7. Test kinds: tool PHPUnit file, LOCAL:<file>, PLAYWRIGHT:<spec>, SCENARIO:<id> (two-process
integration scenario on the PostgreSQL integration site). Applied to the test site's copy only."""
import sys
root = '/home/claude/moodlefix/admin/tool/adeleautogroup/'
R = 'classes/local/reconciler.php'
M = {
 # M1 (renewed): refill after a manual removal - the phase no longer protects the exception.
 'M1_naive_refill': ([
  (R, """                if ($status === self::MANAGED) {
                    if (!$gm) {
                        $status = self::EXCLUDED;""",
      """                if ($status === self::MANAGED || $status === self::EXCLUDED) {
                    if (!$gm) {
                        $plan->status = self::ENDED;
                        $plan->end = true;
                        return $plan;"""),
 ], 'tests/reconciler_test.php tests/sources_test.php tests/race_test.php'),
 # M2 (renewed): remove a membership that is not the tool's own.
 'M2_remove_foreign': ([
  (R, "$plan->remove = $m->status === self::MANAGED && (int) $target->spec->removepolicy === 1 && self::owns($gm, $m);",
      "$plan->remove = (int) $target->spec->removepolicy === 1 && $gm !== null;"),
  (R, "                    if (self::owns($fresh, $m)) {", "                    if ($fresh) {"),
 ], 'tests/reconciler_test.php tests/race_test.php'),
 # M3 (renewed): end the phase on suspension - only qualifying sources count as alive.
 'M3_remove_on_suspension': ([
  (R, "            if ($alive || (!$stored && $qualifying)) {", "            if ($qualifying) {"),
 ], 'tests/reconciler_test.php tests/sources_test.php'),
 # M4 (renewed): ignore the opt-in and the revision.
 'M4_ignore_optin': ([
  (R, "if ($apply && (!(int) $config->enabled || ($revision !== null && $revision !== (int) $config->revision))) {", "if (false) {"),
  (R, "if (!(int) $config->enabled || ($revision !== null && $revision !== (int) $config->revision)) {", "if (false) {"),
 ], 'tests/safety_test.php tests/config_test.php'),
 # S1: store every current source, also the ones that never qualified (the old behaviour).
 'S1_store_nonqualifying': ([
  (R, "                $plan->sources = $this->new_sources($qualifying, $stored);",
      "                $plan->sources = $this->new_sources($current, $stored);"),
  (R, "        $plan->sources = array_values($qualifying);", "        $plan->sources = array_values($current);"),
 ], 'tests/sources_test.php'),
 # R1: no fresh check before removing (the snapshot decides).
 'R1_no_fresh_check_remove': ([
  (R, "                    if (self::owns($fresh, $m)) {", "                    if (self::owns($fresh, $m) || true) {"),
 ], 'tests/race_test.php'),
 # R2: no fresh check before adding.
 'R2_no_fresh_check_add': ([
  (R, "                if ($plan->add && $fresh) {", "                if (false) {"),
 ], 'tests/race_test.php'),
 # R3 (renewed, P0-04): ownership by component and itemid only - no persisted identity (gmid).
 'R3_no_identity': ([
  (R, "(int) ($m->gmid ?? 0) > 0 && (int) $gm->id === (int) $m->gmid\n            && ", ""),
 ], 'tests/race_test.php tests/legacy_test.php'),
 # R4: no rollback - a failure leaves a half-done person.
 'R4_no_rollback': ([
  (R, "                $transaction->rollback($e);", "                $transaction->allow_commit();"),
 ], 'tests/race_test.php'),
 # R5: no portions.
 'R5_no_portions': ([
  (R, "if ($apply && $mutates && $this->changes >= $this->maxchanges) {", "if (false) {"),
 ], 'tests/race_test.php'),
 # A1: activation without the preview revision.
 'A1_activation_ignores_revision': ([
  ('classes/local/course_config.php', "if ($on && $previewrevision !== null && $previewrevision !== (int) $config->revision) {",
   "if (false) {"),
 ], 'tests/actions_test.php'),
 # A2: no confirmation needed.
 'A2_no_confirmation': ([
  ('classes/local/actions.php', "if (in_array($action, self::CONFIRM, true) && empty($params['confirm'])) {", "if (false) {"),
 ], 'tests/actions_test.php'),
 # A3: repair of a working target.
 'A3_repair_always': ([
  ('classes/local/targets.php', "        if (!in_array($status, [self::MISSING, self::CONFLICT], true)) {\n            throw new \\moodle_exception('repair_notneeded'",
   "        if (false) {\n            throw new \\moodle_exception('repair_notneeded'"),
 ], 'tests/config_test.php'),
 # V1: the hidden host's name in group names.
 'V1_hidden_host_name': ([
  ('classes/local/names.php', "(int) $row->visible === 1 && (int) $row->catvisible === 1", "$row"),
 ], 'tests/security_test.php'),
 # P1 (renewed): no hold after a privacy deletion.
 'P1_no_privacy_hold': ([
  ('classes/privacy/provider.php', "                $mine = $ueids[$userid] ?? [];", "                $mine = [];"),
 ], 'tests/privacy/provider_test.php'),
 # P2: holds ignored by the run.
 'P2_hold_ignored': ([
  (R, "                if (isset($data->holds[$userid])) {", "                if (false) {"),
 ], 'tests/privacy/provider_test.php tests/race_test.php'),
 # O2 (P0-04/05): no re-check in the person's transaction - the snapshot decides.
 'O2_no_still_as_planned': ([
  (R, "            if (!$this->still_as_planned($target, $userid, $courseid, $m)) {", "            if (false) {"),
 ], 'tests/race_test.php'),
 # O3 (P0-04): the result of the removal is not checked.
 'O3_remove_unchecked': ([
  (R, "                        if (!$removed || $this->locked_membership($groupid, $userid)) {", "                        if (false) {"),
 ], 'tests/race_test.php'),
 # L1 (E1): the review keeps every legacy source, also the ones that do not qualify now.
 'L1_review_keeps_all': ([
  (R, "                        $DB->delete_records('tool_adeleautogroup_source', ['id' => $source->id]);\n                        $counts['dropped']++;",
      "                        $DB->set_field('tool_adeleautogroup_source', 'legacy', 0, ['id' => $source->id]);\n                        $counts['dropped']++;"),
 ], 'tests/legacy_test.php'),
 # H1 (E2/P0-05): a hold never ends (no end with the phase, no maximum duration).
 'H1_hold_never_ends': ([
  ('classes/local/cleanup.php', "            if (!$alive || ($limit !== null && (int) $hold->timecreated < $limit)) {", "            if (false) {"),
 ], 'tests/privacy/provider_test.php'),
 # H2 (E2): a hold without the identity of the enrolments it was made for.
 'H2_hold_without_identity': ([
  ('classes/privacy/provider.php', "                if (!$mine) {\n                    continue;\n                }", "                $mine = $mine ?: [0];"),
 ], 'tests/privacy/provider_test.php'),
 # G1 (P0-03): the repair of an existing-group target goes on as before (no repoint of the rule).
 'G1_link_without_repoint': ([
  ('classes/local/targets.php', "        if (self::is_existing($target)) {\n            self::repoint($target, $groupid, 'linked');\n            return;\n        }\n", ""),
 ], 'tests/config_test.php'),
 # G2 (P0-03): a new group without the grouping the rule names now (silently without grouping).
 'G2_recreate_ignores_grouping': ([
  ('classes/local/targets.php', "        if ($groupingid && !groups_get_grouping($groupingid)) {", "        if (false) {"),
 ], 'tests/config_test.php'),
 # G3 (P0-03): the default name of the repair form for g: as before (names::group throws).
 'G3_repair_page_old_name': ([
  ('repair.php', "if (targets::is_existing($target)) {", "if (false) {"),
 ], 'PLAYWRIGHT:repair.spec.js'),
 # I2 (local #20): a stale index row is answered instead of checked against the JSON.
 'I2_index_not_verified': ([
  ('LOCAL:classes/enrol_state.php', "            if (in_array($courseid, self::get_node_courseids_of_path((string) $row->json), true)) {", "            if (true) {"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php'),
 # I3 (local #20): no contract for an unknown or deleted course.
 'I3_no_deleted_course_contract': ([
  ('LOCAL:classes/enrol_state.php', "        if ($courseid <= 0 || !$DB->record_exists('course', ['id' => $courseid])) {", "        if ($courseid <= 0) {"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php'),
 # U1 (N02): the proof accepts a row of the same second as its record (>=).
 'U1_proof_same_second': ([
  ('classes/local/migration.php', "'(gm.timeadded > m.timecreated OR", "'(gm.timeadded >= m.timecreated OR"),
 ], 'tests/legacy_test.php'),
 # U2 (N02): the proof without the time of the installation (a real own row of the same second as its record is not proven).
 'U2_proof_without_installation': ([
  ('classes/local/migration.php', "'(gm.timeadded > m.timecreated OR gm.timeadded > :installed)'", "'(gm.timeadded > m.timecreated)'"),
 ], 'tests/legacy_test.php'),
 # U3 (N02): the identities the first 2026120101 step took over are not checked again.
 'U3_no_recheck_of_first_step': ([
  ('classes/local/migration.php', "        if (!$step) {\n            return;\n        }", "        if (true) {\n            return;\n        }"),
 ], 'tests/legacy_test.php'),
 # U4 (N02): an unclear row stays managed until a run (ledger, course page and reports say "managed").
 'U4_unclear_stays_managed': ([
  ('classes/local/migration.php', "            self::mark_foreign(\"id $in\", $inparams);\n", ""),
  ('classes/local/migration.php', "            self::mark_foreign(\"id $in\", $inparams);\n", ""),
 ], 'tests/legacy_test.php'),
 # U5 (N02): a row without proof is taken over all the same.
 'U5_unproven_taken_over': ([
  ('classes/local/migration.php', "$row->proven ? (int) $row->gmid : self::UNCLEAR", "(int) $row->gmid"),
 ], 'tests/legacy_test.php'),
 # C1 (N03 a): the hold cleanup reads outside the lock and deletes what it read (barrier between read and delete).
 'C1_holds_read_outside_lock': ([
  ('classes/local/cleanup.php', "            reconciler::hook('cleanup', ['what' => 'holds', 'courseid' => $id]);\n            $count += (int) lock::try_course($id, fn() => self::expired_holds_of($id, $now));",
   "            $count += self::expired_holds_of($id, $now);"),
  ('classes/local/cleanup.php', "        foreach (array_chunk($ended, adele_adapter::CHUNK) as $chunk) {\n            [$insql, $params] = $DB->get_in_or_equal($chunk);\n            $DB->delete_records_select('tool_adeleautogroup_hold'",
   "        reconciler::hook('cleanup', ['what' => 'holds', 'courseid' => $courseid]);\n        foreach (array_chunk($ended, adele_adapter::CHUNK) as $chunk) {\n            [$insql, $params] = $DB->get_in_or_equal($chunk);\n            $DB->delete_records_select('tool_adeleautogroup_hold'"),
 ], 'SCENARIO:C01'),
 # C2 (N03 b): the ledger retention reads outside the lock and deletes what it read.
 'C2_ledger_read_outside_lock': ([
  ('classes/local/cleanup.php', "            reconciler::hook('cleanup', ['what' => 'ledger', 'courseid' => $courseid]);\n", ""),
  ('classes/local/cleanup.php', "                self::sources($ids);\n                reconciler::hook('cleanup-delete'",
   "                reconciler::hook('cleanup', ['what' => 'ledger', 'courseid' => $courseid]);\n                self::sources($ids);\n                reconciler::hook('cleanup-delete'"),
  ('classes/local/cleanup.php', "lock::try_course($courseid, fn() => self::in_transaction($delete))", "self::in_transaction($delete)"),
 ], 'SCENARIO:C02'),
 # C3 (N03 c): the privacy deletion of all users reads the people before the course lock.
 'C3_privacy_people_read_before_lock': ([
  ('classes/privacy/provider.php', "        $lock = \\tool_adeleautogroup\\local\\lock::course($courseid);\n        $transaction = null;",
   "        if ($userids === null) {\n            $userids = array_map('intval', $DB->get_fieldset_select('tool_adeleautogroup_member', 'DISTINCT userid',\n                'courseid = ?', [$courseid]));\n        }\n        $lock = \\tool_adeleautogroup\\local\\lock::course($courseid);\n        $transaction = null;"),
 ], 'SCENARIO:C03'),
 # C4 (N03): a failure in the middle of a cleanup is committed, not rolled back.
 'C4_cleanup_no_rollback': ([
  ('classes/local/cleanup.php', "            $transaction->rollback($e);\n        }\n        $transaction->allow_commit();",
   "            $transaction->allow_commit();\n            throw $e;\n        }\n        $transaction->allow_commit();"),
 ], 'tests/cleanup_test.php'),
 # C5 (N03): records written after a course or person was deleted stay (no orphan sweep).
 'C5_no_orphan_sweep': ([
  ('classes/local/cleanup.php', "    public static function orphans(): int {\n        global $DB;", "    public static function orphans(): int {\n        global $DB;\n        return 0;"),
 ], 'tests/cleanup_test.php'),
 # N1 (N05): repair onto the group of a rule without target, policy not checked.
 'N1_link_without_policy_check': ([
  ('classes/local/targets.php', "            if ($spec->mapkey === 'g:' . $groupid && $spec->conflict) {", "            if (false) {"),
 ], 'tests/config_test.php'),
 # I4 (N04): refresh without the path lock (two refreshes at once).
 'I4_refresh_without_lock': ([
  ('LOCAL:classes/node_index.php', "        $lock = self::lock($learningpathid);\n        try {\n            return self::in_transaction(fn() => self::sync($learningpathid)[1]);\n        } finally {\n            $lock->release();\n        }",
   "        return self::in_transaction(fn() => self::sync($learningpathid)[1]);"),
 ], 'SCENARIO:X02'),
 # I5 (N04): the read API repairs the index (writes on a read, also in the preview).
 'I5_read_api_writes': ([
  ('LOCAL:classes/enrol_state.php', "        // The index (#20) bounds the work by the paths that name the course;", "        node_index::rebuild();\n        // The index (#20) bounds the work by the paths that name the course;"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php SCENARIO:X03'),
 # I6 (N04): the rebuild indexes a copy of the JSON read before it reached the path.
 'I6_rebuild_pre_read_json': ([
  ('LOCAL:classes/node_index.php', "    public static function set_test_hook(", "    /** @var array Mutation I6. */\n    public static $pre = [];\n\n    public static function set_test_hook("),
  ('LOCAL:classes/node_index.php', "        sort($ids);\n", "        sort($ids);\n        self::$pre = $DB->get_records_menu('local_adele_learning_paths', null, '', 'id, json');\n"),
  ('LOCAL:classes/node_index.php', "        $stored = $DB->get_field('local_adele_learning_paths', 'json', ['id' => $learningpathid]);",
   "        $stored = self::$pre[$learningpathid] ?? $DB->get_field('local_adele_learning_paths', 'json', ['id' => $learningpathid]);"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php SCENARIO:X02'),
 # I7 (N04, replaces I1): a save through local_adele does not keep the index.
 'I7_write_without_index': ([
  ('LOCAL:classes/node_index.php', "                $result = $write();\n                self::sync($learningpathid);\n                return $result;", "                $result = $write();\n                return $result;"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php'),
 # I8 (N04): path and index are not written as one (no transaction).
 'I8_write_not_atomic': ([
  ('LOCAL:classes/node_index.php', "            return self::in_transaction(function () use ($learningpathid, $write) {\n                $result = $write();\n                self::sync($learningpathid);\n                return $result;\n            });",
   "            $result = $write();\n            self::sync($learningpathid);\n            return $result;"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php'),
}
if sys.argv[1] == '--list':
    for k, v in M.items():
        print(k, v[1])
    sys.exit(0)
name = sys.argv[1]
for f, old, new in M[name][0]:
    p = ('/home/claude/moodlefix/local/adele/' + f[6:]) if f.startswith('LOCAL:') else root + f
    s = open(p).read()
    assert old in s, (name, f, old[:70])
    s = s.replace(old, new, 1)
    open(p, 'w').write(s)
print('applied', name)
