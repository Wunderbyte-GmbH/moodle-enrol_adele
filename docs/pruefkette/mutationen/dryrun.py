"""Dry run: every mutation of mutate.py applies to the working copies (no file is written)."""
import sys
src = open(sys.argv[1]).read()
start = src.index("root = "); end = src.index("if sys.argv[1] == '--list':")
ns = {}
exec(src[start:end], ns)
bad = 0
for name, (edits, _) in ns['M'].items():
    files = {}
    for f, old, new in edits:
        p = ('/home/claude/gh/moodle-local_adele/' + f[6:]) if f.startswith('LOCAL:') else '/home/claude/gh/moodle-tool_adeleautogroup/' + f
        s = files.get(p) or open(p).read()
        if old not in s:
            print('MISSING', name, f, repr(old[:70])); bad = 1; break
        files[p] = s.replace(old, new, 1)
    else:
        print('ok', name)
sys.exit(bad)
