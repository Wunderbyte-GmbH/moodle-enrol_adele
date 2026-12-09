#!/usr/bin/env python3
"""Stand-in for `gh` in the local gate counter-checks: answers `gh api` and `gh run download` from
the fixture directory $GHSTUB (runs.json, jobs-<id>.json, artifacts-<id>.json, artifacts/<name>/)."""
import json, os, re, shutil, subprocess, sys
d = os.environ['GHSTUB']
a = sys.argv[1:]
if a[0] == 'api':
    url = next(x for x in a[1:] if not x.startswith('-') and a[a.index(x) - 1] != '--jq')
    jq = a[a.index('--jq') + 1] if '--jq' in a else '.'
    if '/jobs' in url:
        f = 'jobs-' + re.search(r'runs/(\d+)/jobs', url).group(1) + '.json'
    elif '/artifacts' in url:
        f = 'artifacts-' + re.search(r'runs/(\d+)/artifacts', url).group(1) + '.json'
    elif 'actions/runs?' in url:
        f = 'runs.json'
    else:
        sys.exit(f'gh stub: unknown api {url}')
    r = subprocess.run(['jq', '-r', jq, os.path.join(d, f)], capture_output=True, text=True)
    sys.stdout.write(r.stdout); sys.exit(r.returncode)
if a[0] == 'run' and a[1] == 'download':
    name = a[a.index('-n') + 1]; dest = a[a.index('-D') + 1]
    src = os.path.join(d, 'artifacts', name)
    if not os.path.isdir(src):
        sys.exit(f'no artifact {name}')
    shutil.copytree(src, dest, dirs_exist_ok=True); sys.exit(0)
sys.exit('gh stub: unsupported ' + ' '.join(a))
