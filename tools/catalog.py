#!/usr/bin/env python3
"""The community mod catalogue: catalog/<id>.json, one per mod, added by pull request.
Each entry points at the author's own signed release zip (pinned by SHA-256) and repo;
the author's key goes on HMG-API's trusted author list (maps/authors.json) with it, so
owners install the mod without the unknown-author warning once a HMG-API release
carries the list. The wiki's Community mods page is made from the entries.

  tools/catalog.py add <zip> --download <url> [--repo <url>] [--prerelease]
        write catalog/<id>.json from a signed package (tools/mkmodpkg.sh) and list its
        author key in maps/authors.json; an update keeps the entry's author key, or moves
        it to a new one the zip's key-handover.json leads to (recorded in "key_from").
        A final removes the mod's pre-release entry once it is as new, or when it moves the
        mod to a new key (a pre-release takes the final's key). A mod that only has a
        pre-release so far keeps that one's key, or moves the same way.
        --prerelease: a pre-release (x.y.z-tag), into catalog/prerelease/<id>.json instead:
        newer than the mod's final entry (if it has one) and signed with its author key.
        Head units from 2.0.0-beta.2 show it when the owner turns on "Show pre-releases"
        (and to a unit that has a pre-release of the mod); older ones never read the folder
  tools/catalog.py check [--download] [--base <git ref>]
        every entry well-formed and its key listed; --download fetches each zip, checks
        its SHA-256 and signature and that it is the mod and version the entry says;
        --base refuses an entry whose author key changed, a version that went back, and
        changes to authors who aren't the ones the changed entries name. A pre-release that
        isn't newer than its final (head units ignore it) is a warning, refused only for a
        mod changed since --base
  tools/catalog.py bump --base <git ref> --head <git ref>
        whether head is only a version bump of one existing entry (same author key, newer
        version, a release of the entry's repo, signed; nothing else changed, except that
        the mod's own pre-release may go when the new version is as new and by the same key):
        the Catalogue auto-merge workflow merges such a pull request
  tools/catalog.py fetch <dir> <id>... | --list <file>
        each entry's download into <dir>/<id>-<version>.zip, after the same checks as
        check --download (a test unit's mods: docs/car-test.md; releases attach no mods).
        A list file's lines are ids, or "<id> <version> <url> <sha256>" to pin a
        pre-release of a catalogue mod instead, for a HMG-API pre-release only: from the
        entry's repo's releases, newer than the entry, signed with the entry's author key
  tools/catalog.py updates [--apply <id>]
        each entry whose repo has a newer final release: "<id> <old> <new> <download>"
        lines (the zip named as the entry's download, or <id>-<version>.zip /
        <id>-v<version>.zip; withdrawn versions skipped). --apply writes that entry from
        the release's zip, as add does: the Catalogue updates workflow opens it as a bump
  tools/catalog.py wiki <out.md>
        the Community mods page
  tools/catalog.py index [<out>] | --prerelease
        catalog/index.json: every entry in one file, for the head unit's catalogue (one request);
        once the repo has one, add writes it again and check refuses one that isn't the entries.
        --prerelease: only catalog/prerelease/index.json, written again from its entries
"""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, tempfile, urllib.request, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(REPO, 'catalog')
AUTHORS = os.path.join(REPO, 'maps', 'authors.json')
MAX_FILES, MAX_BYTES = 2000, 64 << 20   # the engine's limits (Packages.java)

ID = re.compile(r'^[a-z0-9][a-z0-9-]{0,63}$')
UUID = re.compile(r'^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
VERSION = re.compile(r'^\d+\.\d+\.\d+([-+][0-9A-Za-z.-]+)?$')
FINAL = re.compile(r'^\d+\.\d+\.\d+$')   # what an entry's "version" is: no pre-releases (docs/releasing.md)
PRERELEASE = re.compile(r'^\d+\.\d+\.\d+-')   # and in catalog/prerelease/: x.y.z-tag, as head units take it (not x.y.z+build)
HTTPS = re.compile(r'^https://[A-Za-z0-9.-]+(:\d+)?/[^\s<>()\[\]"\']*$')
FIELDS = {'id', 'name', 'description', 'authors', 'license', 'uuid', 'version', 'repo', 'download', 'sha256', 'system', 'hmgapi',
          'requires', 'conflicts', 'replaces', 'replaces_keys', 'wifi', 'key_from'}   # requires/conflicts: as the zip's mod.json (HMG-API's catalogue installs requires first);
#                                            replaces: the mods it takes over from under a new id (installing it removes them)
#                                            replaces_keys: {old id: [its author keys]}, each with a step for that id in the
#                                            zip's key-handover.json (a head unit offers it only to an old mod by such a key)
#                                            wifi: {"hotspot": true} as mod.json (a chip the unit never powers will do, SystemCheck)
# the only hosts the head unit downloads from (Http.HOSTS): a download anywhere else could never install
GITHUB = {'github.com', 'api.github.com', 'raw.githubusercontent.com', 'objects.githubusercontent.com',
          'release-assets.githubusercontent.com', 'codeload.github.com'}
# a version range as the engine reads it (Version.one): each part an operator and a version, or "" / "*"
RANGE_PART = re.compile(r'^(>=|<=|>|<|=|\^|~)?v?\d+(\.\d+){0,2}(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$')
INDEX = os.path.join(CATALOG, 'index.json')
# catalog/prerelease/<id>.json: a mod's pre-release, as an entry; prerelease/index.json is all of them, always
# written (the head unit reads only the index there: a raw file, no API call)
PRE = os.path.join(CATALOG, 'prerelease')
PRE_INDEX = os.path.join(PRE, 'index.json')
# catalog/withdrawn.json: versions maintainers stopped ([{"id", "versions": range, "why"}]); head units skip
# them, from the catalogue or a mod's own releases. A maintainer's change: never part of a submission.
WITHDRAWN = os.path.join(CATALOG, 'withdrawn.json')
NOT_ENTRIES = ('index.json', 'withdrawn.json')
NEEDED = ['id', 'name', 'description', 'authors', 'uuid', 'version', 'repo', 'download', 'sha256']


def die(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def load(path):
    with open(path) as f:
        return json.load(f)


def save(path, obj):
    with open(path, 'w') as f:
        json.dump(obj, f, indent=2, ensure_ascii=False)
        f.write('\n')


def vkey(v):
    """a version for ordering, by semver precedence as hmgapi.engine.Version: numbers, then a
    release above its pre-releases, whose dot-separated parts compare one at a time,
    numbers as numbers and before words (rc.9 < rc.10 < rc.a)"""
    m = re.match(r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?', v)
    if not m:
        return (0, 0, 0, (0, ()))
    if not m[4]:
        return (int(m[1]), int(m[2]), int(m[3]), (1,))
    return (int(m[1]), int(m[2]), int(m[3]),
            (0, tuple((0, int(i), '') if re.fullmatch(r'0|[1-9]\d*', i) else (1, 0, i) for i in m[4].split('.'))))


def unpack(zpath, dest):
    """the package's files under dest (refusing paths out of it, links and oversize),
    then its mod folder: dest itself or its one subfolder, as the engine takes it"""
    with zipfile.ZipFile(zpath) as z:
        infos = [i for i in z.infolist() if not i.is_dir()]
        if len(infos) > MAX_FILES or sum(i.file_size for i in infos) > MAX_BYTES:
            die(f'{zpath}: more than {MAX_FILES} files or {MAX_BYTES >> 20} MB')
        for i in infos:
            n = i.filename
            if n.startswith('/') or '\\' in n or '..' in n.split('/') or (i.external_attr >> 16) & 0o170000 == 0o120000:
                die(f'{zpath}: refused entry {n!r}')
            out = os.path.join(dest, n)
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with z.open(i) as src, open(out, 'wb') as dst:
                shutil.copyfileobj(src, dst)
    if os.path.isfile(os.path.join(dest, 'mod.json')):
        return dest
    subs = [d for d in os.listdir(dest) if os.path.isdir(os.path.join(dest, d))]
    if len(subs) == 1 and os.path.isfile(os.path.join(dest, subs[0], 'mod.json')):
        return os.path.join(dest, subs[0])
    die(f'{zpath}: no mod.json')


_engine = None


def verify(moddir, uuid=None):
    """hmgapi.engine.Signing verify, the same code the head unit runs (compiled once per
    run; HMGAPI_ENGINE_CLASSES: already compiled from this repo's engine, as the tests do)"""
    global _engine
    given = os.environ.get('HMGAPI_ENGINE_CLASSES', '')
    if _engine is None and given and os.path.isdir(os.path.join(given, 'hmgapi', 'engine')):
        _engine = given
    if _engine is None:
        _engine = tempfile.mkdtemp(prefix='catalog-engine-')
        src = [os.path.join(REPO, 'core/runtime/java/hmgapi/engine', f)
               for f in os.listdir(os.path.join(REPO, 'core/runtime/java/hmgapi/engine')) if f.endswith('.java')]
        subprocess.run(['javac', '--release', '8', '-Xlint:-options', '-nowarn', '-d', _engine] + src,
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    r = subprocess.run(['java', '-cp', _engine, 'hmgapi.engine.Signing', 'verify', moddir] + ([uuid] if uuid else []),
                       capture_output=True, text=True)
    return r.returncode == 0, (r.stdout + r.stderr).strip()


def handover(moddir, from_uuid, mid=None):
    """hmgapi.engine.Signing handover-check: moddir verifies, and its key-handover.json leads from
    from_uuid to the key it's signed with (as the head unit checks an update by a new key); with mid,
    the steps for that id (a mod moddir replaces)"""
    verify(moddir)   # the engine compiled
    r = subprocess.run(['java', '-cp', _engine, 'hmgapi.engine.Signing', 'handover-check', moddir, from_uuid] + ([mid] if mid else []),
                       capture_output=True, text=True)
    return r.returncode == 0, (r.stdout + r.stderr).strip()


def boot_files(moddir):
    """hmgapi.engine.BootLibs: what the head unit would refuse in the mod's patches.json (boot-critical files,
    unless the owner's overrides.allow_critical lists them), and what it would only warn about"""
    verify(moddir)   # the engine compiled
    r = subprocess.run(['java', '-cp', _engine, 'hmgapi.engine.BootLibs', moddir], capture_output=True, text=True,
                       env=dict(os.environ, HMGAPI_ROOT=os.path.join(moddir, 'no-unit')))
    said = {w: [x[9:] for x in r.stdout.splitlines() if x.startswith(w + '  ')] for w in ('refused', 'warning')}
    if r.returncode not in (0, 3) or (r.returncode == 3) != bool(said['refused']):
        said['refused'].append(f'patches.json can\'t be checked: {(r.stdout + r.stderr).strip()}')
    return said['refused'], said['warning']


def package(zpath):
    """mod.json, the signed manifest and the SHA-256 of a package, after its signature checks"""
    work = tempfile.mkdtemp(prefix='catalog-pkg-')
    try:
        d = unpack(zpath, work)
        ok, out = verify(d)
        if not ok:
            die(f'{zpath}: {out}')
        no, look = boot_files(d)
        for x in look:
            print(f'warning: {x}')
        if no:
            die('\n'.join(f'{zpath}: head units refuse this change: {x}' for x in no))
        mod = load(os.path.join(d, 'mod.json'))
        man = load(os.path.join(d, 'META-HMGAPI', 'manifest.json'))
    finally:
        shutil.rmtree(work, ignore_errors=True)
    h = hashlib.sha256()
    with open(zpath, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return mod, man, h.hexdigest()


def fetch(url, dest):
    req = urllib.request.Request(url, headers={'User-Agent': 'HMG-API catalog check'})
    with urllib.request.urlopen(req, timeout=60) as r, open(dest, 'wb') as f:
        n = 0
        for b in iter(lambda: r.read(1 << 20), b''):
            n += len(b)
            if n > MAX_BYTES:
                die(f'{url}: bigger than {MAX_BYTES >> 20} MB')
            f.write(b)


def range_error(r):
    """why the engine couldn't read version range r, or None"""
    if not isinstance(r, str):
        return f'{r!r} isn\'t text'
    if r.strip() in ('', '*'):
        return None
    bad = [x for x in r.split() if not RANGE_PART.match(x)]
    return f'"{r}" isn\'t a version range ({", ".join(bad)})' if bad else None


def dep_error(d):
    """why a requires/conflicts item can't be read, or None"""
    if isinstance(d, str):
        mid, _, r = d.strip().partition(' ')
    elif isinstance(d, dict):
        mid, r = str(d.get('id', '')), d.get('version')
    else:
        return f'{d!r} isn\'t "<id> [range]" or {{"id": ..., "version": ...}}'
    if not ID.match(mid):
        return f'{mid!r} isn\'t a mod id'
    return range_error(r) if r not in (None, '') else None


def host(url):
    m = re.match(r'^https://([^/:]+)', str(url))
    return m[1].lower() if m else ''


def index_of(es):
    return {'mods': [es[n] for n in sorted(es)]}


def entries(folder=CATALOG):
    if not os.path.isdir(folder):
        return {}
    return {f[:-5]: load(os.path.join(folder, f)) for f in sorted(os.listdir(folder)) if f.endswith('.json') and f not in NOT_ENTRIES}


def pre_entries():
    return entries(PRE)


def stale(pe, e):
    """pre-release entry pe isn't newer than the final's entry e: head units ignore it"""
    return vkey(str(pe.get('version', ''))) <= vkey(str(e.get('version', '')))


def write_pre_index():
    pes = pre_entries()
    if pes:
        save(PRE_INDEX, index_of(pes))
    elif os.path.exists(PRE_INDEX):
        os.remove(PRE_INDEX)
        if not os.listdir(PRE):
            os.rmdir(PRE)


# ---- add


def replaced_ids(rep):
    return [d.strip().partition(' ')[0] if isinstance(d, str) else str(d.get('id')) for d in rep or [] if isinstance(d, (str, dict))]


def replaces_keys(zpath, mod, uuid):
    """{old id: [keys]} for each mod the zip replaces whose author handed it over: a step for that id in the
    zip's key-handover.json, leading from that key to the zip's (checked). An old mod by the zip's own key needs none."""
    ids = replaced_ids(mod.get('replaces'))
    if not ids:
        return {}
    work = tempfile.mkdtemp(prefix='catalog-replaces-')
    try:
        d = unpack(zpath, work)
        hf = os.path.join(d, 'key-handover.json')
        steps = load(hf).get('steps') or [] if os.path.isfile(hf) else []
        out = {}
        for old in ids:
            for st in steps:
                k = str(st.get('from', '')).lower() if isinstance(st, dict) and st.get('id') == old else None
                if not k or k == uuid or k in out.get(old, []):
                    continue
                ok, why = handover(d, k, old)
                if not ok:
                    die(f'{mod["id"]}: key-handover.json\'s step for {old} from {k} doesn\'t check: {why}')
                out.setdefault(old, []).append(k)
            if old not in out:
                print(f'note: {mod["id"]} replaces {old}, but no key hands {old} over (key-handover.json): head units offer it '
                      f'in place of {old} only where {old} is signed with {mod["id"]}\'s own key ({uuid})')
        return out
    finally:
        shutil.rmtree(work, ignore_errors=True)


def entry_of(a, mod, mid, ver, uuid, key_from, sha):
    """the catalogue entry for a signed package's mod.json"""
    if mod.get('id') != mid or mod.get('version') != ver:
        die(f'{a.zip}: mod.json says {mod.get("id")} {mod.get("version")}, the signature {mid} {ver}')
    repo = a.repo or mod.get('repo')
    if not repo:
        die('no repo: give --repo <url> (or put "repo" in mod.json)')
    authors = mod.get('authors') or []
    if not authors:
        die('mod.json has no "authors"')
    e = {'id': mid, 'name': mod.get('name', mid), 'description': mod.get('description', ''), 'authors': authors,
         'license': mod.get('license', ''), 'uuid': uuid, 'version': ver, 'repo': repo, 'download': a.download, 'sha256': sha}
    if mod.get('hmgapi'):
        e['hmgapi'] = mod['hmgapi']
    if mod.get('system'):
        e['system'] = mod['system']
    for k in ('requires', 'conflicts', 'replaces'):   # what the head unit's catalogue resolves before downloading
        if mod.get(k):
            e[k] = mod[k]
    rk = replaces_keys(a.zip, mod, uuid)
    if rk:
        e['replaces_keys'] = rk
    w = mod.get('wifi')
    if isinstance(w, dict) and (w.get('hotspot') is True or w.get('projection') is True):
        e['wifi'] = {'hotspot': True}   # so the head unit judges "system" as the install will (an unpowered chip will do;
                                        # the projection AP brings the hotspot feature with it, as Engine.wifiAsk)
    if key_from:
        e['key_from'] = list(dict.fromkeys(key_from))
    if not e['license']:
        del e['license']
    return e


def list_author(uuid, authors, repo):
    """the entry's author key on maps/authors.json, its repo with it; (authors.json, the key's old listing or None)"""
    au = load(AUTHORS)
    listed = au['authors'].get(uuid)
    if listed is None:
        au['authors'][uuid] = {'name': authors[0], 'repos': [repo]}
    else:
        listed.setdefault('repos', [])
        if not any(repo == r or repo.startswith(r.rstrip('/') + '/') for r in listed['repos']):
            listed['repos'].append(repo)
    save(AUTHORS, au)
    return au, listed


def cmd_add(a):
    mod, man, sha = package(a.zip)
    mid, ver, uuid = man['id'], man['version'], man['uuid'].lower()
    if a.prerelease:
        return add_pre(a, mod, mid, ver, uuid, sha)
    if not FINAL.match(ver):
        die(f'{mid} {ver} is a pre-release: the catalogue\'s own entries are final releases; '
            'a pre-release goes in with --prerelease (catalog/prerelease/, docs/releasing.md)')
    path, pre = os.path.join(CATALOG, mid + '.json'), os.path.join(PRE, mid + '.json')
    listed_at = path if os.path.exists(path) else pre   # no final yet: its pre-release says whose mod it is
    key_from = []
    if os.path.exists(listed_at):
        old = load(listed_at)
        key_from = [k for k in old.get('key_from') or [] if isinstance(k, str)]
        was = old.get('uuid', '').lower()
        if was != uuid:
            work = tempfile.mkdtemp(prefix='catalog-handover-')
            try:
                ok, out = handover(unpack(a.zip, work), was)
            finally:
                shutil.rmtree(work, ignore_errors=True)
            if not ok:
                die(f'{mid} is in the catalogue under author key {was}; this zip is signed with {uuid} ({out}). '
                    'Only the same key updates a mod, unless the old key hands it over: key-handover.json in the mod, made with '
                    'Signing handover <mod folder> <old key> <new key> (the mod reference\'s "Moving to a new key").')
            key_from.append(was)
            print(f'{mid}: author key {was} hands over to {uuid} (key-handover.json)')
        if listed_at == path and vkey(ver) < vkey(old.get('version', '0.0.0')):
            die(f'{mid} {ver} is older than the catalogue\'s {old.get("version")}')
    e = entry_of(a, mod, mid, ver, uuid, key_from, sha)
    os.makedirs(CATALOG, exist_ok=True)
    save(path, e)
    pe = load(pre) if os.path.exists(pre) else None
    if pe is not None and (stale(pe, e) or str(pe.get('uuid', '')).lower() != uuid):   # the final is out, or by a new key: its pre-release goes
        os.remove(pre)
        write_pre_index()
        print(f'catalog/prerelease/{mid}.json: removed ('
              + (f'{ver} is as new)' if stale(pe, e) else f'{pe.get("version")} is by author key {pe.get("uuid")}, the final\'s is now {uuid})'))
    au, listed = list_author(uuid, e['authors'], e['repo'])
    print(f'catalog/{mid}.json: {mid} {ver}, author key {uuid}' + ('' if listed else f' (added to maps/authors.json as {e["authors"][0]})'))
    problems = check_all(entries(), au, index=False, changed={mid})
    if problems:
        die('\n'.join(problems))
    if os.path.exists(INDEX):   # the repo keeps one: it stays the entries
        save(INDEX, index_of(entries()))
        print('catalog/index.json: written again')


def add_pre(a, mod, mid, ver, uuid, sha):
    """add --prerelease: catalog/prerelease/<id>.json, and its index"""
    if not PRERELEASE.match(ver) or not VERSION.match(ver):
        die(f'{mid} {ver} isn\'t a pre-release (x.y.z-tag): a final goes in without --prerelease')
    final = os.path.join(CATALOG, mid + '.json')
    fe = load(final) if os.path.exists(final) else None
    if fe is not None and stale({'version': ver}, fe):
        die(f'{mid} {ver} isn\'t newer than the catalogue\'s final {fe.get("version")}')
    if fe is not None and str(fe.get('uuid', '')).lower() != uuid:
        die(f'{mid} is in the catalogue under author key {fe.get("uuid")}; this zip is signed with {uuid}. A pre-release '
            'takes the final\'s key (a key handover goes in with a final)')
    path = os.path.join(PRE, mid + '.json')
    if os.path.exists(path):
        old = load(path)
        if vkey(ver) < vkey(str(old.get('version', ''))):
            die(f'{mid} {ver} is older than the catalogue\'s pre-release {old.get("version")}')
        if fe is None and str(old.get('uuid', '')).lower() != uuid:
            die(f'catalog/prerelease/{mid}.json is under author key {old.get("uuid")}; this zip is signed with {uuid}')
    e = entry_of(a, mod, mid, ver, uuid, [], sha)
    os.makedirs(PRE, exist_ok=True)
    save(path, e)
    write_pre_index()
    au, listed = list_author(uuid, e['authors'], e['repo'])
    print(f'catalog/prerelease/{mid}.json: {mid} {ver}, author key {uuid}'
          + ('' if listed else f' (added to maps/authors.json as {e["authors"][0]})'))
    problems = check_all(entries(), au, index=False, changed={mid})
    if problems:
        die('\n'.join(problems))


# ---- check


def check_entry(name, e, authors, pre=False):
    p = []
    where = f'catalog/{"prerelease/" if pre else ""}{name}.json'
    say = lambda m: p.append(f'{where}: {m}')
    if not isinstance(e, dict):
        return [f'{where}: not an object']
    for k in NEEDED:
        if not e.get(k):
            say(f'no "{k}"')
    for k in e:
        if k not in FIELDS:
            say(f'unknown field "{k}"')
    if e.get('id') != name:
        say(f'"id" {e.get("id")!r} isn\'t the file name')
    if not ID.match(name):
        say('the id is lowercase letters, digits and dashes (64 at most)')
    if e.get('uuid') and not UUID.match(str(e['uuid'])):
        say(f'"uuid" {e["uuid"]!r} isn\'t an author key UUID (lowercase)')
    elif e.get('uuid') and e['uuid'] not in authors:
        say(f'author key {e["uuid"]} isn\'t in maps/authors.json')
    if e.get('version') and not VERSION.match(str(e['version'])):
        say(f'"version" {e["version"]!r} isn\'t x.y.z')
    elif e.get('version') and not pre and not FINAL.match(str(e['version'])):
        say(f'"version" {e["version"]!r} is a pre-release: it goes in catalog/prerelease/ (add --prerelease)')
    elif e.get('version') and pre and FINAL.match(str(e['version'])):
        say(f'"version" {e["version"]!r} is a final release: it goes in catalog/{name}.json')
    elif e.get('version') and pre and not PRERELEASE.match(str(e['version'])):
        say(f'"version" {e["version"]!r} isn\'t a pre-release (x.y.z-tag): head units leave it out')
    for k in ('repo', 'download'):
        if e.get(k) and not HTTPS.match(str(e[k])):
            say(f'"{k}" isn\'t an https:// link')
    if e.get('download') and HTTPS.match(str(e['download'])) and host(e['download']) not in GITHUB:
        say(f'"download" is on {host(e["download"])}: the head unit only downloads from GitHub ({", ".join(sorted(GITHUB))})')
    if e.get('sha256') and not re.match(r'^[0-9a-f]{64}$', str(e['sha256'])):
        say('"sha256" isn\'t 64 lowercase hex digits')
    if not isinstance(e.get('authors', []), list) or not all(isinstance(x, str) and x for x in e.get('authors', [])):
        say('"authors" is a list of names')
    for k in ('name', 'description', 'license'):
        if k in e and (not isinstance(e[k], str) or '\n' in e[k]):
            say(f'"{k}" is one line of text')
    for k in ('requires', 'conflicts', 'replaces'):
        if k in e and not isinstance(e[k], list):
            say(f'"{k}" is a list of "<id> [range]" or {{"id": ..., "version": ...}}, as in mod.json')
        for d in e.get(k) or [] if isinstance(e.get(k), list) else []:
            why = dep_error(d)
            if why:
                say(f'"{k}": {why}')
            elif k == 'replaces' and (d.strip().partition(' ')[0] if isinstance(d, str) else str(d.get('id'))) == e.get('id'):
                say('"replaces" names the mod itself')
    if 'replaces_keys' in e:
        rk, ids = e['replaces_keys'], replaced_ids(e.get('replaces') if isinstance(e.get('replaces'), list) else [])
        if not isinstance(rk, dict) or not rk or not all(
                k in ids and isinstance(v, list) and v and all(isinstance(u, str) and UUID.match(u) and u != e.get('uuid') for u in v)
                for k, v in rk.items()):
            say('"replaces_keys" is {"<an id in replaces>": [author key UUIDs (lowercase), not this one]}')
    if 'key_from' in e and (not isinstance(e['key_from'], list) or not e['key_from']
                            or not all(isinstance(k, str) and UUID.match(k) and k != e.get('uuid') for k in e['key_from'])):
        say('"key_from" is the list of earlier author key UUIDs (lowercase), not this one')
    if 'hmgapi' in e and range_error(e['hmgapi']):
        say(f'"hmgapi": {range_error(e["hmgapi"])}')
    if 'wifi' in e and e['wifi'] != {'hotspot': True}:
        say('"wifi" is {"hotspot": true}, as in mod.json, or left out')
    return p


def check_all(es, au, index=True, changed=()):
    authors = au.get('authors', {})
    p = []
    for uuid, a in authors.items():
        if not UUID.match(uuid):
            p.append(f'maps/authors.json: {uuid!r} isn\'t an author key UUID (lowercase)')
        if not isinstance(a, dict) or not a.get('name'):
            p.append(f'maps/authors.json: {uuid} has no "name"')
        for r in (a.get('repos') or []) if isinstance(a, dict) else []:
            if not HTTPS.match(str(r)):
                p.append(f'maps/authors.json: {uuid}: {r!r} isn\'t an https:// link')
    for name, e in es.items():
        p += check_entry(name, e, authors)
    if index and os.path.exists(INDEX) and load(INDEX) != index_of(es):
        p.append('catalog/index.json isn\'t the entries: write it again (tools/catalog.py index)')
    p += check_pre(es, authors, index, changed)
    if os.path.exists(WITHDRAWN):
        w = load(WITHDRAWN)
        w = w.get('withdrawn') if isinstance(w, dict) else w
        if not isinstance(w, list):
            p.append('catalog/withdrawn.json: {"withdrawn": [{"id", "versions", "why"}, ...]}')
        for i, x in enumerate(w if isinstance(w, list) else []):
            if not isinstance(x, dict) or not ID.fullmatch(str(x.get('id', ''))):
                p.append(f'catalog/withdrawn.json: entry {i + 1} has no mod "id"')
            elif not isinstance(x.get('why'), str) or not x['why'].strip():
                p.append(f'catalog/withdrawn.json: {x["id"]}: say "why" (owners see it)')
            elif 'versions' in x and range_error(str(x['versions'])):
                p.append(f'catalog/withdrawn.json: {x["id"]}: "versions" {range_error(str(x["versions"]))}')
    return p


def check_pre(es, authors, index=True, changed=()):
    """catalog/prerelease/: each entry well-formed, newer than its final and by the final's key; the index the entries.
    One that isn't newer (its final came out first) only fails for a mod in changed: head units ignore it, so it
    doesn't hold up the other mods; the next final's add removes it"""
    p, pes = [], pre_entries()
    for name, e in pes.items():
        bad = check_entry(name, e, authors, pre=True)
        p += bad
        f = es.get(name)
        if bad or not isinstance(f, dict):
            continue
        why = []
        if stale(e, f):
            why.append(f'catalog/prerelease/{name}.json: {e.get("version")} isn\'t newer than the final {f.get("version")}: remove it')
        if str(e.get('uuid', '')).lower() != str(f.get('uuid', '')).lower():
            why.append(f'catalog/prerelease/{name}.json: author key {e.get("uuid")}, the final\'s is {f.get("uuid")}: a pre-release '
                       'takes the final\'s key')
        if stale(e, f) and name not in changed:
            for x in why:
                print(f'warning: {x}')
        else:
            p += why
    if not index:
        pass
    elif pes and (not os.path.exists(PRE_INDEX) or load(PRE_INDEX) != index_of(pes)):
        p.append('catalog/prerelease/index.json isn\'t the entries (head units read only the index there): write it again '
                 '(tools/catalog.py index --prerelease)')
    elif not pes and os.path.exists(PRE_INDEX) and (load(PRE_INDEX) or {}).get('mods'):
        p.append('catalog/prerelease/index.json lists entries the folder doesn\'t have: write it again '
                 '(tools/catalog.py index --prerelease)')
    return p


def git_show(ref, path):
    r = subprocess.run(['git', '-C', REPO, 'show', f'{ref}:{path}'], capture_output=True, text=True)
    return json.loads(r.stdout) if r.returncode == 0 else None


def check_base(es, au, ref):
    p, changed = [], set()
    pes = pre_entries()
    p += base_folder('catalog/', es, ref, changed, 'catalog/prerelease/')
    p += base_folder('catalog/prerelease/', pes, ref, changed, 'catalog/', es)   # beside its final: check_pre compares the keys
    old_au = (git_show(ref, 'maps/authors.json') or {}).get('authors', {})
    new_au = au.get('authors', {})
    for uuid in set(old_au) | set(new_au):
        if old_au.get(uuid) != new_au.get(uuid) and uuid not in changed:
            p.append(f'maps/authors.json: {uuid} changed, but no catalogue entry of that author key did '
                     '(a submission changes only its own author; the maintainer edits the rest)')
    return p, changed


def base_folder(folder, es, ref, changed, other, beside=()):
    """check_base for one folder's entries (catalog/ or catalog/prerelease/): the author keys they change go in changed.
    An entry new to this folder answers to the one the base has in the other folder, if any: a final to the mod's
    pre-release, so another key can't take the mod over there either (beside: the mods not to look up)"""
    p = []
    for name, e in es.items():
        old = git_show(ref, f'{folder}{name}.json')
        if old == e:
            continue
        changed.add(str(e.get('uuid', '')).lower())
        first = old is None
        if first and name not in beside:
            old = git_show(ref, f'{other}{name}.json')
        if old is None:
            continue
        was = str(old.get('uuid', '')).lower()
        if was != str(e.get('uuid', '')).lower():
            if was in (e.get('key_from') or []):
                changed.add(was)   # the old key's author entry may change too
            else:
                p.append(f'{folder}{name}.json: the author key changed ({old.get("uuid")} to {e.get("uuid")}); only the same key '
                         'updates a mod, unless its zip hands the old key over (key-handover.json, then "key_from" names the old key)')
        elif not first and (old.get('key_from') or []) != (e.get('key_from') or []):
            p.append(f'{folder}{name}.json: "key_from" changed without a key change')
        if not first and vkey(str(e.get('version', ''))) < vkey(str(old.get('version', ''))):
            p.append(f'{folder}{name}.json: version went back ({old.get("version")} to {e.get("version")})')
    r = subprocess.run(['git', '-C', REPO, 'ls-tree', '--name-only', ref, folder], capture_output=True, text=True)
    for f in r.stdout.split():
        n = os.path.basename(f)[:-5]
        if f.endswith('.json') and n not in es and os.path.basename(f) not in NOT_ENTRIES:
            changed.add(str((git_show(ref, f) or {}).get('uuid', '')).lower())   # a removal: its author's to make
    return p


def cmd_check(a):
    es, au, pes = entries(), load(AUTHORS), pre_entries()
    p = check_all(es, au, changed={n for n in set(es) | set(pes) if git_show(a.base, f'catalog/{n}.json') != es.get(n)
                                   or git_show(a.base, f'catalog/prerelease/{n}.json') != pes.get(n)} if a.base else ())
    if a.base:
        bp, changed = check_base(es, au, a.base)
        p += bp
    if a.download and not p:
        todo = [('catalog/', n, e) for n, e in es.items() if not a.base or git_show(a.base, f'catalog/{n}.json') != e]
        todo += [('catalog/prerelease/', n, e) for n, e in pes.items() if not a.base or git_show(a.base, f'catalog/prerelease/{n}.json') != e]
        work = tempfile.mkdtemp(prefix='catalog-dl-')
        try:
            for folder, n, e in todo:
                d = os.path.join(work, folder.replace('/', '_'))
                os.makedirs(d, exist_ok=True)
                z, why = download(n, e, d)
                if why:
                    p.append(why.replace(f'catalog/{n}.json', f'{folder}{n}.json'))
        finally:
            shutil.rmtree(work, ignore_errors=True)
    for x in p:
        print('FAIL  ' + x)
    if p:
        sys.exit(1)
    print(f'ok    {len(es)} catalogue entries, {len(pes)} pre-releases, {len(au.get("authors", {}))} authors')


BUMP = {'version', 'download', 'sha256', 'description', 'requires', 'conflicts', 'wifi'}   # what a version bump may change
# ("replaces" and "replaces_keys" aren't: a bump that starts removing another mod on install is a maintainer's to review)


def head_entries(ref, folder):
    """the entries ref has in folder (catalog/ or catalog/prerelease/), by id, and whether it has an index.json there"""
    r = subprocess.run(['git', '-C', REPO, 'ls-tree', '--name-only', ref, folder], capture_output=True, text=True)
    names = [f[len(folder):] for f in r.stdout.split() if f.endswith('.json')]
    return {f[:-5]: git_show(ref, folder + f) for f in names if f not in NOT_ENTRIES}, 'index.json' in names


def pre_gone(a, n, new):
    """bump: why head's removal of n's pre-release isn't just what add does with its final new, or []"""
    where = f'catalog/prerelease/{n}.json'
    was, (left, index) = git_show(a.base, where), head_entries(a.head, 'catalog/prerelease/')
    if n in left:
        return [f'{where}: changed, not removed']
    if not isinstance(was, dict):
        return [f'{where}: {a.base} doesn\'t have it any more']
    if not stale(was, new):
        return [f'{where}: removed, but it\'s newer than the final {new.get("version")}']
    if str(was.get('uuid', '')).lower() != str(new.get('uuid', '')).lower():
        return [f'{where}: removed, but its author key is {was.get("uuid")}, the final\'s {new.get("uuid")}']
    if index != bool(left) or (left and git_show(a.head, 'catalog/prerelease/index.json') != index_of(left)):
        return ['catalog/prerelease/index.json isn\'t the entries']
    return []


def cmd_bump(a):
    """whether head, against base, is only a version bump of one existing entry: the same
    author key, a newer final version, a download from the entry's own repo's releases,
    signed by that key, and a description (if changed) as the package's mod.json says. The
    mod's own pre-release may go with it, as add removes it: no newer than the new version,
    by the same key, and prerelease/index.json the entries that are left.
    Run from trusted code (the base branch): reads head's files through git, never runs them."""
    no = []
    r = subprocess.run(['git', '-C', REPO, 'diff', '--no-renames', '--name-only', f'{a.base}...{a.head}'], capture_output=True, text=True)
    if r.returncode != 0:
        die(f'git diff {a.base}...{a.head}: {r.stderr.strip()}')
    files = r.stdout.split()
    pre = [f for f in files if re.fullmatch(r'catalog/prerelease/[a-z0-9][a-z0-9-]{0,63}\.json', f) and f != 'catalog/prerelease/index.json']
    if len(pre) == 1 and 'catalog/' + os.path.basename(pre[0]) in files:   # the bumped mod's own pre-release: pre_gone looks at it below
        files = [f for f in files if f not in (pre[0], 'catalog/prerelease/index.json')]
    else:
        pre = []
    if 'catalog/index.json' in files and len(files) == 2:   # the repo's index, written again with the bump: it must be just that
        if git_show(a.head, 'catalog/index.json') != index_of(head_entries(a.head, 'catalog/')[0]):
            no.append('catalog/index.json isn\'t the entries')
        files.remove('catalog/index.json')
    m = re.fullmatch(r'catalog/([a-z0-9][a-z0-9-]{0,63})\.json', files[0]) if len(files) == 1 else None
    if not m:
        no.append(f'changes {len(files)} files ({", ".join(files[:5])}), not one catalogue entry')
    else:
        n = m[1]
        old, new = git_show(a.base, files[0]), git_show(a.head, files[0])
        if old is None or new is None:
            no.append(f'{files[0]}: a new or removed entry')
        elif not isinstance(new, dict):
            no.append(f'{files[0]}: not an object')
        else:
            changed = {k for k in set(old) | set(new) if old.get(k) != new.get(k)}
            if changed - BUMP:
                no.append(f'{files[0]}: changes {", ".join(sorted(changed - BUMP))} (a bump changes only {", ".join(sorted(BUMP))})')
            if not {'version', 'sha256', 'download'} <= changed:
                no.append(f'{files[0]}: not a new release (version, download and sha256 all change in one)')
            no += check_entry(n, new, (git_show(a.base, 'maps/authors.json') or {}).get('authors', {}))
            if not no and vkey(new['version']) <= vkey(old['version']):
                no.append(f'{files[0]}: version {new["version"]} isn\'t newer than {old["version"]}')
            if not no and pre:
                no += pre_gone(a, n, new)
            base = str(new.get('repo', '')).rstrip('/') + '/releases/download/'
            if not no and not new['download'].startswith(base):
                no.append(f'{files[0]}: the download isn\'t a release of the mod\'s own repo ({base}...)')
            if not no:
                work = tempfile.mkdtemp(prefix='catalog-bump-')
                try:
                    z, why = download(n, new, work)
                    look = [] if why else boot_files(unpack(z, os.path.join(work, 'boot')))[1]
                    if why:
                        no.append(why)
                    elif look:   # allowed on a head unit, but not merged unseen
                        no += [f'{files[0]}: a maintainer has to look: {x}' for x in look]
                    elif changed & {'description', 'requires', 'conflicts', 'wifi'}:
                        pm = load(os.path.join(unpack(z, os.path.join(work, 'mod')), 'mod.json'))
                        if 'description' in changed and pm.get('description', '') != new['description']:
                            no.append(f'{files[0]}: the description isn\'t the zip\'s mod.json description')
                        if 'wifi' in changed and (new.get('wifi') or None) != ({'hotspot': True} if (pm.get('wifi') or {}).get('hotspot') is True else None):
                            no.append(f'{files[0]}: "wifi" isn\'t the zip\'s mod.json "wifi.hotspot"')
                        for k in ('requires', 'conflicts'):
                            if k in changed and (pm.get(k) or None) != (new.get(k) or None):
                                no.append(f'{files[0]}: "{k}" isn\'t the zip\'s mod.json "{k}"')
                finally:
                    shutil.rmtree(work, ignore_errors=True)
    for x in no:
        print('NO    ' + x)
    if no:
        sys.exit(1)
    print(f'ok    {n} {old["version"]} to {new["version"]}: a version bump by the same author key ({new["uuid"]}), '
          f'changes {", ".join(sorted(changed))}' + (f'; its pre-release {git_show(a.base, pre[0])["version"]} removed' if pre else ''))


def download(n, e, work):
    """an entry's download in work/: its SHA-256, signature (by the entry's author key), id
    and version checked. The zip's path, or None and why not."""
    z = os.path.join(work, n + '.zip')
    try:
        fetch(e['download'], z)
    except Exception as x:
        return None, f'catalog/{n}.json: can\'t download {e["download"]}: {x}'
    with open(z, 'rb') as f:
        sha = hashlib.sha256(f.read()).hexdigest()
    if sha != e['sha256']:
        return None, f'catalog/{n}.json: the download\'s SHA-256 is {sha}, the entry says {e["sha256"]}'
    d = unpack(z, os.path.join(work, n))
    ok, out = verify(d, e['uuid'])
    if not ok:
        return None, f'catalog/{n}.json: {out}'
    no, look = boot_files(d)
    for x in look:
        print(f'warning: catalog/{n}.json: {x}')
    if no:
        return None, '\n'.join(f'catalog/{n}.json: head units refuse this change: {x}' for x in no)
    man = load(os.path.join(d, 'META-HMGAPI', 'manifest.json'))
    if (man['id'], man['version']) != (e['id'], e['version']):
        return None, f'catalog/{n}.json: the download is {man["id"]} {man["version"]}, the entry says {e["id"]} {e["version"]}'
    for k in e.get('key_from') or []:   # every earlier key leads here: cars still on it follow
        ok, out = handover(d, k)
        if not ok:
            return None, f'catalog/{n}.json: "key_from" names {k}, but {out}'
    for old, ks in (e.get('replaces_keys') or {}).items():   # each old mod's key handed it over, for its id
        for k in ks:
            ok, out = handover(d, k, old)
            if not ok:
                return None, f'catalog/{n}.json: "replaces_keys" names {k} for {old}, but {out}'
    print(f'ok    {n} {e["version"]}: downloaded, SHA-256 and signature match (author key {e["uuid"]}'
          + (f', handed over from {", ".join(e["key_from"])}' if e.get('key_from') else '') + ')')
    return z, None


# ---- fetch


def hmgapi_version():
    m = re.search(r'HMGAPI_VERSION = "([^"]+)"', open(os.path.join(REPO, 'core/runtime/java/hmgapi/engine/Engine.java')).read())
    return m[1] if m else ''


def release_list(path):
    """[(id, None | {version, download, sha256})] from a fetch --list file"""
    out = []
    for i, line in enumerate(open(path).read().split('\n'), 1):
        w = line.split('#', 1)[0].split()
        if len(w) == 1:
            out.append((w[0], None))
        elif len(w) == 4:
            out.append((w[0], {'version': w[1], 'download': w[2], 'sha256': w[3]}))
        elif w:
            die(f'{path}:{i}: wanted "<id>" or "<id> <version> <url> <sha256>"')
    return out


def check_pin(n, e, pin, core, src):
    """why a list file's pin (src) of a pre-release isn't allowed, or []"""
    v, url, base = pin['version'], pin['download'], e.get('repo', '').rstrip('/') + '/releases/download/'
    say = lambda m: [f'{src}: {n} {v}: {m}']
    if '-' not in core:
        return say(f'HMG-API {core} is a final release, which takes catalogue entries only (list {n} {v} in the catalogue)')
    if not VERSION.match(v) or '-' not in v:
        return say('a pin outside the catalogue is for a pre-release (x.y.z-tag); a final goes in the catalogue')
    if vkey(v) <= vkey(str(e.get('version', ''))):
        return say(f'not newer than the catalogue\'s {e.get("version")}')
    if not HTTPS.match(url) or not url.startswith(base):
        return say(f'the download must be a release of the mod\'s own repo ({base}...)')
    if not re.match(r'^[0-9a-f]{64}$', pin['sha256']):
        return say('the SHA-256 isn\'t 64 lowercase hex digits')
    return []


def cmd_fetch(a):
    es, authors = entries(), load(AUTHORS).get('authors', {})
    if bool(a.list) == bool(a.ids):
        die('fetch: give ids or --list, not both')
    todo = release_list(a.list) if a.list else [(n, None) for n in a.ids]
    core = hmgapi_version()
    p = [f'{n}: not in the catalogue (no catalog/{n}.json)' for n, _ in todo if n not in es]
    for n, pin in todo:
        if n in es:
            p += check_entry(n, es[n], authors)
            if pin:
                p += check_pin(n, es[n], pin, core, a.list)
    if not p:
        os.makedirs(a.dir, exist_ok=True)
        work = tempfile.mkdtemp(prefix='catalog-fetch-')
        try:
            for n, pin in todo:
                e = dict(es[n], **pin) if pin else es[n]   # a pin: the entry's id and author key, its own file
                z, why = download(n, e, work)
                if why:
                    p.append(why.replace(f'catalog/{n}.json', f'{a.list}: {n}') if pin else why)
                else:
                    if pin:
                        print(f'ok    {n} {e["version"]}: pinned by {a.list}, not the catalogue ({es[n]["version"]})')
                    shutil.copyfile(z, os.path.join(a.dir, f'{n}-{e["version"]}.zip'))
        finally:
            shutil.rmtree(work, ignore_errors=True)
    for x in p:
        print('FAIL  ' + x)
    if p:
        sys.exit(1)


# ---- wiki


def md(s):
    """text for a Markdown table cell or line: no markup, links or HTML from an entry"""
    return re.sub(r'([\\`*_{}\[\]<>()#+!|~])', r'\\\1', str(s))


def cars(system):
    """mod.json "system" in words"""
    if not system:
        return 'any car HMG-API supports'
    out = []
    for s in system if isinstance(system, list) else [system]:
        bits = []
        for k in ('model', 'region', 'firmware', 'platform'):
            v = s.get(k)
            if v:
                bits.append((', '.join(map(str, v)) if isinstance(v, list) else str(v)) + (' head units' if k == 'platform' else ''))
        if s.get('features'):
            bits.append('needs ' + ', '.join(s['features']))
        out.append(' · '.join(bits))
    return '; '.join(out)


def cmd_index(a):
    """catalog/index.json: every entry in one file, so a head unit fetches the catalogue in one request
    (without it, HMG-API asks GitHub's API for the folder's listing, then each entry)"""
    es = entries()
    p = check_all(es, load(AUTHORS), index=False)
    if p:
        die('\n'.join(p))
    if a.prerelease:   # not catalog/index.json: once the repo has one, head units read it instead of the listing
        write_pre_index()
        print(f'catalog/prerelease/index.json: {len(pre_entries())} pre-releases')
        return
    out = a.out or INDEX
    save(out, index_of(es))
    print(f'{os.path.relpath(out, REPO) if out.startswith(REPO) else out}: {len(es)} mods')
    if not a.out:   # the pre-releases' index, which head units need: always written
        write_pre_index()
        if pre_entries():
            print(f'catalog/prerelease/index.json: {len(pre_entries())} pre-releases')


def cmd_wiki(a):
    es, au = entries(), load(AUTHORS).get('authors', {})
    L = ['# Community mods', '',
         'Mods by HMG-API\'s community, each from its author\'s own repository and releases.',
         'Every download here was checked when it was added: its SHA-256, and that it is',
         'signed by the author key shown. Install them as in',
         '[Installing and removing mods](Installing-and-removing-mods).', '',
         'A mod\'s code runs inside the head unit\'s apps. Being listed means the package is',
         'whole and signed by its author, not that HMG-API reviewed or tested it on your car:',
         'check its repository and the cars it lists.', '',
         'Author keys listed here install without the unknown-author warning once your',
         'HMG-API release carries them (the list ships with each release).', '']
    if not es:
        L += ['No mods yet.', '']
    for n, e in sorted(es.items(), key=lambda kv: kv[1].get('name', kv[0]).lower()):
        L += [f'## {md(e["name"])}', '', md(e.get('description', '')), '',
              '| | |', '|---|---|',
              f'| By | {md(", ".join(e.get("authors", [])))} |',
              f'| Version | {md(e["version"])} |',
              f'| Cars | {md(cars(e.get("system")))} |']
        if e.get('hmgapi'):
            L.append(f'| HMG-API | {md(e["hmgapi"])} |')
        if e.get('license'):
            L.append(f'| License | {md(e["license"])} |')
        L += [f'| Repository | <{e["repo"]}> |',
              f'| Download | [{md(e["id"])}-{md(e["version"])}.zip](<{e["download"]}>) |',
              f'| SHA-256 | `{e["sha256"]}` |',
              f'| Author key | `{e["uuid"]}` |', '']
    pes = {n: e for n, e in pre_entries().items() if n not in es or not stale(e, es[n])}
    if pes:
        L += ['## Pre-releases', '',
              'Betas and other pre-releases, for owners happy to report problems. HMG-API 2.0.0-beta.2 and newer show them in',
              'Get mods with Settings > Updates > Show pre-releases on. Each one\'s release notes say how to go back.', '',
              '| Mod | Version | Cars | Repository | Download | SHA-256 |', '|---|---|---|---|---|---|']
        for n, e in sorted(pes.items(), key=lambda kv: kv[1].get('name', kv[0]).lower()):
            L.append(f'| {md(e.get("name", n))} | {md(e["version"])} | {md(cars(e.get("system")))} | <{e["repo"]}> '
                     f'| [{md(e["id"])}-{md(e["version"])}.zip](<{e["download"]}>) '
                     f'| `{e["sha256"]}` |')
        L.append('')
    L += ['## Adding your mod', '',
          'See [Making mods](Making-mods#listing-your-mod): one pull request adds your mod',
          'here and your author key to the trusted list.', '']
    with open(a.out, 'w') as f:
        f.write('\n'.join(L))
    print(f'{a.out}: {len(es)} mods')


# ---- updates (the Catalogue updates workflow: a version bump pull request for each newer release)


def satisfies(v, r):
    """version v is in range r, as hmgapi.engine.Version.satisfies reads it"""
    def full(x):
        x = x[1:] if x[:1] == 'v' else x
        m = re.match(r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?(.*)$', x)
        return f'{m[1]}.{m[2] or 0}.{m[3] or 0}{m[4]}' if m else x
    r = (r or '').strip()
    if r in ('', '*'):
        return True
    v = full(v)
    have = vkey(v)
    for c in r.split():
        op = c[:2] if c[:2] in ('>=', '<=') else c[:1] if c[:1] in ('<', '>', '=', '^', '~') else ''
        w = full(c[len(op):])
        want = vkey(w)
        cmp = (have > want) - (have < want)
        hn, wn = [int(x) for x in v.split('.')[:2]], [int(re.match(r'\d+', x)[0]) for x in w.split('.')[:2]]
        ok = {'>=': cmp >= 0, '<=': cmp <= 0, '>': cmp > 0, '<': cmp < 0, '=': cmp == 0, '': cmp == 0}.get(op)
        if ok is None:   # ^ and ~: at least want, and the same major (^; minor too under 1.0) or major.minor (~)
            same = (hn[0] == 0 and hn[1] == wn[1]) if op == '^' and wn[0] == 0 else hn[0] == wn[0]
            ok = cmp >= 0 and same and (op == '^' or hn[1] == wn[1])
        if not ok:
            return False
    return True


def github_json(url):
    h = {'User-Agent': 'HMG-API catalog updates', 'Accept': 'application/vnd.github+json'}
    token = os.environ.get('GH_TOKEN') or os.environ.get('GITHUB_TOKEN')
    if token:
        h['Authorization'] = 'Bearer ' + token
    with urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=60) as r:
        return json.load(r)


def newer_release(n, e, withdrawn):
    """the newest final release of entry e's repo that is newer than e and not withdrawn:
    ((version, zip url), None), (None, None) when there is none, or (None, why)"""
    m = re.match(r'^https://github\.com/([A-Za-z0-9._-]+)/([A-Za-z0-9._-]+?)(?:\.git)?/?$', str(e.get('repo', '')))
    if not m:
        return None, f'{n}: its repo {e.get("repo")} isn\'t a GitHub repository'
    try:
        rels = github_json(f'https://api.github.com/repos/{m[1]}/{m[2]}/releases?per_page=20')
    except Exception as x:
        return None, f'{n}: {m[1]}/{m[2]}\'s releases: {x}'
    best = None
    for rel in rels if isinstance(rels, list) else []:
        if not isinstance(rel, dict) or rel.get('draft') or rel.get('prerelease'):
            continue
        v = str(rel.get('tag_name', ''))
        v = v[1:] if v[:1] == 'v' else v
        if not FINAL.match(v) or vkey(v) <= vkey(e['version']):
            continue
        if any(isinstance(w, dict) and w.get('id') == n and satisfies(v, str(w.get('versions', ''))) for w in withdrawn):
            continue
        if best is None or vkey(v) > vkey(best[0]):
            best = (v, rel)
    if best is None:
        return None, None
    v, rel = best
    assets = {str(x.get('name')): x.get('browser_download_url') for x in rel.get('assets') or [] if isinstance(x, dict)}
    old = str(e.get('download', '')).rsplit('/', 1)[-1]
    names = list(dict.fromkeys(([old.replace(e['version'], v)] if e['version'] in old else []) + [f'{n}-{v}.zip', f'{n}-v{v}.zip']))
    for x in names:
        if assets.get(x):
            return (v, assets[x]), None
    return None, f'{n} {v}: the release has no zip named {" or ".join(names)}'


def cmd_updates(a):
    w = load(WITHDRAWN) if os.path.exists(WITHDRAWN) else {}
    w = (w.get('withdrawn') if isinstance(w, dict) else w) or []
    es = entries()
    if a.apply and a.apply not in es:
        die(f'{a.apply}: not in the catalogue')
    for n in [a.apply] if a.apply else sorted(es):
        got, why = newer_release(n, es[n], w)
        if why:
            print('skip  ' + why, file=sys.stderr)
        if not got:
            if a.apply:
                die(f'{n}: no newer release to write')
            continue
        v, url = got
        if not a.apply:
            print(f'{n} {es[n]["version"]} {v} {url}')
            continue
        if not HTTPS.match(url) or host(url) not in GITHUB:
            die(f'{n} {v}: {url} isn\'t a GitHub download')
        work = tempfile.mkdtemp(prefix='catalog-update-')
        try:
            z = os.path.join(work, f'{n}-{v}.zip')
            fetch(url, z)
            cmd_add(argparse.Namespace(zip=z, download=url, repo=es[n]['repo'], prerelease=False))
        finally:
            shutil.rmtree(work, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    s = sub.add_parser('add')
    s.add_argument('zip')
    s.add_argument('--download', required=True, help='https link to this exact zip (e.g. a GitHub release asset)')
    s.add_argument('--repo', help='https link to the mod\'s source (default: mod.json "repo")')
    s.add_argument('--prerelease', action='store_true', help='a pre-release, into catalog/prerelease/ (docs/releasing.md)')
    s = sub.add_parser('check')
    s.add_argument('--download', action='store_true')
    s.add_argument('--base')
    s = sub.add_parser('bump')
    s.add_argument('--base', required=True)
    s.add_argument('--head', required=True)
    s = sub.add_parser('fetch')
    s.add_argument('dir')
    s.add_argument('ids', nargs='*')
    s.add_argument('--list', help='the ids (and pre-release pins) from this file')
    s = sub.add_parser('updates')
    s.add_argument('--apply', metavar='ID', help='write this entry from its newer release (as add does)')
    s = sub.add_parser('wiki')
    s.add_argument('out')
    s = sub.add_parser('index')
    s.add_argument('out', nargs='?')
    s.add_argument('--prerelease', action='store_true', help='only catalog/prerelease/index.json')
    a = ap.parse_args()
    if a.cmd == 'add' and not HTTPS.match(a.download):
        die('--download is an https:// link')
    if a.cmd == 'add' and host(a.download) not in GITHUB:
        die(f'--download is on {host(a.download)}: the head unit only downloads from GitHub ({", ".join(sorted(GITHUB))})')
    if a.cmd == 'add' and a.repo and not HTTPS.match(a.repo):
        die('--repo is an https:// link')
    {'add': cmd_add, 'check': cmd_check, 'bump': cmd_bump, 'fetch': cmd_fetch, 'wiki': cmd_wiki, 'index': cmd_index, 'updates': cmd_updates}[a.cmd](a)
    if _engine and _engine != os.environ.get('HMGAPI_ENGINE_CLASSES'):   # ours, not the caller's
        shutil.rmtree(_engine, ignore_errors=True)


if __name__ == '__main__':
    main()
