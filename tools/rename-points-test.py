#!/usr/bin/env python3
"""tools/rename-points.py's file handling (core/hookpoints/test.sh): --apply keeps each JSON
file's own indent, and never renames an app's file over another one."""
import importlib.util, json, os, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('rename_points', os.path.join(HERE, 'rename-points.py'))
rp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rp)
bad = 0


def check(what, want, got):
    global bad
    print(('ok    ' if want == got else 'FAIL  ') + what + ('' if want == got else ': wanted %r, got %r' % (want, got)))
    bad += want != got


with tempfile.TemporaryDirectory() as t:
    one = os.path.join(t, 'coverage.json')
    open(one, 'w').write('{\n "a": 1\n}\n')
    rp.dump({'b': 1}, one)
    check('dump: a file with indent 1 keeps it (maps/coverage.json)', '{\n "b": 1\n}\n', open(one).read())
    new = os.path.join(t, 'new.json')
    rp.dump({'b': 1}, new)
    check('dump: a new file gets indent 2', '{\n  "b": 1\n}\n', open(new).read())
    a, b = os.path.join(t, 'old_app.json'), os.path.join(t, 'newapp.json')
    json.dump({'app': 'old'}, open(a, 'w'))
    json.dump({'app': 'other'}, open(b, 'w'))
    try:
        rp.git_mv(a, b)
        refused = False
    except SystemExit:
        refused = True
    check('git_mv: refuses to rename over another app\'s file', True, refused)
    check('... which is left as it was', {'app': 'other'}, json.load(open(b)))
    check('... and so is the one it would have moved', True, os.path.exists(a))
    os.remove(b)
    rp.git_mv(a, b)
    check('git_mv: to a free name, outside git: moved', (False, {'app': 'old'}), (os.path.exists(a), json.load(open(b))))
sys.exit(1 if bad else 0)
