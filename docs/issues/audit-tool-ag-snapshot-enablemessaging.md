# Audit-Werkzeug AG_snapshot.sql: Spalte `groups.enablemessaging` gibt es in Moodle 4.5 nicht

**Herkunft:** Integrations-CI von tool_adeleautogroup 2026120100 (Nacharbeit Audit 01.12.2026),
erster Lauf der Snapshots des Auditors gegen Moodle 4.5.16+ (Build 20261117).
**Art:** Fehler im lesenden Nachweiswerkzeug des Auditors (nicht im Plugin).

## Befund (belegt)

`AG_snapshot.sql` (SHA-256 `d57b2bfc…de04`, aus `ADELE_AutoGroup_0.1.0_Audit_Nachweise_20261201.zip`)
enthält

```sql
SELECT 'GROUP', id, MD5(name), enablemessaging FROM __P__groups WHERE courseid = __C__ ORDER BY id;
```

Auf PostgreSQL 16 bricht der Snapshot damit ab:

```
ERROR:  column "enablemessaging" does not exist
LINE 1: SELECT 'GROUP', id, MD5(name), enablemessaging FROM itg_grou...
```

Die Tabelle `groups` hat in Moodle 4.5 die Spalten `id courseid idnumber name description
descriptionformat enrolmentkey picture visibility participation timecreated timemodified`
(`lib/db/install.xml`). `enablemessaging` ist ein Parameter von `groups_create_group()`; der
Zustand liegt in `message_conversations` (`component = 'core_group'`, `itemtype = 'groups'`,
`itemid = groups.id`, `enabled`).

## Vorschlag

```sql
SELECT 'GROUP', g.id, MD5(g.name), (SELECT COUNT(1) FROM __P__message_conversations mc
        WHERE mc.component = 'core_group' AND mc.itemtype = 'groups' AND mc.itemid = g.id AND mc.enabled = 1)
  FROM __P__groups g WHERE g.courseid = __C__ ORDER BY g.id;
```

(PostgreSQL und MariaDB; 0 = Gruppennachrichten aus, D09.)

## Umgang bis zur Korrektur

Die Integrations-CI (`tests/integration/run.sh`) prüft die drei Werkzeuge unverändert gegen ihre
SHA-256 und verwendet für den Lauf eine Kopie, in der **nur** diese Zeile so ersetzt ist; der Diff
liegt jedem Lauf als `00-audit-tools-abweichung.diff` bei. Sobald der Auditor eine korrigierte
Fassung liefert, wird sie als Ganzes übernommen (`tests/integration/audit/PROVENANCE.md`) und die
Ersetzung entfällt.

## Akzeptanzkriterien

- [ ] `AG_snapshot.sql` läuft auf Moodle 4.5 gegen PostgreSQL und MariaDB ohne Fehler.
- [ ] Die GROUP-Zeile weist den Nachrichtenzustand der Gruppe aus.
