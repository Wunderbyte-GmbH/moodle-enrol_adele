#!/bin/bash
# Zip the three plugins and the tool (contents at the zip root, as before - the overlay for the
# repositories) and list files removed since $PREV; for the tool also the installation archive (M09).
set -e
# No package without the gate (2026-11-23): the static Moodle Plugin CI steps
# as the CI runs them (fresh toolchain, staged checkout, runner user) and the
# Jest workflow step by step. A red gate stops here.
if [ "${SKIP_GATE:-}" != "I know" ]; then
  bash /tmp/ci_gate.sh > /tmp/gate_last.log 2>&1 || { grep -E "^(FAIL|GATE)" /tmp/gate_last.log; echo "PACKAGE REFUSED: ci_gate red (/tmp/gate_last.log)"; exit 1; }
  bash /tmp/jest_ci.sh > /tmp/jest_last.log 2>&1 || { grep -E "^(FAIL|SKIP)" /tmp/jest_last.log; echo "PACKAGE REFUSED: Jest workflow red (/tmp/jest_last.log)"; exit 1; }
  echo "gate green: $(grep -c '^ok' /tmp/gate_last.log) static steps, Jest workflow $(grep -c '^OK' /tmp/jest_last.log) steps"
fi
V=${V:-2026120101}
PREV=${PREV:-2026120100}
# The installation archive is evidence only (01.12.2026: deliver only the repository overlays).
EVID=${EVID:-/home/claude/evidence_wip}
REL=$EVID/release
mkdir -p $REL
OUT=/mnt/user-data/outputs
for spec in ${PLUGINS:-local_adele:moodle-local_adele mod_adele:moodle-mod_adele enrol_adele:moodle-enrol_adele \
    tool_adeleautogroup:moodle-tool_adeleautogroup}; do
  name=${spec%%:*}; src=/home/claude/gh/${spec#*:}
  tmp=$(mktemp -d)
  rsync -a --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report --exclude coverage \
    --exclude 'blob-report' --exclude '.nyc_output' --exclude results.json "$src/" "$tmp/"
  rm -f "$OUT/$name-$V.zip"
  (cd "$tmp" && zip -qr -X "$OUT/$name-$V.zip" .)
  if [ "$name" = tool_adeleautogroup ]; then
    # The installation archive exactly from git (root adeleautogroup/, export-ignore honoured) of a
    # local commit of exactly this delivery, compared byte for byte with the auditor's tool (M09).
    (cd "$tmp" && git init -q && git add -A && git -c user.name=package -c user.email=package@example.invalid \
      commit -q -m "tool_adeleautogroup $V" && git rev-parse HEAD > "$REL/$name-$V-install.commit")
    sha=$(cat "$REL/$name-$V-install.commit")
    rm -f "$REL/$name-$V-install.zip"
    git -C "$tmp" archive --format=zip --prefix=adeleautogroup/ "$sha" -o "$REL/$name-$V-install.zip"
    (cd "$REL" && sha256sum "$name-$V-install.zip" > "$name-$V-install.zip.sha256")
    bash "$src/tests/integration/audit/AG_release_compare.sh" "$tmp" "$sha" "$REL/$name-$V-install.zip" \
      > "$REL/$name-$V-install.compare.txt" 2>&1 || { cat "$REL/$name-$V-install.compare.txt"; echo "PACKAGE REFUSED: M09"; exit 1; }
    tail -1 "$REL/$name-$V-install.compare.txt"
  fi
  rm -rf "$tmp"
  if [ -f "$OUT/$name-$PREV.zip" ]; then
    unzip -Z1 "$OUT/$name-$PREV.zip" | sort > /tmp/old_$name.txt
    unzip -Z1 "$OUT/$name-$V.zip" | sort > /tmp/new_$name.txt
    echo "== $name removed since $PREV:"
    comm -23 /tmp/old_$name.txt /tmp/new_$name.txt
  fi
done
ls -la $OUT/*-$V.zip
# The tool as the repository receives it: against main (re-audit P0-01).
V=$V OUT=$OUT bash /tmp/tool_repo_compare.sh | tee $EVID/repository-tool.log
# The delivery as the repository receives it: what to delete, and the bundle
# gate on ZIP-over-development with those deletions (2026-11-28, CI red on
# f618e747: FeedbackModal.vue stayed in the repository).
[ -n "${PLUGINS:-}" ] || V=$V OUT=$OUT bash /tmp/overlay_check.sh | tee /tmp/overlay_last.log
[ "${PIPESTATUS[0]}" = 0 ] || { echo "PACKAGE REFUSED: bundle gate red on ZIP over development"; exit 1; }
