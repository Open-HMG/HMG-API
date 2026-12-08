#!/usr/bin/env python3
"""maps/cars.json: per mapped build, its car folders and the catalogue apps each one leaves out.

One system build serves many cars: /system/onebin/<car>/ holds each one's switches, and its
pkg.cfg removes the apps that car doesn't install ("-/system/app/X.apk"; "#-" keeps it). A
hook point on such an app never runs on that car, so a build count alone overstates where a
point runs. tools/mkhookdoc.py reads this file to say "on N of M car folders".

A car folder is a folder in the build, not proof a car runs that build (docs/car-trees.md):
the counts are folders, said as such.

usage: carcounts.py [--check]
  writes maps/cars.json from the stock trees on this machine ($HMGAPI_CARS, docs/car-trees.md),
  keeping the builds it has no tree for. --check: exit 1 if a build with a tree here differs.
Only folder names and catalogue app ids go in the file, no stock file contents.
"""
import glob, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
OUT = os.path.join(REPO, 'maps', 'cars.json')
sys.path.insert(0, HERE)
import cartrees  # noqa: E402


def app_files():
    """apk name ("HKMC_Climate") -> catalogue app id, from each catalogue's "files" (the framework never goes)"""
    out = {}
    for f in sorted(glob.glob(os.path.join(REPO, 'core', 'hookpoints', '*.json'))):
        cat = json.load(open(f))
        if cat.get('package') is None:
            continue
        for p in cat.get('files') or []:
            if p.startswith(('/system/app/', '/system/priv-app/')):
                out[os.path.basename(p).rsplit('.', 1)[0]] = cat['app']
    return out


def removed(pkg_cfg, apks):
    """the catalogue apps a car's pkg.cfg removes"""
    out = set()
    if not os.path.isfile(pkg_cfg):
        return out
    for line in open(pkg_cfg, errors='replace'):
        line = line.strip()
        if line.startswith('-/system/') and line.endswith('.apk'):
            name = os.path.basename(line)[:-len('.apk')]
            if name in apks:
                out.add(apks[name])
    return out


def build(tree, apks):
    """{car folder: [removed catalogue apps]} for one stock tree, or None without onebin folders"""
    ob = os.path.join(tree, 'onebin')
    if not os.path.isdir(ob):
        return None
    cars = {}
    for d in sorted(os.listdir(ob)):
        if os.path.isdir(os.path.join(ob, d)):
            cars[d] = sorted(removed(os.path.join(ob, d, 'pkg.cfg'), apks))
    return cars or None


def main():
    apks = app_files()
    have = json.load(open(OUT)) if os.path.isfile(OUT) else {}
    now = dict(have)
    for t in cartrees.pick(None):
        if t.map is None:
            continue
        b = build(t.path, apks)
        if b is not None:
            now[t.id] = b
    now = dict(sorted(now.items()))
    if '--check' in sys.argv[1:]:
        bad = [k for k in now if have.get(k) != now[k]]
        if bad:
            print('FAIL  maps/cars.json differs from the stock trees for %s: run tools/carcounts.py' % ', '.join(bad))
            sys.exit(1)
        print('ok    maps/cars.json matches the stock trees (%d builds, %d car folders)' % (len(now), sum(len(v) for v in now.values())))
        return
    with open(OUT, 'w') as f:
        json.dump(now, f, indent=1, sort_keys=True)
        f.write('\n')
    print('wrote maps/cars.json: %d builds, %d car folders' % (len(now), sum(len(v) for v in now.values())))


if __name__ == '__main__':
    main()
