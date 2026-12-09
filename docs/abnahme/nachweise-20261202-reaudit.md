# Nachweise 2026120200 – Nacharbeit Re-Audit 2026120101

Gemeinsame Lieferung ADELE 0.8.0 (local, mod, enrol 2026120200) und tool_adeleautogroup 0.1.0-dev
(2026120200). Die vollständige Ergebnistabelle steht gemeinsam im Tool:
`tool_adeleautogroup/docs/abnahme/nachweise-20261202-reaudit.md`. Nachweise:
`adele-0.8.0-2026120200-nachweise.zip`, Kommentare: `adele-0.8.0-2026120200-kommentare.zip`
(tool #1–#6, local_adele #20).

Für die drei ADELE-Plugins (lokal, Moodle 4.5.16+, PHP 8.3, PostgreSQL 16 und MariaDB 10.11):

| Prüfung | Ergebnis |
|---|---|
| PHPUnit mit installiertem Tool (T20) | local 524 / 2194, mod 149 / 2476, enrol 75 / 283, Gruppe `adele_release` 70 / 331 – je Datenbank grün |
| local_adele #20 (N04) | `issue20_inverse_node_course_api_test` 8 Tests; Zwei-Prozess-Szenarien X02 (19 Prüfungen) und X03 (4) je Datenbank grün; Gegenproben I2–I8 rot |
| Statische Moodle-Plugin-CI-Schritte | local, mod, enrol alle `ok` (frische Werkzeugkette, moodle-cs 3.9.2, PHPCS 4.0.4, normaler Benutzer) |
| Preflight | P1–P9 grün gegen lokale Spiegel mit genau der Lieferung auf `development`; gegen GitHub vor dem Push nur P5 rot (`development` steht auf 2026120101, verlangt 2026120200) |
| Jest-Workflow (local_adele) | alle fünf Schritte grün |

Die Prüfkette (`docs/pruefkette/`) ist um das Nachspielen der Tool-Workflows (`ci_replay.py`,
`ci_services.sh`, `replay_integration.sh`, `delivery_repos.sh`), die Gate-, Pin- und
Verify-Gegenproben und den Abgleich der Tree-Pins mit den ZIPs (`zip_trees.sh`) erweitert; Anlass und
gemeinsame Ursache der roten CI-Läufe vom 01.12.2026 im Nachtrag ihrer `README.md`.
