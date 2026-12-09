#!/bin/bash
# Pre-delivery gate: the static part of Moodle Plugin CI, reproduced as the CI
# runs it (re-built 2026-11-23 after CI run 45... failed on codechecker and
# grunt although the old local mirror was green):
#
#  1. SAME TOOLCHAIN: moodle-plugin-ci is installed fresh on every run exactly
#     as the CI installs it (catalyst ci.yml: composer create-project
#     moodlehq/moodle-plugin-ci ^4, --no-dev). The CI resolves "^4" and its
#     dependencies (moodle-cs, PHP_CodeSniffer, symfony/*) anew on every run;
#     a toolchain installed once drifts away from it - the cause of the
#     codechecker miss (local moodle-plugin-ci 4.5.11 / moodle-cs 3.7.0 /
#     PHPCS 3.13.6, CI 4.5.12 / 3.9.2 / 4.0.4).
#  2. SAME INPUT: each plugin is staged as the CI's checkout is - the files
#     of the delivery (package.sh's exclusions) plus a git repository - at its
#     place in the Moodle tree, the test site's copy moved aside meanwhile.
#  3. SAME USER: the steps run as an unprivileged user (claude), as the CI
#     runner does; as root, permission problems stay invisible (the grunt
#     failure on read-only .git objects).
#  4. SAME STEPS AND OPTIONS, read from each plugin's moodle-plugin-ci.yml:
#     ignore paths (tests/fixtures + ignore_paths) and mustache names as the
#     CI's environment, codechecker --max-warnings, grunt unless disabled,
#     phpmd reported (the CI does not fail on it).
#
# Usage: /tmp/ci_gate_tool.sh   (tool_adeleautogroup)   exit 0 only if all steps pass.
set -u
# It moves the test site's plugins aside for a while: never during a browser run.
if pgrep -f "playwright test" >/dev/null; then
  echo "ci_gate.sh: a Playwright run is active - the gate would move its plugins away. Not now." >&2
  exit 3
fi
M=/home/claude/moodlefix
GH=/home/claude/gh
RUNAS=claude
TOOL=/tmp/mpci_gate
STAGEROOT=/tmp/ci_gate_workspace
STAGE=$STAGEROOT/plugin
ASIDE=/home/claude/ci_gate_aside
rc=0

# Preflight (28.11.2026, CI runs 124786856802/124786949585/124787005615/124819020909): what the CI
# refuses before any test - service containers, template placeholders, matrix, companion
# versions per branch, stale files, release artefact. Runs first; a red preflight fails the gate.
echo "== preflight (tools/ci_preflight.py)"
python3 -I "$GH/moodle-tool_adeleautogroup/tools/ci_preflight.py" "$GH/moodle-tool_adeleautogroup" --branch development --branch main --siblings "$GH" || rc=1

echo "== toolchain: composer create-project moodlehq/moodle-plugin-ci ^4 (as the CI)"
rm -rf "$TOOL.new" /tmp/ci_gate_home; mkdir -p /tmp/ci_gate_home; chown $RUNAS /tmp/ci_gate_home
# As the runner user: as root, composer disables its plugins, and the
# installer plugin that registers the "moodle" standard with PHPCS never runs.
# Only the network settings are passed on (proxy, CA bundle) - no tokens.
# The CA bundle lives below /root, which the runner user cannot read: a copy.
NET=()
for v in HTTPS_PROXY https_proxy HTTP_PROXY http_proxy NO_PROXY no_proxy; do
  [ -n "${!v:-}" ] && NET+=("$v=${!v}")
done
if [ -n "${SSL_CERT_FILE:-}" ]; then
  install -m 0644 "$SSL_CERT_FILE" /tmp/ci_gate_ca.crt
  NET+=("SSL_CERT_FILE=/tmp/ci_gate_ca.crt" "CURL_CA_BUNDLE=/tmp/ci_gate_ca.crt" "GIT_SSL_CAINFO=/tmp/ci_gate_ca.crt")
fi
if ! (cd /tmp && runuser -u $RUNAS -- env "${NET[@]}" HOME=/tmp/ci_gate_home composer create-project -n --no-dev --prefer-dist \
      moodlehq/moodle-plugin-ci "$TOOL.new" ^4 > /tmp/ci_gate_composer.log 2>&1); then
  echo "FAIL toolchain: composer create-project failed - no stale fallback"; tail -20 /tmp/ci_gate_composer.log; exit 2
fi
rm -rf "$TOOL"; mv "$TOOL.new" "$TOOL"
grep -q "installed_paths set to" /tmp/ci_gate_composer.log || { echo "FAIL toolchain: coding standards not registered"; exit 2; }
python3 - "$TOOL" <<'PY'
import json, sys
lock = json.load(open(sys.argv[1] + '/composer.lock'))
want = ('moodlehq/moodle-cs', 'squizlabs/php_codesniffer', 'phpcsstandards/phpcsextra', 'phpmd/phpmd', 'symfony/filesystem')
print('   ' + ', '.join(f"{p['name']} {p['version']}" for p in lock['packages'] if p['name'] in want))
PY
echo "   $(php $TOOL/bin/moodle-plugin-ci --version)"
CI="$TOOL/bin/moodle-plugin-ci"

# Root-level files Moodle's grunt writes (ignorefiles) must be writable for the runner user.
for f in .eslintignore .stylelintignore phpcs.xml; do touch "$M/$f"; chown $RUNAS "$M/$f"; done

p=tool
src=$GH/moodle-tool_adeleautogroup
dest=$M/admin/tool/adeleautogroup
# Options of .github/workflows/moodle-plugin-ci-dev.yml / -main.yml (template pipeline):
# codechecker --max-warnings 0 --exclude=PSR1.Classes.ClassDeclaration,moodle.Commenting.TodoComment,
# phpdoc --max-warnings 0, validate, savepoints; phpmd and phpcpd advisory; no grunt, no mustache.
rm -rf "$STAGEROOT"; mkdir -p "$STAGE"
rsync -a --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report --exclude coverage \
  "$src/" "$STAGE/"
git -C "$STAGE" init -q && git -C "$STAGE" add -A && git -C "$STAGE" -c user.name=gate -c user.email=gate@localhost commit -qm stage && git -C "$STAGE" gc -q
chown -R $RUNAS "$STAGEROOT"
mkdir -p "$ASIDE"; rm -rf "$ASIDE/$p"; mv "$dest" "$ASIDE/$p"
cp -a "$STAGE" "$dest"
chown $RUNAS "$M/admin/tool"
echo "== tool_adeleautogroup"
for s in phplint phpmd phpcpd codechecker phpdoc validate savepoints; do
  args=""
  case $s in
    codechecker) args="--max-warnings 0 --exclude=PSR1.Classes.ClassDeclaration,moodle.Commenting.TodoComment";;
    phpdoc) args="--max-warnings 0 --moodle=$M";;
    phpmd|validate) args="--moodle=$M";;
  esac
  out=$(cd "$M" && runuser -u $RUNAS -- env HOME=/tmp/ci_gate_home php "$CI" $s $args "$dest" 2>&1); r=$?
  echo "$out" > /tmp/ci_gate_tool_$s.log
  if [ $s = phpmd ] || [ $s = phpcpd ]; then
    echo "info tool $s (advisory in CI): exit $r, $(echo "$out" | grep -ciE 'VIOLATION|duplicat') findings"
  elif [ $r -ne 0 ]; then
    rc=1; echo "FAIL tool $s"; echo "$out" | tail -40
  else
    echo "ok   tool $s"
  fi
done
rm -rf "$dest"; mv "$ASIDE/$p" "$dest"; chown root "$M/admin/tool"
rm -rf "$STAGEROOT"
[ $rc -eq 0 ] && echo "GATE GREEN" || echo "GATE RED"
exit $rc
