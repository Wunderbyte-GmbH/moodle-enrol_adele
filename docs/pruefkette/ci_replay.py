#!/usr/bin/env python3
"""Replay one job of a GitHub workflow of tool_adeleautogroup locally, step by step, as the runner
would - before anything is delivered (01.12.2026: CI steps that never ran locally broke the runs).

  ci_replay.py WORKFLOW JOB KEY=VALUE... --src DIR --work DIR [--base REPO] [--needs success|failure]

- The commit under test is DIR (the overlay as delivered) committed on top of a clone of BASE (the
  repository with its history, e.g. for PREVIOUS_TOOL_SHA); checkout steps get exactly that tree.
- Job services are the separate instances of ci_services.sh: ports 5432/3306 in run blocks and in
  the checked-out tests/integration/ci/site.sh are mapped to 55432/33306 (PGPORT set as well);
  nothing else is changed. HOME is a directory of the replay (site.sh writes ~/.pgpass).
- uses: actions/checkout -> the prepared tree; setup-php -> the local PHP; upload-artifact -> copy.
  Any other "uses" is reported as NOT REPLAYED and fails the replay.
- GITHUB_ENV, GITHUB_PATH, GITHUB_STEP_SUMMARY, RUNNER_TEMP behave as on the runner. A step fails
  the job unless continue-on-error; the steps' if: is evaluated like the runner does (status
  functions, steps.<id>.outcome).
"""
import os, re, shutil, subprocess, sys, yaml, json, time

args = sys.argv[1:]
wf, job = args[0], args[1]
opts = {}
matrix = {}
i = 2
while i < len(args):
    if args[i].startswith('--'):
        opts[args[i][2:]] = args[i + 1]; i += 2
    else:
        k, v = args[i].split('=', 1); matrix[k] = v; i += 1
src, work = opts['src'], opts['work']
base = opts.get('base')
doc = yaml.safe_load(open(os.path.join(src, '.github/workflows', wf)))
j = doc['jobs'][job]
if os.path.exists(work):
    shutil.rmtree(work)
os.makedirs(work)
temp = os.path.join(work, '_temp'); os.makedirs(temp)
home = os.path.join(work, '_home'); os.makedirs(home)
logs = os.path.join(work, '_logs'); os.makedirs(logs)
arts = os.path.join(work, '_artifacts'); os.makedirs(arts)
genv = os.path.join(temp, 'github_env'); open(genv, 'w').close()
gpath = os.path.join(temp, 'github_path'); open(gpath, 'w').close()
gsum = os.path.join(work, 'step_summary.md'); open(gsum, 'w').close()

def sh(cmd, cwd=None, env=None):
    return subprocess.run(cmd, shell=True, cwd=cwd, env=env, text=True, capture_output=True)

# The commit under test.
tree = os.path.join(work, '_tree')
if base:
    r = sh(f'git clone -q "{base}" "{tree}" && git -C "{tree}" checkout -q -B replay origin/main')
    assert r.returncode == 0, r.stderr
else:
    os.makedirs(tree); sh(f'git -C "{tree}" init -q')
r = sh(f'rsync -a --delete --exclude .git --exclude node_modules --exclude test-results --exclude playwright-report '
       f'--exclude results.json "{src}/" "{tree}/" && git -C "{tree}" -c core.fileMode=false add -A && '
       f'git -C "{tree}" -c user.name=replay -c user.email=replay@example.invalid commit -q --allow-empty -m replay '
       f'&& git -C "{tree}" rev-parse HEAD')
assert r.returncode == 0, r.stderr
sha = r.stdout.strip().splitlines()[-1]
untracked = sh(f'git -C "{tree}" status --porcelain --ignored').stdout.strip()

env = dict(os.environ)
env.update({'RUNNER_TEMP': temp, 'GITHUB_ENV': genv, 'GITHUB_PATH': gpath, 'GITHUB_STEP_SUMMARY': gsum,
            'GITHUB_WORKSPACE': work, 'HOME': home, 'PGPORT': '55432', 'CI': 'true', 'GITHUB_ACTIONS': 'true',
            'GITHUB_SHA': sha, 'GITHUB_REPOSITORY': 'ralferlebach/moodle-tool_adeleautogroup',
            'GITHUB_REPOSITORY_OWNER': 'ralferlebach', 'GITHUB_REF_NAME': 'main', 'GITHUB_REF_TYPE': 'branch'})
# matrix.include: the entries whose keys agree with the given matrix values add their other keys.
for inc in ((j.get('strategy') or {}).get('matrix') or {}).get('include', []) or []:
    if all(str(matrix.get(k, v)) == str(v) for k, v in inc.items() if k in matrix):
        for k, v in inc.items():
            matrix.setdefault(k, str(v))
for k, v in (doc.get('env') or {}).items():
    env[k] = str(v)

def expr(text, stepenv):
    def rep(m):
        # a || b: the first non-empty operand (a push has no github.event.pull_request: empty).
        for e in [x.strip() for x in m.group(1).split('||')]:
            v = one(e)
            if v:
                return v
        return ''
    def one(e):
        if e.startswith('github.event.') or e == 'github.head_ref':
            return ''
        if e.startswith('needs.') and e.endswith('.result'):
            # The results of the jobs this one needs: given with --needs (the replay runs one job).
            if 'needs' not in opts:
                raise SystemExit(f'{e}: give the results of the needed jobs with --needs success|failure')
            return opts['needs']
        if e.startswith('matrix.'):
            return matrix[e[7:]]
        if e.startswith('env.'):
            return stepenv.get(e[4:], '')
        table = {'github.repository_owner': 'ralferlebach', 'github.ref_name': 'main', 'github.sha': sha,
                 'runner.temp': temp, 'github.run_id': 'replay', 'github.run_attempt': '1',
                 'github.repository': 'ralferlebach/moodle-tool_adeleautogroup', 'github.token': ''}
        if e in table:
            return table[e]
        raise SystemExit(f'unknown expression {e}')
    return re.sub(r'\$\{\{\s*([^}]+?)\s*\}\}', rep, text)

def ports(text):
    return re.sub(r'(?<![0-9])5432(?![0-9])', '55432', re.sub(r'(?<![0-9])3306(?![0-9])', '33306', text))

for k, v in (j.get('env') or {}).items():
    env[k] = expr(str(v), env)
name = expr(j.get('name', job), env)
# moodle-plugin-ci install sets up Node with nvm (a downloaded binary) - not run here (rules of this
# environment); such a job is reported as not replayed, never as green.
if any('moodle-plugin-ci install' in str(st.get('run', '')) for st in j['steps']):
    print(f'== replay {wf} / {name}: NOT REPLAYED - "moodle-plugin-ci install" downloads Node (nvm)')
    sys.exit(3)
print(f'== replay {wf} / {name} at {sha[:10]}')
failed = False
results = []
outcomes = {}


def should_run(cond, failed, outcomes):
    """A step's if: as the runner evaluates it - status functions, steps.<id>.outcome/conclusion,
    &&, ||, !, ==, !=; without a status function GitHub adds success()."""
    c = cond.strip()
    if c.startswith('${{') and c.endswith('}}'):
        c = c[3:-2].strip()
    if not c:
        return not failed
    if not re.search(r'\b(always|failure|success|cancelled)\(\)', c):
        c = f'success() && ({c})'
    c = re.sub(r"steps\.([\w-]+)\.(outcome|conclusion)", lambda m: repr(outcomes.get(m.group(1), '')), c)
    c = c.replace('always()', 'True').replace('cancelled()', 'False')
    c = c.replace('failure()', repr(failed)).replace('success()', repr(not failed))
    c = c.replace('!=', ' __NE__ ').replace('&&', ' and ').replace('||', ' or ')
    c = re.sub(r'!(?!=)', ' not ', c).replace(' __NE__ ', ' != ')
    return bool(eval(c, {'__builtins__': {}}, {}))


for n, step in enumerate(j['steps']):
    label = step.get('name') or step.get('uses') or step.get('run', '').split('\n')[0]
    if not should_run(str(step.get('if', '')), failed, outcomes):
        results.append((label, 'skipped')); print(f'  skipped         {label}')
        if step.get('id'):
            outcomes[step['id']] = 'skipped'
        continue
    stepenv = dict(env)
    # GITHUB_ENV and GITHUB_PATH of earlier steps.
    for line in open(genv):
        if '=' in line:
            k, v = line.rstrip('\n').split('=', 1); stepenv[k] = v
    extra = [l.strip() for l in open(gpath) if l.strip()]
    if extra:
        stepenv['PATH'] = ':'.join(extra) + ':' + stepenv['PATH']
    for k, v in (step.get('env') or {}).items():
        stepenv[k] = expr(str(v), stepenv)
    log = os.path.join(logs, f'{n:02d}.log')
    t0 = time.time()
    if 'uses' in step:
        u = step['uses']
        w = step.get('with') or {}
        if u.startswith('actions/checkout'):
            dest = os.path.normpath(os.path.join(work, expr(w.get('path', '.'), stepenv)))
            if dest == os.path.normpath(work):
                # Checked out into the workspace itself (no path): clone beside it, move it in.
                r = sh(f'git clone -q "{tree}" "{temp}/_co" && git -C "{temp}/_co" checkout -q {sha} '
                       f'&& (cd "{temp}/_co" && tar -cf - .) | (cd "{dest}" && tar -xf -) && rm -rf "{temp}/_co"')
            else:
                r = sh(f'git clone -q "{tree}" "{dest}" && git -C "{dest}" checkout -q {sha}')
            site = os.path.join(dest, 'tests/integration/ci/site.sh')
            if os.path.exists(site):
                text = open(site).read()
                open(site, 'w').write(ports(text))
            ok = r.returncode == 0
            open(log, 'w').write(r.stdout + r.stderr)
        elif u.startswith('shivammathur/setup-php'):
            ok = True; open(log, 'w').write('local PHP ' + sh('php -r "echo PHP_VERSION;"').stdout)
        elif u.startswith('actions/upload-artifact'):
            for p in str(expr(str(w.get('path', '')), stepenv)).split('\n'):
                p = p.strip()
                if p and os.path.exists(os.path.join(work, p)):
                    sh(f'cp -a "{os.path.join(work, p)}" "{arts}/"')
            ok = True; open(log, 'w').write('artefact copied')
        else:
            ok = False; open(log, 'w').write(f'NOT REPLAYED: {u}')
    else:
        script = ports(expr(step['run'], stepenv))
        sf = os.path.join(temp, f'step{n:02d}.sh'); open(sf, 'w').write(script)
        r = subprocess.run(['bash', '-e', sf], cwd=os.path.join(work, step.get('working-directory', '.')),
                           env=stepenv, text=True, stdout=open(log, 'w'), stderr=subprocess.STDOUT)
        ok = r.returncode == 0
    dt = time.time() - t0
    status = 'ok' if ok else ('failed (continue-on-error)' if step.get('continue-on-error') else 'FAILED')
    if step.get('id'):
        outcomes[step['id']] = 'success' if ok else 'failure'
    if not ok and not step.get('continue-on-error'):
        failed = True
    results.append((label, f'{status} {dt:.0f}s'))
    print(f'  {status:8s} {dt:5.0f}s  {label}')
    if not ok:
        print(''.join(open(log).readlines()[-25:]))
json.dump({'workflow': wf, 'job': name, 'sha': sha, 'results': results, 'failed': failed,
           'untracked': untracked}, open(os.path.join(work, 'replay.json'), 'w'), indent=1)
print('REPLAY ' + ('FAILED' if failed else 'GREEN'))
sys.exit(1 if failed else 0)
