#!/usr/bin/env python3
"""The hook point reference: every point with what it is, where it exists, and what blocks it.

usage: mkhookref.py [--matrix DIR] [--mods MOD_DIR...] [--out DIR]
  --matrix DIR   map-car.py --matrix output per stock tree (<tree>.txt) and trees.txt ("<tree> <image dir>"):
                 which builds have each point, and why the others don't
                 (each tree's onebin/<car>/pkg.cfg gives the per-car counts)
  --mods DIR...  mods whose native recipes (hooks.native, hooks.native_sites) to check against every
                 version of their libraries in the trees (native.md; sitefind.py fits)
  --out DIR      default out/hookref: hookref.json (the database), index.md + <app>.md, index.html (search)

Made from the catalogue (core/hookpoints/*.json) and HMG-API's protection rules
(core/runtime/java/hmgapi/engine/Protected.java); --matrix adds availability. The output carries
counts and reasons only: no stock file, path or name from a tree.
"""
import argparse, collections, glob, html, json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from mkhookdoc import shape, jtype  # noqa: E402

ALLOW = {'observe': 'observe only', 'change': 'observe or change (not replace)'}


def catalogue():
    apps = []
    for f in sorted(glob.glob(os.path.join(REPO, 'core', 'hookpoints', '*.json')),
                    key=lambda f: (os.path.basename(f) != 'framework.json', f)):
        apps.append(json.load(open(f)))
    return apps


def protection():
    """Protected.java's three tables: {table: [(key, why)]}"""
    src = open(os.path.join(REPO, 'core', 'runtime', 'java', 'hmgapi', 'engine', 'Protected.java')).read()
    out = {}
    for table, var in (('PROCESSES', 'p'), ('CLASSES', 'c'), ('POINTS', 'p')):
        m = re.search(r'public static final Map<String, String> %s;\s*static \{(.*?)\n    \}' % table, src, re.S)
        out[table] = re.findall(r'\b%s\.put\("([^"]+)",\s*"([^"]+)"\)' % var, m.group(1)) if m else []
    return out


def blockers(p, cat, owner_class, prot):
    """reasons a mod can't (fully) use this point, from the rules alone"""
    why = []
    for k, w in prot['POINTS']:
        if p['id'] == k or p['id'].startswith(k + '.') or p['id'].startswith(k + '_'):
            why.append('protected point: ' + w)
    for cls in filter(None, [owner_class]):
        for k, w in prot['CLASSES']:
            if (cls.startswith(k) if k.endswith('.') else cls == k or cls.startswith(k + '$')):
                why.append('protected class: ' + w)
    pkg = cat.get('package')
    for k, w in prot['PROCESSES']:
        if pkg and (pkg == k or pkg.split(':')[0] == k):
            why.append('protected process: ' + w)
    if p.get('allow'):
        why.append('mods may hook it: ' + ALLOW[p['allow']])
    return why


def availability(matrix_dir):
    """{point: {'found': set(images), 'missing': Counter(why)}}, {image: [car folders]}, {image: {car: removed apks}}"""
    if not matrix_dir:
        return None, None, None
    tree_img = {}
    for l in open(os.path.join(matrix_dir, 'trees.txt')):
        t, img = l.split()
        tree_img[t.replace('/', '_')] = img
    pts = collections.defaultdict(lambda: {'found': set(), 'missing': collections.Counter(), 'images': set()})
    for f in glob.glob(os.path.join(matrix_dir, '*.txt')):
        t = os.path.basename(f)[:-4]
        if t not in tree_img:
            continue
        img = tree_img[t]
        partial = len(glob.glob(os.path.join(img, 'app', '*.odex'))) < 30   # a tree with only the apps we mapped then
        for l in open(f):
            m = re.match(r'(found|missing)\s+(\S+)\s*(.*)', l)
            if not m:
                continue
            e = pts[m.group(2)]
            if img in e['images']:
                continue
            e['images'].add(img)
            if m.group(1) == 'found':
                e['found'].add(img)
            else:
                why = m.group(3).strip('() ')
                if why.startswith('no stock '):
                    why = 'no stock file for the app here (partial tree; units map it themselves)' if partial else 'the app is not in this build'
                else:
                    why = re.sub(r'/system/\S+', 'a stock file', why)
                e['missing'][why] += 1
    removed = {}
    for img in set(tree_img.values()):
        base = img
        removed[img] = {}
        if not os.path.isdir(os.path.join(base, 'onebin')):
            continue
        for d in glob.glob(os.path.join(base, 'onebin', '*', '')):
            rm = set()
            p = os.path.join(d, 'pkg.cfg')
            if os.path.exists(p):
                for l in open(p, errors='replace'):
                    l = l.strip()
                    if l.startswith('-/system/'):
                        rm.add(os.path.basename(l)[:-4])
            removed[img][os.path.basename(d.rstrip('/'))] = rm
    return pts, tree_img, removed


def native_inventory(matrix_dir, mod_dirs, removed):
    """{lib: {md5: {builds, car_folders, mods: {mod: how}}}} for every library a mod's native recipes name.
    how: 'has it' (the recipe's own `native <md5>` line), 'fits' / 'applied' (sitefind.py fits), or absent.
    Library md5s and recipe ids only: no library bytes."""
    if not matrix_dir or not mod_dirs:
        return None
    import hashlib, subprocess
    trees = sorted({l.split()[1] for l in open(os.path.join(matrix_dir, 'trees.txt'))})
    recipes = collections.defaultdict(list)   # lib -> [(mod id, recipe path)]
    for d in mod_dirs:
        mj = json.load(open(os.path.join(d, 'mod.json')))
        h = mj.get('hooks') or {}
        for key in ('native', 'native_sites'):
            for lib, files in (h.get(key) or {}).items():
                for f in files:
                    recipes[lib].append((mj['id'], os.path.join(d, f)))
    out = {}
    for lib, rs in sorted(recipes.items()):
        versions = {}
        for img in trees:
            p = os.path.join(img, 'lib', lib)
            if not os.path.isfile(p):
                continue
            md5 = hashlib.md5(open(p, 'rb').read()).hexdigest()
            v = versions.setdefault(md5, {'builds': 0, 'car_folders': 0, 'mods': {}, '_file': p})
            v['builds'] += 1
            v['car_folders'] += len(removed.get(img) or {})
        for md5, v in versions.items():
            for mod, r in rs:
                text = open(r).read()
                if re.search(r'^native %s\b' % md5, text, re.M):
                    v['mods'].setdefault(mod, []).append('has it (%s)' % os.path.basename(r).rsplit('.', 1)[0])
                    continue
                if not re.search(r'^(verify|site) ', text, re.M):
                    continue
                res = subprocess.run([sys.executable, os.path.join(HERE, 'sitefind.py'), 'fits', r, v['_file']],
                                     capture_output=True, text=True).stdout.strip().split()
                if res and res[0] in ('fits', 'applied'):
                    v['mods'].setdefault(mod, []).append('%s (%s)' % (res[0], os.path.basename(r).rsplit('.', 1)[0]))
        for v in versions.values():
            v.pop('_file')
        out[lib] = dict(sorted(versions.items(), key=lambda x: -x[1]['builds']))
    return out


def md_native(nat):
    out = ['# Native libraries', '',
           'Every version of the libraries that catalogue mods patch, on the stock trees, and how each mod covers it:',
           '"fits" (a recipe applies), "has it" (the mod\'s `native` line: the library already does it), or nothing.',
           'md5s and recipe ids only.', '']
    for lib, vs in nat.items():
        out += ['## `%s`' % lib, '', '| Version (md5) | Builds | Car folders | Covered by |', '|---|---|---|---|']
        for md5, v in vs.items():
            cov = '; '.join('%s: %s' % (m, ', '.join(h)) for m, h in sorted(v['mods'].items())) or '**not covered**'
            out.append('| `%s` | %d | %d | %s |' % (md5, v['builds'], v['car_folders'], cov))
        out.append('')
    return '\n'.join(out)


def build(args):
    prot = protection()
    pts, tree_img, removed = availability(args.matrix)
    n_images = len(set(tree_img.values())) if tree_img else 0
    db = {'apps': [], 'points': {}}
    for cat in catalogue():
        files = cat.get('files', [])
        apks = [os.path.basename(f).rsplit('.', 1)[0] for f in files if '/app/' in f or '/priv-app/' in f]
        app = {'app': cat['app'], 'package': cat.get('package'), 'files': [os.path.basename(f) for f in files],
               'points': []}
        classes = {p['id']: p.get('find', {}).get('name') for p in cat['points'] if p['kind'] == 'class'}
        for p in cat['points']:
            owner = classes.get(p['id']) if p['kind'] == 'class' else classes.get(p.get('of'))
            rec = {'id': p['id'], 'app': cat['app'], 'kind': p['kind'], 'of': p.get('of'),
                   'shape': shape(p).replace('`', ''), 'about': p.get('about', ''),
                   'allow': p.get('allow'), 'safety': p.get('safety', []),
                   'blocked': blockers(p, cat, owner, prot)}
            if pts is not None:
                a = pts.get(p['id'])
                found = a['found'] if a else set()
                rec['builds'] = {'found': len(found), 'of': n_images,
                                 'missing': dict(a['missing'].most_common()) if a else {}}
                cars_with = cars_removed = cars_total = 0
                for img, folders in removed.items():
                    for car, rm in folders.items():
                        cars_total += 1
                        if img not in found:
                            continue
                        if apks and all(x in rm for x in apks):
                            cars_removed += 1
                        else:
                            cars_with += 1
                rec['cars'] = {'with': cars_with, 'app_removed': cars_removed, 'of': cars_total}
                if cars_removed:
                    rec['blocked'].append('app removed for %d of %d cars (pkg.cfg)' % (cars_removed, cars_total))
                if found and len(found) < n_images:
                    rec['blocked'].append('not on %d of %d builds' % (n_images - len(found), n_images))
            app['points'].append(p['id'])
            db['points'][p['id']] = rec
        db['apps'].append(app)
    nat = native_inventory(args.matrix, args.mods, removed or {})
    if nat:
        db['native'] = nat
    return db


def md_app(app, db):
    out = ['# `%s`' % app['app'], '',
           'Package `%s`, from %s.' % (app['package'] or '(framework, every process)', ', '.join('`%s`' % f for f in app['files'])), '',
           '| Point | Kind | Shape | Where | Limits | About |', '|---|---|---|---|---|---|']
    for i in app['points']:
        r = db['points'][i]
        where = ''
        if 'builds' in r:
            where = '%d/%d builds' % (r['builds']['found'], r['builds']['of'])
            if r['cars']['of']:
                where += ', %d/%d car folders' % (r['cars']['with'], r['cars']['of'])
        lim = '; '.join([b for b in r['blocked']] + (['safety: ' + ', '.join(r['safety'])] if r['safety'] else []))
        out.append('| `%s` | %s | `%s` | %s | %s | %s |' % (i, r['kind'], r['shape'].replace('|', '\\|'), where,
                                                          lim.replace('|', '\\|'), r['about'].replace('|', '\\|')))
    return '\n'.join(out) + '\n'


def md_index(db):
    out = ['# Hook point reference', '',
           'Made by `tools/mkhookref.py` from the catalogue, the protection rules and the stock trees it was given.',
           'Builds: stock trees with a map (a partial tree holds only some apps). Car folders: one per car per build',
           '(onebin/<car>), so a car on an older and a newer build counts twice.', '',
           '| App | Package | Points |', '|---|---|---|']
    for a in db['apps']:
        out.append('| [%s](%s.md) | `%s` | %d |' % (a['app'], a['app'], a['package'] or '-', len(a['points'])))
    return '\n'.join(out) + '\n'


PAGE = """<title>Hook reference</title>
<style>
:root{--bg:#fff;--fg:#1c1d20;--mute:#5d6068;--line:#e3e4e8;--card:#f6f7f9;--accent:#2457c5;--warn:#9a5b00;--block:#a3261d}
@media (prefers-color-scheme:dark){:root{--bg:#141518;--fg:#e8e9ec;--mute:#a0a3ab;--line:#2b2d33;--card:#1c1e22;--accent:#7aa2ff;--warn:#e0a84a;--block:#ff7b70;color-scheme:dark}}
body{background:var(--bg);color:var(--fg);font:14px/1.45 system-ui,sans-serif;margin:0;padding:16px}
header{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-bottom:12px}
h1{font-size:20px;margin:0 12px 0 0}
input,select{font:inherit;padding:6px 8px;border:1px solid var(--line);border-radius:6px;background:var(--card);color:var(--fg)}
input{flex:1;min-width:200px}
.app{margin:18px 0 6px;font-size:16px}
details{border:1px solid var(--line);border-radius:6px;margin:4px 0;background:var(--card)}
summary{cursor:pointer;padding:6px 10px;display:flex;gap:10px;flex-wrap:wrap;align-items:baseline}
code{font:12.5px ui-monospace,monospace}
.k{color:var(--mute);font-size:12px}.w{color:var(--mute);font-size:12px;margin-left:auto}
.body{padding:4px 12px 10px;border-top:1px solid var(--line)}
.b{color:var(--block)}.s{color:var(--warn)}
ul{margin:4px 0;padding-left:18px}
</style>
<header><h1>Hook reference</h1><input id=q placeholder="search id, class, method, about"><select id=f>
<option value="">all</option><option value=blocked>has limits</option><option value=free>no limits</option><option value=partial>not on every build</option></select>
<span id=n class=k></span></header><main id=m></main>
<script>
const DB=__DB__;const m=document.getElementById('m'),q=document.getElementById('q'),f=document.getElementById('f'),n=document.getElementById('n');
const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
function draw(){const t=q.value.toLowerCase(),flt=f.value;let shown=0,h='';
for(const a of DB.apps){let rows='';for(const id of a.points){const r=DB.points[id];
const hay=(id+' '+r.shape+' '+r.about).toLowerCase();if(t&&!hay.includes(t))continue;
const part=r.builds&&r.builds.found<r.builds.of;if(flt=='blocked'&&!r.blocked.length)continue;if(flt=='free'&&r.blocked.length)continue;if(flt=='partial'&&!part)continue;
shown++;let w=r.builds?`${r.builds.found}/${r.builds.of} builds`+(r.cars&&r.cars.of?`, ${r.cars.with}/${r.cars.of} car folders`:''):'';
let miss=r.builds&&Object.keys(r.builds.missing).length?'<p class=k>Missing: '+Object.entries(r.builds.missing).map(([k,v])=>esc(v+'× '+k)).join('; ')+'</p>':'';
rows+=`<details><summary><code>${esc(id)}</code><span class=k>${r.kind}</span><span class=w>${esc(w)}</span></summary><div class=body>
<p><code>${esc(r.shape)}</code></p>${r.about?'<p>'+esc(r.about)+'</p>':''}
${r.blocked.length?'<ul>'+r.blocked.map(b=>'<li class=b>'+esc(b)+'</li>').join('')+'</ul>':''}
${r.safety.length?'<p class=s>safety: '+esc(r.safety.join(', '))+'</p>':''}${miss}</div></details>`}
if(rows)h+=`<div class=app><b>${esc(a.app)}</b> <span class=k>${esc(a.package||'framework, every process')}</span></div>`+rows}
if(DB.native&&!t&&!flt){h+='<div class=app><b>native libraries</b> <span class=k>versions on the stock trees and which mods cover them</span></div>';
for(const [lib,vs] of Object.entries(DB.native)){let r='';for(const [md5,v] of Object.entries(vs)){const c=Object.entries(v.mods).map(([m,x])=>esc(m+': '+x.join(', '))).join('; ');
r+=`<li><code>${md5.slice(0,8)}</code> ${v.builds} builds, ${v.car_folders} car folders: ${c||'<span class=b>not covered</span>'}</li>`}
h+=`<details><summary><code>${esc(lib)}</code><span class=k>${Object.keys(vs).length} versions</span></summary><div class=body><ul>${r}</ul></div></details>`}}
m.innerHTML=h||'<p class=k>No points match.</p>';n.textContent=shown+' points'}
q.oninput=f.onchange=draw;draw();
</script>
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--matrix'); ap.add_argument('--mods', nargs='*', default=[]); ap.add_argument('--out', default=os.path.join(REPO, 'out', 'hookref'))
    args = ap.parse_args()
    db = build(args)
    os.makedirs(args.out, exist_ok=True)
    json.dump(db, open(os.path.join(args.out, 'hookref.json'), 'w'), indent=1)
    open(os.path.join(args.out, 'index.md'), 'w').write(md_index(db))
    for a in db['apps']:
        open(os.path.join(args.out, a['app'] + '.md'), 'w').write(md_app(a, db))
    if db.get('native'):
        open(os.path.join(args.out, 'native.md'), 'w').write(md_native(db['native']))
    open(os.path.join(args.out, 'index.html'), 'w').write(PAGE.replace('__DB__', json.dumps(db).replace('</', '<\\/')))
    print('%d apps, %d points -> %s' % (len(db['apps']), len(db['points']), args.out))


if __name__ == '__main__':
    main()
