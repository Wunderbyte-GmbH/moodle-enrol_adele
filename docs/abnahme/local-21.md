### Abnahmeprotokoll – ralferlebach/moodle-local_adele #21 (Risikokennzeichnung `mod/adele:readinstance`, Standardrolle)

- Issue: „Security: Audit and correct mod/adele:readinstance risk classification (default user role)“
  (local_adele #21). Befund: `core_defaultuserrole` **CRITICAL** auf Moodle 4.5.16 mit AdeLe 0.8.0,
  verursacht durch `mod/adele:readinstance` (RISK_XSS, Archetyp `user` CAP_ALLOW).
- Begleit-Repositories: mod_adele (Kennzeichnung, Tests), local_adele (Ausgabe, Tests, Bundle),
  enrol_adele (Protokoll, CHANGELOG, Prüfkette), tool_adeleautogroup (Lockstep 2026120400).
- Lieferung **2026120400**, Release 0.8.1 (local, mod, enrol), Tool 0.1.0-dev 2026120400.
  Ausgangsstand: GitHub `development` local `e480fb7e`, mod `f4a0ab8b`, enrol `909f4ed7` (2026120200).
  Commit-SHA der Lieferung: **offen** (entsteht mit dem Push).

#### AK1 – Inventar (alle Verwendungen, nachvollziehbar)

Gesucht in mod, local, enrol und Tool (PHP, JS/TS/Vue, Mustache, Behat, Workflows) nach
`adele:readinstance` und nach den Aufrufern der Stellen, die es prüfen.

| Stelle | Art | Was das Recht dort gewährt |
|---|---|---|
| mod `db/access.php` | Definition | captype `view`, CONTEXT_COURSE, Archetyp `user` CAP_ALLOW; bis 2026120200 RISK_XSS |
| mod `classes/local/view_mode.php::for_context()` | PHP | Reihenfolge `local/adele:teacheredit` → Lehrendenansicht, `local/adele:viewparticipants` → Lehrendenansicht nur lesend, **`mod/adele:readinstance` → Teilnehmeransicht**, sonst keine |
| mod `view.php` | Seite | nach `require_login($course, true, $cm)` (Kurszugang) `view_mode::for_context()`; Teilnehmeransicht = `local_adele/initview` mit `view=student` (Mustache, Werte escaped; Meldung über `s()`) |
| mod `lib.php` (Kursseite, `view == 1`) | Rendering | dasselbe auf der Kursseite (eingeloggt, nicht Gast) |
| mod `classes/external/get_node_course_access.php::require_teacher_view()` | AJAX | verlangt die **Lehrenden**ansicht; die Teilnehmeransicht reicht dort nicht |
| mod `classes/local/context_contract.php::view_for()`/`for_cm()` | PHP | dieselbe Reihenfolge für eine beliebige Person; Grundlage der Gruppen-/Live-Dienste |
| local `classes/cohort.php::require_view()` | AJAX (indirekt) | `get_group_overview` (Teilnehmerseite: Rangliste der eigenen Gruppe, Namen `PARAM_TEXT`) verlangt die Teilnehmeransicht; `get_non_learners`, `get_node_people`, `get_live_snapshot` verlangen die Lehrendenansicht |
| local `tests/live_groups_api_matrix_test.php`, mod `tests/view_mode_test.php` | Tests | Rollenmatrix der Dienste, Ansicht je Rolle |
| enrol, Tool | – | keine Verwendung |

Nicht über `readinstance`, aber Teil der Teilnehmeransicht (gelesen, weil sie die Inhalte liefern):
`local_adele_get_user_path_relation` (eigener Pfad: `local/adele:view` + Eigentümerprüfung bzw.
Lehrendenrecht in einem einbettenden Kurs), `local_adele_get_learningpath` (Editor/in, Abonnent/in,
Lehrende, Verwaltende), `local_adele_update_user_path_relation`.

#### AK2 – Kennzeichnung nach dem tatsächlichen Risiko

- Das Recht **schreibt nichts** und lässt niemanden Inhalte für andere veröffentlichen; es öffnet
  die Teilnehmeransicht. Die Inhalte, die diese Ansicht als HTML rendert, schreiben die
  **Autor/innen** des Pfades (`canmanage`, `assist`, Editor-Eintrag) – nicht die Lesenden.
- Dass das Lesen fremdes HTML nicht vertraut, ist jetzt durch den Code belegt (AK4): alles, was die
  Ansicht als HTML rendert, geht gereinigt hinaus. Damit trägt das Recht kein XSS-Vertrauen mehr.
- Neu: `riskbitmask => RISK_PERSONAL` (mod `db/access.php`, mit Begründung im Kommentar): je nach
  Einstellung „userlist“ zeigt die Ansicht Namen und Fortschritt der eigenen Gruppe.
- Keine kosmetische Umetikettierung: die Reinigung (AK4) ist Voraussetzung und Teil dieser
  Lieferung; die Tests halten beides zusammen fest.

#### AK3 – nur der eigene, erlaubte Pfad; serverseitig

- Teilnehmeransicht nur mit Kurszugang (`require_login($course, …, $cm)`; Dienste
  `validate_context`) und dem Recht in der Aktivität; Verbot in der Aktivität → keine Ansicht, auch
  nicht über `context_contract` (mod `readinstance_risk_test::test_authorisation`).
- Direkte Anfragen mit fremden IDs: andere Lernende desselben Kurses erhalten weder den Pfad der
  ersten Person noch den Pfad selbst (`issue21_output_guard_test::test_other_learner_reads_nothing_by_id`,
  `required_capability_exception`). Bestehend: `teacher_scope_test`, `live_groups_api_matrix_test`,
  `external_read_services_test`, IDOR-Prüfungen in `get_lp_user_path_relation` (#586/#588).

#### AK4 – sichere Ausgabe; gespeichertes und reflektiertes XSS

- HTML-Senken der Teilnehmeransicht (Vue `v-html`): `UserFeedbackBlock.vue` (Rückmeldungen),
  `NodeInformation.vue` (Info-Texte), `ExpandNodeInformation.vue` (Kursbeschreibung des Knotens;
  `summary` war schon serverseitig `format_text`). Übrige `v-html`: Rollenbeschreibung
  (`role_get_description`, Verwaltung) und Ersatztext der Zugangsanfrage (`format_text`
  FORMAT_PLAIN) – nicht von Lernenden oder Autor/innen.
- local `classes/output_guard.php::clean_path_json()`: Rückmeldungen (`completion.feedback`,
  `user_path_relation[*].feedback`, ohne `*_timed`, die als Text gerendert werden),
  `course_node_id_description[*].description` und die Vorlagen der Bedingungen (`feedback_*`,
  `information`) über `clean_text(FORMAT_HTML)`. Angewendet in
  `learning_paths::get_learning_user_relation()` und in `get_learningpath` für alle, die den Pfad
  nicht bearbeiten. Gespeichert wird unverändert.
- Editor: `ModalCourse.vue` wandelte HTML über `innerHTML` eines Seitenelements in Text (ein
  `onerror` lief) → `composables/htmlText.js` (DOMParser).
- Belege: `issue21_output_guard_test` (über die Dienste: Skript, `onerror`, `onload`,
  `javascript:` entfernt, Markup bleibt; Editor/in erhält das Geschriebene; Textfelder und Pfade ohne
  Markup unverändert; Parameter der Lesedienste nur `PARAM_INT`/`PARAM_BOOL` → kein reflektiertes
  XSS); Jest `htmlText.spec.js` (kein Element der Seite wird erzeugt).

#### AK5 – Neuinstallation und Upgrade

- Versionssprung mod_adele 2026120200 → **2026120400** (local, enrol, Tool im Lockstep). Moodle
  ruft beim Upgrade jedes Plugins `update_capabilities()` auf; das schreibt die Kennzeichnung aus
  `db/access.php` und lässt `role_capabilities` (Rollenanpassungen) unberührt. Keine eigene
  Migration, keine Rollenrücksetzung.
- PHPUnit `test_upgrade_updates_risk_and_keeps_overrides`: alte Kennzeichnung + Anpassungen (eigene
  Rolle ALLOW, Studierende PROHIBIT im Kurs) → `update_capabilities('mod_adele')` → RISK_PERSONAL,
  Anpassungen gleich; zweiter Lauf ändert nichts.
- Einmalnachweis (Wegwerfseiten, beide Datenbanken): siehe Nachweise.

#### AK6 – Sicherheitsprüfung

- `test_core_defaultuserrole_check`: OK mit ADELE; ein fremdes riskantes Recht der Standardrolle
  (`moodle/course:update`) → CRITICAL (andere Befunde bleiben sichtbar); die alte Kennzeichnung →
  CRITICAL. `test_no_adele_capability_of_the_default_user_role_is_critical`: kein ADELE-Recht der
  Standardrolle mit RISK_XSS/CONFIG/DATALOSS.
- Einmalnachweis mit `admin/cli/checks.php` vor und nach dem Upgrade, siehe Nachweise.

#### AK7 – Verträglichkeit, nichts Fremdes

- Geändert: mod `db/access.php`, `version.php`, neuer Test; local `output_guard.php` (neu),
  `learning_paths.php` (eine Zeile), `external/get_learningpath.php`, `ModalCourse.vue`,
  `composables/htmlText.js` (neu), Bundle, `version.php`, Tests; enrol `version.php`, CHANGELOG,
  dieses Protokoll, Issue-Entwurf, Prüfkette; Tool Version, Pins, CHANGELOG, Testkorrektur
  `legacy_test` (CI-Befund vom 02.12.2026, eigener Abschnitt im Tool-Kommentar).
- Keine Datenbankänderung, keine Rollenrücksetzung, keine Umgehung der Prüfung.

#### Nicht Teil von #21 (neuer Befund)

`docs/issues/local_adele-issue-authoring-capabilities-risk.md`: Autorenrechte ohne
Risikokennzeichnung (`local/adele:edit` für die Standardrolle, `canmanage`, `assist`); HTML einer
Mit-Editorin in der Editoransicht.

#### Nachweise

Nachweis-ZIP `adele-0.8.1-2026120400-nachweise.zip` (lokal: Moodle 4.5.16+ Build 20261117,
PHP 8.3.6, PostgreSQL 16.15, MariaDB 10.11).

- **Einmalnachweis Neuinstallation/Upgrade/Sicherheitsprüfung** (`r21/`, je Datenbank,
  `docs/pruefkette/r21_evidence.sh`):
  - A – Neuinstallation des GitHub-Stands (local `e480fb7e`, mod `f4a0ab8b`, enrol `909f4ed7`,
    je 2026120200 / 0.8.0; Tool `0285cee`): `riskbitmask` 4 (RISK_XSS);
    `admin/cli/checks.php --type=security --filter=defaultuserrole`: **CRITICAL**. Danach
    Rollenanpassungen der Seite: eigene Rolle ALLOW (System), Studierende PROHIBIT (Kurs), Gast
    PREVENT (System) – 4 Zeilen `role_capabilities`.
  - B – Upgrade auf die Arbeitsstände 2026120400 / 0.8.1 mit `admin/cli/upgrade.php`: Exit 0;
    `riskbitmask` 8 (RISK_PERSONAL); Prüfung **OK**; dieselben 4 Zeilen (SHA-1 vor = nach).
    Zweiter Upgrade-Lauf: nichts geändert.
  - C – Neuinstallation 2026120400: `riskbitmask` 8, Prüfung **OK**; mit `moodle/course:update`
    für die Standardrolle: **CRITICAL** (fremde Befunde bleiben sichtbar).
  - Hinweis: `tool/dataprivacy:requestdelete` ist RISK_DATALOSS, die Prüfung zählt es ohne
    automatische Löschfreigabe nicht (Moodle-Kern) – daher OK.
  - Die Upgrade-Läufe nutzten die Trees der Arbeitsstände vor dem Eintragen dieses Abschnitts:
    local (`@covers` im neuen Test), enrol (Dokumentation) und Tool (Pins, Dokumentation)
    unterscheiden sich vom gelieferten Stand nur darin (`repository/`), am ausgeführten Code nichts.
- **PHPUnit** (mit installiertem Tool): local 529, mod 154, enrol 75, `adele_release` 70 je
  PostgreSQL und MariaDB grün; nach den Gegenproben auf neu installierten Testseiten mod 154, Tool 94,
  `issue21_output_guard_test` 5 je Datenbank grün.
- **Jest-Workflow** (local_adele, Schritte von `jest.yml` auf frischer Kopie): Bundle-Gate,
  Installation, Jest 901/901 (113 Suites), Lint-Gate, Build-Probe grün.
- **Statische Moodle-Plugin-CI-Schritte** (`ci_gate.sh`, moodle-plugin-ci 4.5.13, moodle-cs 3.9.2,
  PHPCS 4.0.4): local, mod, enrol alle `ok` (im ersten Lauf: 5 Warnungen „@covers fehlt“ im neuen
  local-Test – Klassen-Docblock hinter Attributen – und enrol `savepoints` über ein Verzeichnis ohne
  Leserecht in `docs/pruefkette/mutationen`; beides behoben, zweiter Lauf grün). Preflight gegen
  GitHub nur P5 rot: `development` steht auf 2026120200, verlangt 2026120400 – löst sich mit dem Push.
- **Gegenproben** (`mutationen/`): ohne Reinigung in `get_learning_user_relation`, ohne Reinigung in
  `get_learningpath`, Reinigung auch für Editor/innen, ohne Vorlagen, ohne `user_path_relation`,
  ohne Kursbeschreibung, `*_timed` mitgereinigt, fremder Pfad erlaubt – je rot;
  `access.php` mit RISK_XSS (Testseite neu installiert) – 4 von 5 rot; Vertrag ohne bzw. immer mit
  Teilnehmeransicht – rot (für „ohne“ Test ergänzt, vorher grün); Jest mit der alten
  `innerHTML`-Umsetzung – 2 von 4 rot (in jsdom läuft der Handler). Gleichwertig und grün: die
  Abkürzung für Texte ohne `< > &`.

- **Entscheidung:** codeseitig und lokal vollständig; DoD „GitHub-CI am Commit“ und
  „Schließen erst nach Nachweis“ stehen aus (Push).
