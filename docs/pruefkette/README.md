# Prüfkette vor jeder Lieferung (Stand 2026-11-23, ergänzt bis 2026-12-02)

Anlass: Der Moodle-Plugin-CI-Lauf vom 2026-11-23 auf `2026112300` war rot
(codechecker in local und mod, grunt in mod), obwohl die lokale Prüfung grün
war. Ursachen (belegt):

1. **Andere Werkzeugversion.** Die CI installiert `moodle-plugin-ci` bei
   jedem Lauf neu (`composer create-project moodlehq/moodle-plugin-ci ^4`)
   und löst dabei auch die Abhängigkeiten neu auf. Am 2026-11-23 bekam sie
   4.5.12 mit moodle-cs 3.9.2 und PHP_CodeSniffer 4.0.4. Lokal lag noch eine
   einmal installierte 4.5.11 mit moodle-cs 3.7.0 und PHPCS 3.13.6. Die neue
   Regel `PSR12.Files.FileHeader` meldete in vier unveränderten Dateien je
   eine fehlende Leerzeile; die alte Version kannte die Regel nicht.
2. **Anderer Benutzer, andere Eingabe.** Die CI arbeitet als normaler
   Benutzer auf einem Git-Checkout. Lokal liefen die Prüfungen als root auf
   einer Kopie ohne `.git`. moodle-plugin-ci 4.5.12 (symfony/filesystem
   5.4.56) übernimmt beim Kopieren die Dateirechte. Die schreibgeschützten
   Git-Objekte bleiben daher schreibgeschützt, und grunt scheitert beim
   Zurückkopieren seiner Sicherung („Failed to copy …/.git/objects/pack/…
   Permission denied“). Als root fällt das nie auf. Lokal nachgestellt:
   4.5.11 grün, 4.5.12 als normaler Benutzer rot, mit `chmod -R u+w .git`
   grün.

## Aufbau

| Skript | Prüft |
|---|---|
| `ci_preflight.py` | Was die CI vor dem ersten Test ablehnt: Container, Platzhalter, Matrix, Begleit-Versionen, entfernte Dateien, Release-Artefakt (Nachtrag 2026-11-28) |
| `ci_gate.sh` | Die statischen Schritte der Moodle Plugin CI so, wie die CI sie ausführt (Details unten); ruft zuerst `ci_preflight.py` |
| `ci_gate_tool.sh` | Dasselbe für tool_adeleautogroup mit den Schritten seiner Workflows |
| `run_tool_e2e_ci.sh` | Browserlauf des Tools mit der Eingabe der CI (Variablen nur über die Übertragungszeile des Workflows) |
| `pu_tool.sh` | PHPUnit des Tools (und weiterer Suiten über `SUITES`) auf beiden Datenbanken, `INIT=1` nach Schemaänderung; T18-Zahlen nach `/tmp/t18_<db>.txt` |
| `jest_ci.sh` | Die `run`-Schritte von `local_adele/.github/workflows/jest.yml` wörtlich und in ihrer Reihenfolge, auf einer frischen Kopie ohne `node_modules`: Bundle-Gate, Installation, Jest, Lint-Gate, Build-Probe |
| `package.sh` | Baut die ZIPs **nur**, wenn beide oben grün sind; sonst bricht es mit „PACKAGE REFUSED“ ab. Seit 2026120101 liefert es nur die Repository-Überlagerungen; das Installationsarchiv des Tools (M09) entsteht im Nachweis (`release/`) |
| `sync_work.sh` | Bringt den Arbeitsstand in die Testseite (startet den Webserver neu – **nie während eines Browserlaufs**) |
| `upg_run.sh` | Upgrade-Szenarien des Tools: frische Seite mit einem Vorbuild (`2026112800` oder `2026120100`), U01A/U02A/U03A, Code des neuen Builds, Upgrade, U01B/U02B/U03B/M08 (`pgsql` oder `mariadb`; `ADMINPASS` setzen) – seit 2026120101, Vorbuild wählbar seit 2026120200 |
| `itg_full.sh` | Alle Integrationsszenarien des Tools (M01–M08, L01, P01, G01, X01, C01–C03, X02, X03) auf beiden Wegwerfseiten (`itg` PostgreSQL, `itgm` MariaDB) – seit 2026120101, C/X02/X03 seit 2026120200 |
| `t18_full.sh` | Tool-Suite mit T18 in voller Größe (bis 2.000 Personen) und Gruppe `adele_release`, beide Datenbanken, ohne Parallellast – seit 2026120101 |
| `tool_repo_compare.sh` | Die Tool-Überlagerung gegen `main` des Tool-Repositorys: neu, geändert, unverändert, zu löschen (Re-Audit P0-01) – seit 2026120101 |
| `ci_services.sh` | Getrennte Datenbankinstanzen für nachgespielte GitHub-Jobs (PostgreSQL 55432, MariaDB 33306); `reset-pg`/`reset-my` je Job wie die Service-Container des Workflows – seit 2026120200 |
| `ci_replay.py` | Spielt einen Job eines Tool-Workflows Schritt für Schritt nach, wie der Runner ihn ausführt: Checkout = Überlagerung als Commit auf der Repository-Historie, Ports auf die getrennten Instanzen, `GITHUB_ENV`/`GITHUB_PATH`/Artefakte wie auf GitHub; jeder andere `uses:`-Schritt gilt als nicht nachgespielt und macht den Job rot – seit 2026120200 (Anlass: CI-Schritte, die lokal nie liefen) |
| `replay_integration.sh` | Alle Jobs von `integration.yml` für eine Datenbank mit `ci_replay.py` (Szenarien, Upgrade von 2026112800 und 2026120100, T20/T18) – seit 2026120200 |
| `delivery_repos.sh` | Lokale Spiegel der drei ADELE-Repositories mit einem Commit genau der Überlagerung (wie nach dem Push); gibt Commit und Tree aus – Grundlage der Tree-Pins und des Nachspielens – seit 2026120200 |
| `gate_checks.sh`, `gate_fixture.py`, `gh_stub.py` | Gegenproben des Release-Gates: das Gate läuft auf dem zu liefernden Commit gegen Fixture-Läufe (ein `gh`-Stellvertreter beantwortet `gh api` und `gh run download` aus Dateien); grün im Normalfall, je ein eingebauter Fehler muss rot werden – seit 2026120200 |
| `itg_fresh.sh` | Leert die beiden Wegwerfseiten (`itg_`-Tabellen, Datenverzeichnisse) vor einer Neuinstallation – seit 2026120200 |
| `mutationen/` | Gegenproben (`mutate.py`: Varianten mit den Tests, die rot werden müssen; `run.sh`; `pw_nosync.sh` für Browser-Gegenproben) – seit 2026120101 hier abgelegt |

`ci_gate.sh` im Einzelnen:

1. **Werkzeug wie in der CI:** `moodle-plugin-ci` wird bei jedem Lauf frisch
   installiert, mit demselben Befehl wie in der CI. Gibt es dabei einen
   Fehler, ist das Gate rot; ein altes Werkzeug wird nicht ersatzweise
   genommen. Die Versionen werden ausgegeben.
2. **Eingabe wie in der CI:** Jedes Plugin wird so bereitgestellt wie der
   Checkout der CI: die Dateien der Lieferung (dieselben Ausschlüsse wie
   `package.sh`) plus ein Git-Repository, an seinem Platz im Moodle-Baum.
   Die Kopie der Testseite liegt so lange außerhalb des Baums.
3. **Benutzer wie in der CI:** Alle Schritte laufen als normaler Benutzer
   (`claude`), nicht als root.
4. **Optionen wie in der CI:** Sie werden aus der `moodle-plugin-ci.yml`
   des Plugins gelesen:
   - Ausschlüsse: `tests/fixtures` plus `ignore_paths`, dazu
     `mustache_ignore_names`, geschrieben als `.moodle-plugin-ci.yml` wie
     bei `install`;
   - `codechecker --max-warnings`;
   - grunt, außer bei `disable_grunt`;
   - phpmd nur als Bericht, die CI scheitert nicht daran;
   - die vorbereitenden Zeilen aus `extra_plugin_runners`, wo die CI sie
     ausführt (`GITHUB_WORKSPACE` mit dem Checkout in `./plugin`).
   - seit 2026-11-26 auch `ignore_names` und `codechecker_ignore_paths`
     wie der gemeinsame Workflow. `phpdocchecker_ignore_paths` wirkt dort
     nicht (moodle-plugin-ci liest `PHPDOC_IGNORE_PATHS`), also auch hier
     nicht.
5. Das Ergebnis lautet **GATE GREEN** oder **GATE RED**, der Exit-Code
   ist entsprechend gesetzt.

Belegt (2026-11-23), in beide Richtungen:

- **Auf dem ausgelieferten Stand `2026112300`** meldet das Gate genau die
  Befunde der CI:
  - dieselben vier Dateien mit derselben Regel;
  - grunt in mod mit „Failed to copy“.
- **Nach den Korrekturen** ist es grün.
- **Gegenprobe:** Mit einer der vier Dateien im alten Zustand und ohne die
  `chmod`-Zeile im Workflow ist es wieder rot.

## Was das Gate nicht abfangen kann

Die CI löst `^4` bei **jedem** Lauf neu auf. Erscheint zwischen meiner
Prüfung und deinem CI-Lauf eine neue Version von moodle-plugin-ci oder
moodle-cs, kann sie neue Regeln mitbringen. Das Gate zeigt die geprüften
Versionen; ein späterer CI-Lauf mit höheren Versionen ist daran erkennbar.
Abhilfe wäre, die Version in der CI festzuschreiben. Das betrifft den
gemeinsamen Workflow von Wunderbyte; siehe Issue-Entwurf
`issues/catalyst-moodle-workflows-pin-plugin-ci.md`.

## Ablauf vor jeder Lieferung (verbindlich)

1. PHPUnit auf PostgreSQL und MariaDB, voller Lauf.
2. Browser-Gesamtlauf wie in der CI (jede Suite auf frisch befüllter
   Testseite), **ohne** gleichzeitigen Abgleich.
3. `package.sh`; das schließt `ci_gate.sh` und `jest_ci.sh` ein.
4. Lieferung nur, wenn alles grün ist.

## Nachtrag 2026-11-27: Kommentare und Nachweise je Lieferung

- `repovergleich.py <git-dir> <ref> <zip> <titel>`: vergleicht ein Plugin-ZIP Byte
  für Byte mit einem Commit (nur lesend). Ausgabe: zu löschen, neu, geändert.
- `pack_nachweise.sh` (REL, V, N, K): baut `adele-<release>-kommentare.zip` und
  `adele-<release>-nachweise.zip`. Dazu ergänzt es Repository-Vergleiche,
  SHA-256 jeder Datei der ZIPs, Gate- und Jest-Protokoll von `package.sh` und
  diese Skripte.
- `e2e_all2.sh` sichert je Suite `test-results` (Bildschirmfotos, Videos, Traces
  bei Fehlern) und den Ausschnitt des Serverlogs unter `/tmp/results_<plugin>_<suite>`.

## Nachtrag 2026-11-28: Lieferung so prüfen, wie das Repository sie bekommt

- `gitexport.py <git-dir> <ref> <ziel>`: schreibt den vollständigen Baum eines
  Commits (nur lesend). `git archive` taugt dafür nicht, weil es `vue3/` wegen
  `export-ignore` auslässt.
- `overlay_check.sh` (aus `package.sh`) legt die neue ZIP über `origin/development`.
  Das bildet ab, was beim Übernehmen passiert: Entpacken löscht nichts. Dann listet
  es die Dateien, die im Repository zu löschen sind, und lässt das Bundle-Gate von
  local ohne und mit diesen Löschungen laufen. Mit den Löschungen muss es grün
  sein, sonst verweigert `package.sh` das Paket.
- Auslöser: Das Bundle-Gate war auf `f618e747` rot, weil `FeedbackModal.vue` im
  Repository blieb, obwohl die Lieferung es entfernt hatte.

## Nachtrag 2026-11-28: Preflight (`ci_preflight.py`)

Anlass: vier rote CI-Läufe, die das Gate nicht sehen konnte, weil sie vor dem ersten Prüfschritt
scheiterten (belegt aus den Logs):

- **124786856802, 124786949585, 124787005615** (Release gate in local, mod, enrol): Der Dienst
  `mysql:8.4` startete nicht – „MYSQL_USER="root", MYSQL_USER and MYSQL_PASSWORD are for configuring a
  regular user and cannot be used for the root user“. Alle sechs Jobs je Lauf brachen beim
  Container-Start ab. Behoben: `MYSQL_USER` beim mysql-Dienst entfernt.
- **124819020909** (tool_adeleautogroup, main): lief auf dem uninitialisierten Template-Commit
  `2ce5ee5` – `add-plugin {{GITHUBUSER}}/moodle-{{COMPONENT}}`.

`ci_preflight.py <plugin> [--branch …] [--siblings …]` prüft deshalb vor dem Gate, aus den Dateien der
Lieferung: YAML gültig (P1), keine Template-Platzhalter (P2), Dienst-Container startfähig (P3, die
Regel der MySQL-Entrypoint), Matrix nur Moodle 4.5 und kein PHP 8.1 (P4), Begleit-Plugins je Branch
mindestens in der Version, die `version.php` verlangt (P5, liest die entfernten Branches der
Geschwister-Klone), entfernte Dateien nicht vorhanden (P6), Release-Artefakt per `git archive` (P7).
`ci_gate.sh` und `ci_gate_tool.sh` rufen es als ersten Schritt auf; rot heißt Gate rot.

Gegenprobe: auf `origin/development` (vor dem Fix) meldet P3 in allen drei Plugins den Fehler; auf
dem Template-Commit des Tools meldet P2 die Platzhalter; auf der ersten Tool-Lieferung meldet P5,
dass Branch `main` die ADELE-`main`-Stände (2026100728 < 2026112800) installiert hätte.

Grenze: Container werden nicht gestartet (hier kein Docker-Daemon). P3 kennt nur die belegten Regeln
der Images; ein neuer Image-Fehler wird erst in der CI sichtbar.

### Nachtrag 2026-11-28, 16 Uhr: P8/P9 und Browserlauf mit CI-Eingabe

Lauf 124859891677 (tool_adeleautogroup, Playwright): `seed.php` gab 14 Variablen aus, der Workflow
übertrug mit dem Muster `[A-Z_][A-Z_]*` nur 10 – `ADELEAUTOGROUP_G1_ID` u. a. fehlten, der erste
Journey-Test scheiterte mit „selectOption: options[0]: expected object, got undefined“. Das
Fehlerbündel enthielt nur das Serverlog, weil es nach `error-context.md` suchte, das Playwright 1.49
nicht schreibt. Lokal war alles grün, weil die Seed-Ausgabe direkt mit `.` eingelesen wurde.

- `ci_preflight.py` P8: jede Variable eines `seed*.php` muss zum Übertragungsmuster des Workflows
  passen; P9: Fehlerbündel nicht allein über `error-context.md`.
- `run_tool_e2e_ci.sh`: Browserlauf, bei dem die Variablen **nur** über die Übertragungszeile des
  Workflows (aus der YAML gelesen) in den Testprozess gelangen (`env -i`).

Gegenprobe: mit dem Workflow von `origin/main` (8593e22) lokal derselbe Fehler (14 ausgegeben, 10
übertragen, Test 6 rot, 0 `error-context.md`); Preflight P8/P9 rot. Mit dem Fix 14/14, 8/8 grün.

## Seit 2026120100

- `package.sh` packt auch das Tool und baut dessen **Installationsarchiv** aus Git (Wurzel
  `adeleautogroup/`, SHA-256) und vergleicht es mit `AG_release_compare.sh` des Auditors (M09).
- `run_tool_e2e_ci.sh` nimmt `PW_ARGS` (z. B. eine einzelne Spec).
- Die Integrationsszenarien M01–M08, L01, U01 liegen im Tool (`tests/integration/run.sh`, eigene
  Wegwerf-Seite, lesendes Datenbankkonto); siehe dort `README.md`.


## Nachtrag 2026-12-02: wiederkehrende CI-Fehler des Tools – gemeinsame Ursache

Die roten Läufe vom 01.12.2026 (Logs 126412307476 und die vier Hauptjobs samt Coverage) hatten
dieselbe Ursache wie die davor: **Schritte und Dateien der Workflows, die lokal nie ausgeführt
wurden.** Belegt:

1. `tests/integration/ci/moodle.sh` und `site.sh` fehlten im Commit, weil `.gitignore` ein
   ungebundenes `ci/` enthielt (`git check-ignore -v`); lokal lagen die Dateien vor.
2. Der neue Verify-Schritt verglich byte-genau und stieß auf die `phpunit.xml`, die
   `moodle-plugin-ci install` in jedes Plugin schreibt – lokal lief der Schritt nie.
3. `run.sh` startete `scenario.php` aus dem Checkout statt aus dem installierten Plugin
   (`config.php` nicht gefunden) – lokal liegen Checkout und Installation am selben Ort.

Gegenmaßnahme (seit 2026120200, vor jeder Lieferung):

- `tools/tree_check.py` (auch als CI-Job „Stale files“ und Schritt 1 des Release-Gates): jeder
  Pfad, den Workflows und Skripte aufrufen, ist im Git-Tree des Commits; nichts Getracktes ist
  ignoriert. Gegenprobe: auf 7404c8a meldet es die vier fehlenden Aufrufe.
- `ci_replay.py` spielt die Jobs der Tool-Workflows auf dem Commit nach, wie er gepusht wird
  (getrennte Datenbankinstanzen, Begleiter aus `delivery_repos.sh`). Nicht nachspielbar sind
  Schritte, die Binärdownloads brauchen (`moodle-plugin-ci install` lädt Node, Playwright-Browser
  aus dem Netz); sie werden als NOT REPLAYED ausgewiesen, nicht als grün.


## Nachtrag 2026-12-04: local_adele #21 und CI-Nachträge vom 02.12.2026

Neu bzw. aktualisiert (die Fassungen, mit denen die Nachträge vom 02.12.2026 und die Lieferung
2026120400 geprüft wurden):

- `tree_diff.sh` (CI-01): gelieferte Überlagerung gegen den gepushten Tree nach Pfad, Blob und Modus.
- `site_client_check.sh` (CI-02): Logikprobe des Client-Bootstraps von `site.sh` mit Stellvertretern.
- `delivery_repos.sh`, `zip_trees.sh`: Trees mit den Modi des Repositorys (`core.fileMode=false`).
- `ci_replay.py`: `if:` wie der Runner (Statusfunktionen, `steps.X.outcome`), `--needs`.
- `gate_checks.sh`, `gate_fixture.py`: Gate-Gegenproben 20 Fälle, `ci-record`-Zählungen.
- `wt_tree.sh`, `wt_vs_dev.sh`: Tree eines Arbeitsstands, wie er gepusht würde; Unterschied zu
  `origin/development`.
- `r21_evidence.sh` mit `r21_state.php-cli`, `r21_overrides.php-cli`, `r21_unrelated.php-cli` (PHP-Skripte für die Kommandozeile; Endung nicht `.php`, damit der Codechecker des Plugins sie nicht als Plugin-Code prüft) (#21, AK5/AK6):
  Wegwerfseite je Datenbank – Neuinstallation des GitHub-Stands, Rollenanpassungen,
  `core_defaultuserrole`; Upgrade auf die Arbeitsstände; zweiter Upgrade-Lauf; Neuinstallation der
  Lieferung; ein fremdes riskantes Recht der Standardrolle. Admin-Passwort zufällig, in den Logs
  geschwärzt.
- `mut21.sh` (#21): Gegenproben gegen `output_guard` und seine Aufrufer; `pu_final21.sh`: Endläufe
  nach den Gegenproben auf neu installierten Testseiten.
