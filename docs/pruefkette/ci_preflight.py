#!/usr/bin/env python3
"""CI preflight for the ADELE plugins: what the CI would refuse before a single test runs.

    ci_preflight.py <plugin-dir> [--branch NAME ...] [--siblings DIR | --skip-companions]

Checks, from the files of the delivery (the working tree), without running the CI:

  P1  every workflow is valid YAML and has jobs
  P2  no unfilled template placeholder ({{NAME}}) in a workflow or a shipped file
      (CI run 124819020909: the uninitialised template's "add-plugin {{GITHUBUSER}}/...")
  P3  service containers start: a mysql image must not get MYSQL_USER=root and needs one of
      MYSQL_ROOT_PASSWORD / MYSQL_ALLOW_EMPTY_PASSWORD / MYSQL_RANDOM_ROOT_PASSWORD (CI runs
      124786856802, 124786949585, 124787005615: the MySQL 8.4 entrypoint refused, every job failed)
  P4  matrix and setup-php: Moodle 4.5 only, no PHP 8.1 (local_adele #11, D08)
  P5  companion versions: for every branch given, the ADELE companions the workflows would take
      reach the versions version.php requires (reads the sibling clones' remote branches, git only)
  P6  stale files: nothing listed in db/removed_files.txt is present
  P7  release artefact (if the workflow builds one with git archive): forbidden paths do not ship,
      version.php, lang and db do
  P8  seed variables reach the job: every variable a seed script prints matches the pattern the
      workflow uses to move "export KEY='value'" lines into $GITHUB_ENV (CI run 124859891677: the
      pattern [A-Z_] dropped ADELEAUTOGROUP_G1_ID silently)
  P9  a red browser run delivers evidence: failures are not collected only by error-context.md,
      which Playwright 1.49 does not write (same run: the bundle held only a server log)

Exit 0 when everything passes; every finding is printed with its rule.
"""
import argparse
import glob
import os
import re
import subprocess
import sys
import tempfile

import yaml

PLACEHOLDER = re.compile(r'\{\{[A-Z_]+\}\}')
findings = []


def fail(rule, msg):
    findings.append(f'{rule} {msg}')


def workflows(root):
    return sorted(glob.glob(os.path.join(root, '.github', 'workflows', '*.yml')))


def p1_p2_p3_p4(root):
    for path in workflows(root):
        name = os.path.relpath(path, root)
        text = open(path, encoding='utf-8').read()
        try:
            data = yaml.safe_load(text)
        except yaml.YAMLError as e:
            fail('P1', f'{name}: invalid YAML: {e}')
            continue
        if not isinstance(data, dict) or not data.get('jobs'):
            fail('P1', f'{name}: no jobs')
            continue
        for m in PLACEHOLDER.finditer(text):
            line = text.count('\n', 0, m.start()) + 1
            fail('P2', f'{name}:{line}: template placeholder {m.group(0)}')
        for jobname, job in data['jobs'].items():
            for sname, svc in ((job or {}).get('services') or {}).items():
                image = str(svc.get('image', ''))
                env = {k: str(v) for k, v in (svc.get('env') or {}).items()}
                if image.startswith('mysql:'):
                    if env.get('MYSQL_USER', '').lower() == 'root':
                        fail('P3', f'{name}: job {jobname}, service {sname} ({image}): MYSQL_USER=root - '
                                   'the MySQL entrypoint refuses it, the container never becomes healthy')
                    if not any(k in env for k in ('MYSQL_ROOT_PASSWORD', 'MYSQL_ALLOW_EMPTY_PASSWORD',
                                                  'MYSQL_RANDOM_ROOT_PASSWORD')):
                        fail('P3', f'{name}: job {jobname}, service {sname} ({image}): no root password option')
            matrix = ((job or {}).get('strategy') or {}).get('matrix') or {}
            cells = list(matrix.get('include') or [])
            for key in ('moodle-branch', 'moodle', 'moodle_branch'):
                for value in matrix.get(key) or []:
                    cells.append({'moodle': value})
            for value in matrix.get('php') or []:
                cells.append({'php': value})
            for cell in cells:
                moodle = str(cell.get('moodle') or cell.get('moodle-branch') or '')
                if moodle and moodle != 'MOODLE_405_STABLE':
                    fail('P4', f'{name}: job {jobname}: matrix has {moodle} (Moodle 4.5 only, D08)')
                if str(cell.get('php', '')) in ('8.0', '8.1', '7.4'):
                    fail('P4', f'{name}: job {jobname}: matrix has PHP {cell["php"]} (not tested, local_adele #11)')
        # Comment lines explain history ("the 5.x job was removed") and are not configuration.
        for number, line in enumerate(text.splitlines(), 1):
            if line.lstrip().startswith('#'):
                continue
            for m in re.finditer(r"php-version:\s*'?(8\.[01]|7\.\d)'?", line):
                fail('P4', f'{name}:{number}: setup-php {m.group(1)}')
            for m in re.finditer(r'MOODLE_(\d{3})_STABLE', line):
                if m.group(1) != '405':
                    fail('P4', f'{name}:{number}: MOODLE_{m.group(1)}_STABLE')
            m = re.search(r"min_php:\s*'?(\d+\.\d+)'?", line)
            if m and tuple(map(int, m.group(1).split('.'))) < (8, 2):
                fail('P4', f'{name}:{number}: catalyst min_php {m.group(1)}')


def shipped_placeholders(root):
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in ('.git', 'node_modules', 'docs', 'test-results',
                                                        'playwright-report', 'vendor')]
        for f in filenames:
            path = os.path.join(dirpath, f)
            rel = os.path.relpath(path, root)
            if rel == 'db/removed_files.txt' or not f.endswith(('.php', '.xml', '.js', '.json', '.yml', '.sh',
                                                                     '.feature', '.mustache')):
                continue
            if PLACEHOLDER.search(f):
                fail('P2', f'{rel}: file name is a template placeholder')
                continue
            text = open(path, encoding='utf-8', errors='replace').read()
            m = PLACEHOLDER.search(text)
            if m:
                fail('P2', f'{rel}:{text.count(chr(10), 0, m.start()) + 1}: template placeholder {m.group(0)}')


def version_of(text):
    m = re.search(r'\$plugin->version\s*=\s*(\d+)', text)
    return int(m.group(1)) if m else None


def remote_version(gitdir, branch):
    """version.php of origin/<branch> in a sibling clone, after fetching it; None if no such branch."""
    if subprocess.run(['git', '-C', gitdir, 'fetch', '-q', 'origin', branch], capture_output=True).returncode:
        return None
    out = subprocess.run(['git', '-C', gitdir, 'show', f'origin/{branch}:version.php'], capture_output=True, text=True)
    return version_of(out.stdout) if out.returncode == 0 else None


def p5(root, branches, siblings):
    text = open(os.path.join(root, 'version.php'), encoding='utf-8').read()
    deps = {k: int(v) for k, v in re.findall(r"'((?:local|mod|enrol)_adele)'\s*=>\s*(\d+)", text)}
    if not deps:
        return
    uses_script = any('adele-companions.sh' in open(w).read() for w in workflows(root))
    for branch in branches:
        for comp, need in sorted(deps.items()):
            gitdir = os.path.join(siblings, f'moodle-{comp}')
            if not os.path.isdir(os.path.join(gitdir, '.git')):
                fail('P5', f'{comp}: no clone in {siblings} to check against')
                continue
            # The tool takes the first of branch, development, main that reaches the requirement;
            # the ADELE plugins take the same-named branch, otherwise main.
            candidates = [branch, 'development', 'main'] if uses_script else [branch, 'main']
            chosen = None
            seen = []
            for cand in dict.fromkeys(candidates):
                have = remote_version(gitdir, cand)
                if have is None:
                    continue
                seen.append(f'{cand}={have}')
                if not uses_script:
                    chosen = (cand, have)
                    break
                if have >= need:
                    chosen = (cand, have)
                    break
            if not chosen or chosen[1] < need:
                fail('P5', f'branch {branch}: {comp} would be {chosen[0] + "@" + str(chosen[1]) if chosen else "none"}'
                           f' ({", ".join(seen)}), required {need} - Moodle refuses to install')


def p6(root):
    listed = os.path.join(root, 'db', 'removed_files.txt')
    if not os.path.exists(listed):
        return
    for line in open(listed, encoding='utf-8'):
        path = line.strip()
        if path and not path.startswith('#') and os.path.exists(os.path.join(root, path)):
            fail('P6', f'{path}: listed as removed but present (job "Stale files")')


def p7(root):
    texts = '\n'.join(open(w).read() for w in workflows(root))
    m = re.search(r'git archive --format=tar --prefix=([\w]+)/ HEAD', texts)
    if not m:
        return
    prefix = m.group(1)
    block = re.search(r"done <<'PATTERNS'\n(.*?)\n\s*PATTERNS", texts, re.S)
    forbidden = [p.strip() for p in block.group(1).splitlines() if p.strip()] if block else []
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(['rsync', '-a', '--exclude', '.git', '--exclude', 'node_modules', '--exclude', 'test-results',
                        '--exclude', 'playwright-report', root + '/', tmp + '/'], check=True)
        git = ['git', '-C', tmp, '-c', 'user.name=preflight', '-c', 'user.email=preflight@localhost']
        subprocess.run(git + ['init', '-q'], check=True)
        subprocess.run(git + ['add', '-A'], check=True)
        subprocess.run(git + ['commit', '-qm', 'preflight'], check=True)
        listing = subprocess.run(['bash', '-c', f'git -C {tmp} archive --format=tar --prefix={prefix}/ HEAD | tar -tf -'],
                                 capture_output=True, text=True, check=True).stdout.splitlines()
    for pattern in forbidden:
        if any(re.match(f'^{prefix}/{pattern}', entry) for entry in listing):
            fail('P7', f'release artefact contains {pattern}')
    for required in ('version.php', 'lang', 'db'):
        if not any(entry.startswith(f'{prefix}/{required}') for entry in listing):
            fail('P7', f'release artefact lacks {required}')


def bre_class_to_regex(sed_expr):
    """The key pattern of a sed BRE such as ^export \\([A-Z_][A-Z0-9_]*\\)= as a Python regex."""
    m = re.search(r'\^export \\\((.*?)\\\)', sed_expr)
    return re.compile('^' + m.group(1) + '$') if m else None


def p8_p9(root):
    seeds = glob.glob(os.path.join(root, 'tests', '**', 'seed*.php'), recursive=True)
    keys = set()
    for seed in seeds:
        text = open(seed, encoding='utf-8').read()
        keys.update(re.findall(r"'([A-Z][A-Z0-9_]+)'\s*=>", text))
        keys.update(re.findall(r'export ([A-Z][A-Z0-9_]+)=', text))
    for path in workflows(root):
        name = os.path.relpath(path, root)
        text = open(path, encoding='utf-8').read()
        for line in text.splitlines():
            if 'sed -n' not in line or '^export' not in line or "='" not in line:
                continue
            pattern = bre_class_to_regex(line)
            if not pattern:
                continue
            for key in sorted(keys):
                if not pattern.match(key):
                    fail('P8', f'{name}: {key} does not match the transfer pattern {pattern.pattern} - '
                               'dropped silently on the way to $GITHUB_ENV')
        if 'error-context.md' in text and 'playwright-run.log' not in text and 'keep-failed-videos' not in text:
            fail('P9', f'{name}: failures are collected by error-context.md only (Playwright 1.49 writes none)')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('root')
    ap.add_argument('--branch', action='append', default=[])
    ap.add_argument('--skip-companions', action='store_true', help='no sibling clones at hand: skip P5')
    ap.add_argument('--siblings', default=os.path.dirname(os.path.abspath(sys.argv[1])) if len(sys.argv) > 1 else '.')
    args = ap.parse_args()
    root = os.path.abspath(args.root)
    p1_p2_p3_p4(root)
    shipped_placeholders(root)
    if not args.skip_companions:
        p5(root, args.branch or ['development'], args.siblings)
    p6(root)
    p7(root)
    p8_p9(root)
    name = os.path.basename(root)
    if findings:
        print(f'PREFLIGHT RED {name}')
        for f in findings:
            print('  ' + f)
        return 1
    print(f'PREFLIGHT GREEN {name} (P1-P9; branches: {", ".join(args.branch or ["development"])})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
