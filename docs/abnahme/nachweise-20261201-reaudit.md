# Nachweise 2026120101 – Nacharbeit Re-Audit 2026120100

Gemeinsame Lieferung ADELE 0.8.0 (local, mod, enrol 2026120101) und tool_adeleautogroup 0.1.0-dev
(2026120101). Nachweise: `adele-0.8.0-2026120101-nachweise.zip`, Kommentare:
`adele-0.8.0-2026120101-kommentare.zip` (tool #1–#6, local_adele #20). Fachliche Entscheidungen
E1–E4: `docs/architektur.md` Abschnitt 9.

| Prüfung | Ergebnis (lokal, Moodle 4.5.16+, PHP 8.3, PostgreSQL 16 und MariaDB 10.11) |
|---|---|
| PHPUnit tool | 84 Tests je Datenbank grün; mit T18 2.000 (`ADELEAUTOGROUP_PERF_FULL=1`) 85 |
| PHPUnit local/mod/enrol mit installiertem Tool (T20) | 521 / 149 / 75, Gruppe `adele_release` 70 – je Datenbank grün |
| Behat | 4 Szenarien, 52 Schritte (PostgreSQL, ohne JavaScript) |
| Integration M01–M08, L01, P01, G01, X01 | 116 Prüfungen je Datenbank, alle grün |
| Upgrade U01, U02 vom Paket 2026112800 | je Datenbank U01A 3, U02A 1, U01B 7, U02B 4, M08 3 – grün |
| Playwright | 19/19 (Chromium, PostgreSQL); p95 der Vorschau bei 10 parallelen Anfragen 1,54 s |
| T18 | 25/100/500/2.000 Personen je Datenbank; No-op 1 Write |
| Gegenproben | 28 Mutationen, alle rot (7 nach der Formatkorrektur erneut) |
| Story-Abdeckung | 25/25 Stories, 126 Verweise, 0 Probleme |
| Statische Schritte | Tool und ADELE alle `ok`; PHPMD 56 Hinweise triagiert, PHPCPD 1 Fund |
| Jest-Workflow (local_adele) | alle fünf Schritte grün |
| Paket M09 | Installationsarchiv aus Git (`adeleautogroup/`), AG_release_compare PASS – nur im Nachweis |

Nicht gezeigt: GitHub-Läufe und Release-Gate auf dem neuen Commit (entstehen mit dem Push;
Preflight P5 bis dahin rot, Pins leer), Browser auf MariaDB, Behat mit JavaScript.
