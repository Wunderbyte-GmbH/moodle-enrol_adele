#!/usr/bin/env python3
"""Fixtures of a fully green set of runs for the commit SHA, with the companion record EXPECTED
(adele-shas.txt as the gate resolves it), for the local gate counter-checks.
  gate_fixture.py OUTDIR SHA EXPECTED_RECORD TOOL_TREE
"""
import json, os, sys, yaml
out, sha, expected, tooltree = sys.argv[1:5]
os.makedirs(os.path.join(out, 'artifacts'), exist_ok=True)
rec = open(expected).read()
runs = []
def run(rid, name, jobs, arts):
    runs.append({'id': rid, 'name': name, 'status': 'completed', 'conclusion': 'success',
                 'html_url': f'https://example.invalid/{rid}', 'run_started_at': '2026-12-02T00:00:00Z'})
    json.dump({'jobs': jobs}, open(os.path.join(out, f'jobs-{rid}.json'), 'w'))
    json.dump({'artifacts': [{'name': n, 'id': i} for i, n in enumerate(arts)]}, open(os.path.join(out, f'artifacts-{rid}.json'), 'w'))
def record(key, previous=None):
    d = os.path.join(out, 'artifacts', f'adele-shas-{key}-{sha}'); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, f'{key}.tsv'), 'w').write(f'tool_adeleautogroup\tcheckout\t{sha}\t2026120200\t{tooltree}\n' + rec)
    if previous:
        open(os.path.join(d, f'{key}.previous.tsv'), 'w').write(previous)
    open(os.path.join(d, f'{key}.counts'), 'w').write(counts(key))
    return f'adele-shas-{key}-{sha}'
WF = yaml.safe_load(open('.github/workflows/integration.yml'))
def named(job):
    import re
    ids = []
    for st in WF['jobs'][job]['steps']:
        run_ = str(st.get('run', ''))
        if 'tests/integration/run.sh' in run_:
            ids += re.findall(r'\b[A-Z][0-9]{2}[A-Z]?\b', run_.split('run.sh', 1)[1])
    return ids
def counts(key):
    # what ci-record.sh writes for a green job of that kind
    if key.startswith('ci-'):
        return 'phpunit\tphpunit\t94\tok\nbehat\tscenarios\t4\tok\n'
    if key == 'coverage':
        return 'phpunit\tphpunit\t94\tok\n'
    if key.startswith('scenarios-'):
        return ''.join(f'scenario\t{i}\t5\tok\n' for i in named('scenarios'))
    if key.startswith('upgrade-'):
        return ''.join(f'scenario\t{i}\t3\tok\n' for i in named('upgrade'))
    if key.startswith('t20-'):
        return ''.join(f'phpunit\tt20-{s}_testsuite\t70\tok\n' for s in ('local_adele', 'mod_adele', 'enrol_adele')) + 'phpunit\tt18-phpunit\t1\tok\n'
    return ''
steps = [{'name': n, 'conclusion': 'success'} for n in ['PHPUnit tests', 'Behat features',
         'Story coverage T01-T25 (every story has evidence, every reference exists)']]
ci = [{'name': f'CI / MOODLE_405_STABLE / PHP {p} / {db}', 'conclusion': 'success', 'steps': steps}
      for p in ('8.2', '8.3') for db in ('pgsql', 'mariadb')]
ci += [{'name': n, 'conclusion': 'success', 'steps': []} for n in ['ADELE dependency versions', 'Release artefact contents',
       'Coverage', 'Release gate', 'Stale files', 'CI complete']]
run(101, 'Moodle Plugin CI Main', ci, [record(f'ci-{p}-{db}') for p in ('8.2', '8.3') for db in ('pgsql', 'mariadb')] + [record('coverage')])
arts = []
for db in ('pgsql', 'mariadb'):
    arts.append(record(f'browser-{db}'))
    name = f'playwright-report-tool_adeleautogroup-{db}-102-1'
    d = os.path.join(out, 'artifacts', name); os.makedirs(d, exist_ok=True)
    json.dump({'stats': {'expected': 19, 'unexpected': 0, 'skipped': 0, 'flaky': 0}}, open(os.path.join(d, 'results.json'), 'w'))
    arts.append(name)
run(102, 'Playwright (ADELE AutoGroup)', [{'name': f'Browser / {db}', 'conclusion': 'success', 'steps': []} for db in ('pgsql', 'mariadb')], arts)
wf = yaml.safe_load(open('.github/workflows/integration.yml'))
inc = {str(i['from']): i for i in wf['jobs']['upgrade']['strategy']['matrix']['include']}
jobs, arts = [], []
for db in ('pgsql', 'mariadb'):
    jobs.append({'name': f'Scenarios / {db}', 'conclusion': 'success', 'steps': []}); arts.append(record(f'scenarios-{db}'))
    jobs.append({'name': f'T20, T18 full / {db}', 'conclusion': 'success', 'steps': []}); arts.append(record(f't20-{db}'))
    for f, i in inc.items():
        prev = ''.join(f'{c}_adele\tralferlebach@pinned\t{i[c]}\t{f}\tx\n' for c in ('local', 'mod', 'enrol'))
        jobs.append({'name': f'Upgrade from {f} / {db}', 'conclusion': 'success', 'steps': []})
        arts.append(record(f'upgrade-{f}-{db}', prev))
run(103, 'Integration (ADELE AutoGroup)', jobs, arts)
json.dump({'workflow_runs': runs}, open(os.path.join(out, 'runs.json'), 'w'))
print('fixtures for', sha)
