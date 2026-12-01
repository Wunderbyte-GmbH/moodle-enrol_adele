"""Counter-checks of 01.12.2026 (renewed for 2026120101: R3 by identity; O, L, H, G, I new): each mutation re-introduces one defect the audit named; the tests
listed for it must turn red. Applied to the test site's copy only."""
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
 ], 'tests/privacy/provider_test.php'),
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
 # L2 (E1/P0-04): the migration takes over every old marker without the proof of origin.
 'L2_migration_takes_all_markers': ([
  ('classes/local/migration.php', "                AND gm.timeadded >= m.timecreated\",", "\","),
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
 # I1 (local #20): local_adele does not keep its inverse index on save.
 'I1_index_not_kept': ([
  ('LOCAL:classes/learning_paths.php', "            node_index::refresh((int) $id, (string) $data->json);", "            // no index"),
  ('LOCAL:classes/learning_paths.php', "            node_index::refresh((int) $id, (string) $data->json);", "            // no index"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php'),
 # I2 (local #20): a stale index row is answered instead of checked against the JSON.
 'I2_index_not_verified': ([
  ('LOCAL:classes/enrol_state.php', "            if (in_array($courseid, self::get_node_courseids_of_path((string) $row->json), true)) {", "            if (true) {"),
 ], 'LOCAL:tests/issue20_inverse_node_course_api_test.php'),
 # I3 (local #20): no contract for an unknown or deleted course.
 'I3_no_deleted_course_contract': ([
  ('LOCAL:classes/enrol_state.php', "        if ($courseid <= 0 || !$DB->record_exists('course', ['id' => $courseid])) {", "        if ($courseid <= 0) {"),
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
