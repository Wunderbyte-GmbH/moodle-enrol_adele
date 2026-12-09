# [SECURITY] Risiko-Kennzeichnung der Autorenrechte: `local/adele:edit` (Standardrolle „user“), `canmanage`, `assist` ohne RISK_XSS

> Neuer Befund bei local_adele #21 (2026-12-04, Lieferung 2026120400). Nicht Teil von #21:
> #21 betrifft die Leserechte (`mod/adele:readinstance`). Hier geht es um die Rechte, mit denen
> HTML **geschrieben** wird.

## Befund (belegt, Code-Stand 2026120400)

`local_adele/db/access.php`:

| Capability | captype | Archetypen | riskbitmask |
|---|---|---|---|
| `local/adele:edit` | write | **user** | – |
| `local/adele:canmanage` | write | manager, teacher | – |
| `local/adele:assist` | write | manager, teacher | – |

- Wer einen Pfad anlegt oder bearbeitet (`save_learningpath`: `check_access()` = `canmanage` oder
  `assist` oder Editor-Eintrag; Bearbeiten: `require_lp_editor_access()`), schreibt HTML in die
  Rückmeldungstexte der Bedingungen (`feedback_before/_inbetween/_after`, `information`) und in
  die Kursbeschreibungen eines Knotens (`course_node_id_description[*].description`). Diese Felder
  rendert die Vue-Oberfläche mit `v-html`.
- Seit 2026120400 (#21) gehen sie an **Lesende** (nicht Editor/in des Pfades) nur gereinigt hinaus
  (`output_guard`, HTML Purifier). An die **Editor/innen** desselben Pfades gehen sie bewusst
  unverändert (sie bearbeiten weiter, was geschrieben wurde) – HTML einer Mit-Editorin wird in der
  Editoransicht ungefiltert gerendert.
- Moodle kennzeichnet Rechte, mit denen Inhalte für andere veröffentlicht werden, mit RISK_XSS
  (z. B. `moodle/course:update`). Die drei Autorenrechte tragen keine Risikokennzeichnung.
- `local/adele:edit` ist der Standardrolle „user“ erlaubt. Es ist laut Kommentaren in
  `get_learningpath.php` keine Grenze (die Dienste prüfen selbst); die Kennzeichnung „write“ für
  alle Angemeldeten ist dennoch irreführend. Mit RISK_XSS würde `core_defaultuserrole` erneut
  kritisch – die Frage ist also die Rolle des Rechts, nicht nur seine Kennzeichnung.

## Vorschlag (Entscheidung beim Auftraggeber)

1. `canmanage` und `assist`: RISK_XSS ergänzen (die Halter schreiben HTML, das andere sehen).
2. `local/adele:edit`: entweder entfernen bzw. auf `captype => 'read'` ohne Archetyp „user“
   zurücknehmen (die Dienste prüfen ohnehin Editor-Eintrag oder `canmanage`) – oder die
   HTML-Felder beim Speichern reinigen (`clean_text` in `save_learning_path`), dann auch für
   Mit-Editor/innen.
3. Zusammen mit `local_adele-issue-full-capability-model-redesign.md` entscheiden.

## Abnahmekriterien (Vorschlag)

- Risikokennzeichnung der Autorenrechte entspricht dem, was sie erlauben; Upgrade aktualisiert
  die Metadaten (Versionssprung), Rollenanpassungen bleiben erhalten.
- `core_defaultuserrole` bleibt OK; kein Archetyp „user“ hält ein Recht mit RISK_XSS.
- Gespeichertes HTML einer Editorin führt bei einer anderen Editorin kein Skript aus (PHPUnit
  über die Dienste, Browser-Regression).
