#!/bin/sh
# Test of tools/catalog.py (the community mod catalogue) in a throwaway git repo:
# add, check (fields, author keys, --base rules), fetch and the wiki page. No network:
# CI's catalogue job runs `check --download` on the real links.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
R=$T/repo
mkdir -p $R/tools $R/maps $R/core/runtime/java/hmgapi
cp tools/catalog.py tools/catalog-handover.java $R/tools/
cp -r core/runtime/java/hmgapi/engine $R/core/runtime/java/hmgapi/
printf '{"about": "test", "authors": {}}\n' > $R/maps/authors.json
C() { set +e; out=$(HMGAPI_ENGINE_CLASSES=$CP python3 $R/tools/catalog.py "$@" 2>&1); rc=$?; set -e; }   # $CP: the engine, compiled below
G() { git -C $R "$@"; }
G init -q && G -c user.name=t -c user.email=t@t commit -qm base --allow-empty && G add -A && G -c user.name=t -c user.email=t@t commit -qm tools

CP=$T/engine; mkdir -p $CP
sh tools/engine-classes.sh $CP 2>/dev/null
S() { java -cp $CP hmgapi.engine.Signing "$@"; }
S keygen $T/a.key >/dev/null; UA=$(S uuid $T/a.key)
S keygen $T/b.key >/dev/null; UB=$(S uuid $T/b.key)
# pkg <dir name> <version> <key> <zip>: mods/examples/hello as <version>, signed
pkg() {
    rm -rf $T/$1; cp -r mods/examples/hello $T/$1
    python3 - $T/$1/mod.json $2 <<'P'
import json, os, sys
m = json.load(open(sys.argv[1])); m['version'] = sys.argv[2]; m['authors'] = ['Test Author']; m['repo'] = 'https://github.com/example/hello'
if os.environ.get('DESC'): m['description'] = os.environ['DESC']
json.dump(m, open(sys.argv[1], 'w'))
P
    S sign $T/$1 $3 >/dev/null
    (cd $T/$1 && rm -f $4 && zip -qr $4 .)
}
DL=https://github.com/example/hello/releases/hello.zip
J() { python3 -c "import json,sys; f=sys.argv[1]; d=json.load(open(f)); exec(sys.argv[2]); json.dump(d,open(f,'w'))" "$@"; }

pkg h1 1.0.0 $T/a.key $T/h1.zip
C add $T/h1.zip --download $DL; check "add" 0 $rc; has "says what" "hello 1.0.0, author key $UA (added to maps/authors.json as Test Author)" "$out"
check "entry's sha256" "$(sha256sum $T/h1.zip | cut -d' ' -f1)" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["sha256"])' $R/catalog/hello.json)"
check "repo from mod.json" "https://github.com/example/hello" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["repo"])' $R/catalog/hello.json)"
has "author listed" "\"$UA\"" "$(cat $R/maps/authors.json)"
C check --base HEAD; check "check a new entry" 0 $rc
G add -A && G -c user.name=t -c user.email=t@t commit -qm hello

# fetch (what the release bundles): downloads served from $T/dl by file name, no network
F() { set +e; out=$(python3 - "$T/dl" $R/tools/catalog.py "$@" 2>&1 <<'P'
import io, os, runpy, sys, urllib.request
dl = sys.argv[1]
urllib.request.urlopen = lambda req, timeout=None: open(os.path.join(dl, req.full_url.rsplit('/', 1)[1]), 'rb')
sys.argv = sys.argv[2:]
runpy.run_path(sys.argv[0], run_name='__main__')
P
); rc=$?; set -e; }
mkdir -p $T/dl && cp $T/h1.zip $T/dl/hello.zip
F fetch $T/pk hello; check "fetch" 0 $rc; has "says it checked" "hello 1.0.0: downloaded, SHA-256 and signature match" "$out"
check "... the same bytes, named <id>-<version>.zip" "$(sha256sum < $T/h1.zip)" "$(sha256sum < $T/pk/hello-1.0.0.zip)"
F fetch $T/pk2 nothere; check "fetch: an id not in the catalogue refused" 1 $rc; has "says why" "nothere: not in the catalogue" "$out"
pkg h3 1.0.0 $T/a.key $T/dl/hello.zip
F fetch $T/pk3 hello; check "fetch: other bytes than the entry's refused" 1 $rc; has "says why" "the download's SHA-256 is" "$out"
check "... nothing kept" "" "$(ls $T/pk3 2>/dev/null)"
pkg h4 1.0.0 $T/b.key $T/h4.zip; cp $T/h4.zip $T/dl/hello.zip
J $R/catalog/hello.json "d['sha256']='$(sha256sum $T/h4.zip | cut -d' ' -f1)'"
F fetch $T/pk4 hello; check "fetch: signed by another key than the entry's refused" 1 $rc
G checkout -q -- .
cp $T/h1.zip $T/dl/hello.zip

# fetch --list <file>: ids, and a HMG-API pre-release's pins of mod pre-releases (messages name the file)
PB=https://github.com/example/hello/releases/download/v1.1.0-beta.1
pkg hp 1.1.0-beta.1 $T/a.key $T/dl/hello-1.1.0-beta.1.zip
SP=$(sha256sum $T/dl/hello-1.1.0-beta.1.zip | cut -d' ' -f1)
L() { printf '# test\n%s\n' "$@" > $T/list.txt; }
core() { python3 -c "import re,sys; f=sys.argv[1]; s=open(f).read(); open(f,'w').write(re.sub(r'HMGAPI_VERSION = \"[^\"]*\"', 'HMGAPI_VERSION = \"%s\"' % sys.argv[2], s))" $R/core/runtime/java/hmgapi/engine/Engine.java "$1"; }   # not sed -i (BSD's differs)
L hello; F fetch $T/pl1 --list $T/list.txt; check "fetch --list: ids" 0 $rc
check "... the entry's download" "$(sha256sum < $T/h1.zip)" "$(sha256sum < $T/pl1/hello-1.0.0.zip)"
F fetch $T/pl1 hello --list $T/list.txt; check "fetch: ids and --list together refused" 1 $rc
core 1.0.2
L "hello 1.1.0-beta.1 $PB/hello-1.1.0-beta.1.zip $SP"
F fetch $T/pl2 --list $T/list.txt; check "pin: refused for a final HMG-API" 1 $rc; has "says why" "HMG-API 1.0.2 is a final release" "$out"
core 1.1.0-beta.1
F fetch $T/pl3 --list $T/list.txt; check "pin: a HMG-API pre-release takes the mod pre-release" 0 $rc
has "says it's pinned outside the catalogue" "hello 1.1.0-beta.1: pinned by $T/list.txt, not the catalogue (1.0.0)" "$out"
check "... the pinned bytes, named <id>-<version>.zip" "$(sha256sum < $T/dl/hello-1.1.0-beta.1.zip)" "$(sha256sum < $T/pl3/hello-1.1.0-beta.1.zip)"
check "... the catalogue unchanged" "" "$(G status --porcelain catalog)"
L "hello 1.1.0 $PB/hello-1.1.0-beta.1.zip $SP"
F fetch $T/pl4 --list $T/list.txt; check "pin: a final version refused" 1 $rc; has "says why" "a pin outside the catalogue is for a pre-release" "$out"
L "hello 1.0.0-beta.1 $PB/hello-1.1.0-beta.1.zip $SP"
F fetch $T/pl4 --list $T/list.txt; check "pin: not newer than the entry refused" 1 $rc; has "says why" "not newer than the catalogue's 1.0.0" "$out"
L "hello 1.1.0-beta.1 https://github.com/example/hello-fork/releases/download/v1/hello-1.1.0-beta.1.zip $SP"
F fetch $T/pl4 --list $T/list.txt; check "pin: a download outside the entry's repo releases refused" 1 $rc; has "says why" "a release of the mod's own repo" "$out"
L "hello 1.1.0-beta.1 $PB/hello-1.1.0-beta.1.zip $(sha256sum < $T/h1.zip | cut -d' ' -f1)"
F fetch $T/pl4 --list $T/list.txt; check "pin: other bytes than the pin's refused" 1 $rc; has "says why" "$T/list.txt: hello: the download's SHA-256 is" "$out"
L "hello 1.1.0-beta.2 $PB/hello-1.1.0-beta.1.zip $SP"
F fetch $T/pl4 --list $T/list.txt; check "pin: a zip of another version refused" 1 $rc; has "says why" "the download is hello 1.1.0-beta.1" "$out"
pkg hq 1.1.0-beta.1 $T/b.key $T/dl/hello-1.1.0-beta.1.zip
L "hello 1.1.0-beta.1 $PB/hello-1.1.0-beta.1.zip $(sha256sum < $T/dl/hello-1.1.0-beta.1.zip | cut -d' ' -f1)"
F fetch $T/pl4 --list $T/list.txt; check "pin: signed by another key than the entry's refused" 1 $rc
L "nothere 1.1.0-beta.1 $PB/hello-1.1.0-beta.1.zip $SP"
F fetch $T/pl4 --list $T/list.txt; check "pin: an id not in the catalogue refused" 1 $rc; has "says why" "nothere: not in the catalogue" "$out"
L "hello 1.1.0-beta.1 $PB/hello-1.1.0-beta.1.zip"
F fetch $T/pl4 --list $T/list.txt; check "pin: a line of another shape refused" 1 $rc; has "says why" 'wanted "<id>" or "<id> <version> <url> <sha256>"' "$out"
check "... nothing kept" "" "$(ls $T/pl4 2>/dev/null)"
G checkout -q -- .

pkg h2 1.1.0 $T/a.key $T/h2.zip
C add $T/h2.zip --download $DL --repo https://github.com/example/hello/sub; check "update" 0 $rc
check "author's repo not repeated under its root" 1 "$(grep -c github.com/example $R/maps/authors.json)"
C check --base HEAD; check "check an update" 0 $rc
G checkout -q -- .

pkg hb 1.2.0 $T/b.key $T/hb.zip
C add $T/hb.zip --download $DL; check "another key refused" 1 $rc; has "says why" "Only the same key updates a mod" "$out"
pkg h0 0.9.0 $T/a.key $T/h0.zip
C add $T/h0.zip --download $DL; check "older version refused" 1 $rc
pkg hp 1.2.0-rc.1 $T/a.key $T/hp.zip
C add $T/hp.zip --download $DL; check "a pre-release refused (finals only)" 1 $rc; has "says why" "a pre-release goes in with --prerelease" "$out"
C add $T/h1.zip --download http://example.org/x.zip; check "plain http refused" 1 $rc
echo x > $T/h1/extra.txt; (cd $T/h1 && zip -qr $T/bad.zip .)
C add $T/bad.zip --download $DL; check "unsigned package refused" 1 $rc; has "says why" "file not in the manifest: extra.txt" "$out"
python3 -c "import zipfile; z = zipfile.ZipFile('$T/evil.zip', 'w'); z.writestr('../x', 'x'); z.close()"
C add $T/evil.zip --download $DL; check "path out of the folder refused" 1 $rc; has "says why" "refused entry '../x'" "$out"

# hand edits a pull request could make
J $R/catalog/hello.json "d['uuid']='$UB'"
C check; check "key not listed refused" 1 $rc; has "says why" "author key $UB isn't in maps/authors.json" "$out"
J $R/maps/authors.json "d['authors']['$UB']={'name':'B'}"
C check; check "listed: fields fine" 0 $rc
C check --base HEAD; check "key change refused (base)" 1 $rc; has "says why" "the author key changed" "$out"
G checkout -q -- .
J $R/catalog/hello.json "d['version']='0.1.0'"
C check --base HEAD; check "version back refused (base)" 1 $rc
G checkout -q -- .
J $R/catalog/hello.json "d['version']='1.1.0-beta.1'"
C check; check "a pre-release entry refused" 1 $rc; has "says why" "is a pre-release: it goes in catalog/prerelease/" "$out"
G checkout -q -- .
J $R/maps/authors.json "d['authors']['$UA']['name']='Someone else'"
C check --base HEAD; check "someone else's author entry refused (base)" 1 $rc; has "says why" "$UA changed, but no catalogue entry" "$out"
G checkout -q -- .
J $R/catalog/hello.json "d['extra']=1; d['repo']='javascript:alert(1)'; d['description']='a\nb'"
C check; check "bad fields refused" 1 $rc; has "unknown field" 'unknown field "extra"' "$out"; has "repo https" '"repo" isn'"'"'t an https:// link' "$out"; has "one line" '"description" is one line' "$out"
G checkout -q -- .
cp $R/catalog/hello.json $R/catalog/other.json
C check; check "file name is the id" 1 $rc
rm $R/catalog/other.json

# what the head unit couldn't use: a download off GitHub (Http only goes there), a range it can't read
C add $T/h1.zip --download https://example.org/hello/releases/hello.zip; check "add: a download off GitHub refused" 1 $rc
has "says why" "the head unit only downloads from GitHub" "$out"
J $R/catalog/hello.json "d['download']='https://example.org/hello.zip'"
C check; check "check: a download off GitHub refused" 1 $rc; has "says why" '"download" is on example.org' "$out"
G checkout -q -- .
J $R/catalog/hello.json "d['requires']=['lib ^x.y', {'id': 'other', 'version': '>=1 <two'}, 'Bad Id']"
C check; check "check: unreadable requires refused" 1 $rc
has "... a bad range" '"requires": "^x.y" isn'"'"'t a version range (^x.y)' "$out"
has "... in the object form too" '">=1 <two" isn'"'"'t a version range (<two)' "$out"
has "... a bad id" "'Bad' isn't a mod id" "$out"
J $R/catalog/hello.json "d['requires']=['lib ^1.2', 'other >=1.0.0 <2', {'id': 'x', 'version': '~1.1.0-rc.1'}, 'plain']; d['conflicts']=['z *']; d['hmgapi']='>=1.1.0-rc.1'"
C check; check "check: readable ranges" 0 $rc
J $R/catalog/hello.json "d['hmgapi']='newest'"
C check; check "check: an unreadable hmgapi range refused" 1 $rc; has "says why" '"hmgapi": "newest" isn'"'"'t a version range' "$out"
G checkout -q -- .
# "replaces": the mods it takes over from (ids or "id range", as requires), never itself
J $R/catalog/hello.json "d['replaces']=['old-hello <2.0.0', {'id': 'older-hello'}]"
C check; check "check: replaces read as requires" 0 $rc
J $R/catalog/hello.json "d['replaces']=['hello']"
C check; check "check: a mod replacing itself refused" 1 $rc; has "says why" '"replaces" names the mod itself' "$out"
J $R/catalog/hello.json "d['replaces']=['Old ^x']"
C check; check "check: an unreadable replaces refused" 1 $rc; has "says why" "'Old' isn't a mod id" "$out"
J $R/catalog/hello.json "d['replaces']='old-hello'"
C check; check "check: replaces not a list refused" 1 $rc
G checkout -q -- .

# "wifi": {"hotspot": true} copied, so the head unit judges "system" as the install will
python3 - $T/h1/mod.json <<'P'
import json, sys
m = json.load(open(sys.argv[1])); m['wifi'] = {'hotspot': True}; json.dump(m, open(sys.argv[1], 'w'))
P
rm -f $T/h1/extra.txt; S sign $T/h1 $T/a.key >/dev/null; (cd $T/h1 && rm -f $T/hw.zip && zip -qr $T/hw.zip .)
C add $T/hw.zip --download $DL; check "add: a hotspot mod" 0 $rc
check "... its wifi.hotspot in the entry" "{'hotspot': True}" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wifi"))' $R/catalog/hello.json)"
J $R/catalog/hello.json "d['wifi']={'hotspot': 'yes'}"
C check; check "check: another wifi shape refused" 1 $rc
G checkout -q -- .
# "projection" only: the hotspot comes with it, so the entry says hotspot too
python3 - $T/h1/mod.json <<'P'
import json, sys
m = json.load(open(sys.argv[1])); m['wifi'] = {'projection': True}; json.dump(m, open(sys.argv[1], 'w'))
P
S sign $T/h1 $T/a.key >/dev/null; (cd $T/h1 && rm -f $T/hw.zip && zip -qr $T/hw.zip .)
C add $T/hw.zip --download $DL; check "add: a projection-only mod" 0 $rc
check "... the hotspot in the entry (it comes with the projection AP)" "{'hotspot': True}" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wifi"))' $R/catalog/hello.json)"
G checkout -q -- .

# index.json, once the repo keeps one: add writes it again, check refuses a stale one
C index; check "index" 0 $rc
G add -A && G -c user.name=t -c user.email=t@t commit -qm index
C check; check "check: the index is the entries" 0 $rc
J $R/catalog/hello.json "d['description']='changed'"
C check; check "check: an index that isn't the entries refused" 1 $rc; has "says why" "catalog/index.json isn't the entries" "$out"
G checkout -q -- .
C add $T/h2.zip --download $DL; check "add with an index" 0 $rc; has "... written again" "catalog/index.json: written again" "$out"
check "... it has the new version" 1.1.0 "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["mods"][0]["version"])' $R/catalog/index.json)"
C check; check "... and check passes" 0 $rc
G checkout -q -- .
G rm -q catalog/index.json && G -c user.name=t -c user.email=t@t commit -qm "no index"

# bump (the auto-merge workflow): head against base, downloads served from $T/dl
BD=https://github.com/example/hello/releases/download/v1.1.0/hello.zip
B() { G -c user.name=t -c user.email=t@t commit -qam "$1"; F bump --base main --head HEAD; }
G branch -q -M main
bump_entry() {   # <zip> [python edit]: the entry pointing at that zip as $BD
    cp $1 $T/dl/hello.zip
    J $R/catalog/hello.json "d['version']='1.1.0'; d['download']='$BD'; d['sha256']='$(sha256sum $1 | cut -d' ' -f1)'; $2"
}
G checkout -qb pr1; bump_entry $T/h2.zip
B bump; check "bump: a version bump" 0 $rc; has "says what" "hello 1.0.0 to 1.1.0: a version bump by the same author key ($UA)" "$out"
G checkout -q main; G checkout -qb pr2; bump_entry $T/h2.zip "d['description']=d['description']"
J $R/catalog/hello.json "d['name']='Hi'"
B name; check "bump: another field changed refused" 1 $rc; has "says why" "changes name" "$out"
G checkout -q main; G checkout -qb pr3; bump_entry $T/h2.zip "d['description']='Something else'"
B desc; check "bump: a description not the package's refused" 1 $rc; has "says why" "the description isn't the zip's" "$out"
G checkout -q main; G checkout -qb pr4; DESC='Says hi, louder' pkg hd 1.1.0 $T/a.key $T/hd.zip; bump_entry $T/hd.zip "d['description']='Says hi, louder'"
B desc-ok; check "bump: the package's description" 0 $rc
G checkout -q main; G checkout -qb pr5; bump_entry $T/h2.zip "d['download']='https://github.com/example/fork/releases/download/v1.1.0/hello.zip'"
B fork; check "bump: a download outside the repo's releases refused" 1 $rc; has "says why" "a release of the mod's own repo" "$out"
G checkout -q main; G checkout -qb pr6; pkg hb2 1.1.0 $T/b.key $T/hb2.zip; bump_entry $T/hb2.zip
B otherkey; check "bump: signed by another key refused" 1 $rc
G checkout -q main; G checkout -qb pr7; bump_entry $T/h2.zip; echo x > $R/extra.txt; G add extra.txt
B twofiles; check "bump: other files changed refused" 1 $rc; has "says why" "changes 2 files" "$out"
G checkout -q main; G checkout -qb pr8; bump_entry $T/h2.zip "d['uuid']='$UB'"
B key; check "bump: an author key change refused" 1 $rc; has "says why" "changes uuid" "$out"
G checkout -q main; G checkout -qb pr9; cp $R/catalog/hello.json $R/catalog/hi.json; J $R/catalog/hi.json "d['id']='hi'"; G add catalog/hi.json
B new; check "bump: a new entry refused" 1 $rc; has "says why" "a new or removed entry" "$out"
G checkout -q main; G checkout -qb pr10; J $R/catalog/hello.json "d['description']='x'"
B onlydesc; check "bump: no new release refused" 1 $rc; has "says why" "not a new release" "$out"
G checkout -q main; cp $T/h1.zip $T/dl/hello.zip

J $R/catalog/hello.json "d['description']='Says <b>hi</b> [x](https://evil)'"
C wiki $T/page.md; check "wiki" 0 $rc
P=$(cat $T/page.md)
has "page names the mod" "## Hello" "$P"
has "page escapes text" 'Says \<b\>hi\</b\> \[x\]\(https://evil\)' "$P"
has "page links the download" "(<$DL>)" "$P"
has "page shows the key" "\`$UA\`" "$P"

# catalog/withdrawn.json: not an entry; its form checked
echo '{"withdrawn": [{"id": "hello", "versions": ">=1.0.0", "why": "breaks things"}]}' > $R/catalog/withdrawn.json
C check
check "withdrawn.json: not taken for an entry, and fine" 0 $rc
echo '{"withdrawn": [{"id": "hello"}, {"id": "Bad"}, {"id": "x", "why": "y", "versions": ">>1"}]}' > $R/catalog/withdrawn.json
C check
has "withdrawn.json: a why is needed" 'hello: say "why"' "$out"
has "... an id" 'entry 2 has no mod "id"' "$out"
has "... a readable range" 'x: "versions"' "$out"
rm $R/catalog/withdrawn.json

# updates (the Catalogue updates workflow): GitHub's releases API from $T/api, downloads from $T/dl
G checkout -q -- .
U() { set +e; out=$(python3 - "$T" $R/tools/catalog.py "$@" 2>&1 <<'P'
import os, runpy, sys, urllib.request
t = sys.argv[1]
def get(req, timeout=None):
    u = req.full_url
    if u.startswith('https://api.github.com/repos/'):
        p = u.split('?')[0].split('/')
        return open(os.path.join(t, 'api', p[4] + '_' + p[5] + '.json'), 'rb')
    return open(os.path.join(t, 'dl', u.rsplit('/', 1)[1]), 'rb')
urllib.request.urlopen = get
sys.argv = sys.argv[2:]
runpy.run_path(sys.argv[0], run_name='__main__')
P
); rc=$?; set -e; }
UD=https://github.com/example/hello/releases/download/v1.1.0/hello-1.1.0.zip
rels() {   # <asset name for v1.1.0>: the repo's releases, newest first (a pre-release, 1.1.0, 1.0.0)
    mkdir -p $T/api; cat > $T/api/example_hello.json <<J
[{"tag_name": "v1.2.0-rc.1", "prerelease": true, "assets": [{"name": "hello-1.2.0-rc.1.zip", "browser_download_url": "https://github.com/example/hello/releases/download/v1.2.0-rc.1/hello-1.2.0-rc.1.zip"}]},
 {"tag_name": "v1.1.0", "prerelease": false, "assets": [{"name": "$1", "browser_download_url": "https://github.com/example/hello/releases/download/v1.1.0/$1"}]},
 {"tag_name": "v1.0.0", "prerelease": false, "assets": []}]
J
}
rels hello-1.1.0.zip
U updates; check "updates" 0 $rc; check "... the newer final release, not the pre-release" "hello 1.0.0 1.1.0 $UD" "$out"
echo '{"withdrawn": [{"id": "hello", "versions": ">=1.1.0 <1.2.0", "why": "breaks things"}]}' > $R/catalog/withdrawn.json
U updates; check "updates: a withdrawn version skipped" "" "$out"
rm $R/catalog/withdrawn.json
J $T/api/example_hello.json "d[1]['tag_name']='V1.1.0'"
U updates; check "updates: a release tagged V1.1.0" "hello 1.0.0 1.1.0 $UD" "$out"
rels other.zip
U updates; check "updates: no zip of the mod in the release" 0 $rc; has "... says so" "hello 1.1.0: the release has no zip named hello-1.1.0.zip or hello-v1.1.0.zip" "$out"
rels hello-1.1.0.zip
G checkout -qb up1; cp $T/h2.zip $T/dl/hello-1.1.0.zip
U updates --apply hello; check "updates --apply" 0 $rc
check "... the entry is the release" "1.1.0 $UD $(sha256sum $T/h2.zip | cut -d' ' -f1)" "$(python3 -c 'import json,sys; e=json.load(open(sys.argv[1])); print(e["version"], e["download"], e["sha256"])' $R/catalog/hello.json)"
B update; check "... and is a version bump (the auto-merge takes it)" 0 $rc
G checkout -q main; cp $T/hb2.zip $T/dl/hello-1.1.0.zip
U updates --apply hello; check "updates --apply: a zip by another key refused" 1 $rc; has "... says why" "signed with $UB" "$out"
G checkout -q -- .
echo '[{"tag_name": "v1.0.0", "assets": []}]' > $T/api/example_hello.json
U updates --apply hello; check "updates --apply: nothing newer" 1 $rc; has "... says so" "hello: no newer release to write" "$out"
python3 - $R/tools/catalog.py <<'P' && echo "ok    updates: version ranges as the engine reads them" || { echo "FAIL  updates: version ranges"; fail=1; }
import runpy, sys
s = runpy.run_path(sys.argv[1])['satisfies']
for v, r, want in [('1.1.0', '^1.0.0', True), ('2.0.0', '^1.0.0', False), ('0.3.1', '^0.3', True), ('0.4.0', '^0.3', False),
                   ('1.2.5', '~1.2.0', True), ('1.3.0', '~1.2.0', False), ('1.1.0', '>=1.0.0 <1.1.0', False),
                   ('1.0.5', '>=1.0.0 <1.1.0', True), ('1.1.0', '1.1.0', True), ('1.1.1', '=1.1.0', False), ('1.1.0', '*', True),
                   ('1.1.0', 'v1.1', True), ('1.0.9', '>1.0', True), ('1.0.0', '<=1', True)]:
    assert s(v, r) == want, (v, r, want)
P

# a new author key the old one hands over to (key-handover.json). HMG-API 2.0's Signing handover makes the
# file; here the test writes the same: HO <mod folder> <old key> <new key .pub> [<replaced id>]
cat > $T/Handover.java <<'P'
import java.nio.file.*; import java.security.*; import java.security.spec.*; import java.util.*;
class Handover {
    static byte[] key(String f) throws Exception { return Base64.getDecoder().decode(Files.readString(Path.of(f)).trim()); }
    public static void main(String[] a) throws Exception {   // <mod id> <old key> <its .pub> <new .pub>
        String from = hmgapi.engine.Signing.uuid(key(a[2])), to = hmgapi.engine.Signing.uuid(key(a[3]));
        Signature s = Signature.getInstance("SHA256withECDSA");
        s.initSign(KeyFactory.getInstance("EC").generatePrivate(new PKCS8EncodedKeySpec(key(a[1]))));
        s.update(("HMG-API key handover\nid " + a[0] + "\nfrom " + from + "\nto " + to + "\n").getBytes("UTF-8"));
        Base64.Encoder b = Base64.getEncoder();
        System.out.println("{\"format\": 1, \"steps\": [{\"id\": \"" + a[0] + "\", \"from\": \"" + from + "\", \"from_key\": \"" + b.encodeToString(key(a[2]))
                + "\", \"to\": \"" + to + "\", \"signature\": \"" + b.encodeToString(s.sign()) + "\"}]}");
    }
}
P
HO() { java -cp $CP $T/Handover.java ${4:-hello} $2 $2.pub $3 > $1/key-handover.json; }
G checkout -q main 2>/dev/null; G checkout -q -- .
S keygen $T/n.key > /dev/null; UN=$(S uuid $T/n.key)
HD=https://github.com/example/hello/releases/download/v1.2.0/hello-1.2.0.zip
pkgn() {   # pkgn <version> <handover: yes|no> <zip>: hello signed with the new key
    rm -rf $T/hn; cp -r mods/examples/hello $T/hn; rm -rf $T/hn/META-HMGAPI
    python3 - $T/hn/mod.json $1 <<'P'
import json, sys
m = json.load(open(sys.argv[1])); m['version'] = sys.argv[2]; m['authors'] = ['Test Author']; m['repo'] = 'https://github.com/example/hello'
json.dump(m, open(sys.argv[1], 'w'))
P
    [ $2 = yes ] && HO $T/hn $T/a.key $T/n.key.pub
    S sign $T/hn $T/n.key > /dev/null
    (cd $T/hn && rm -f $3 && zip -qr $3 .)
}
pkgn 1.2.0 no $T/hn0.zip
C add $T/hn0.zip --download $HD; check "add: a new key without a handover refused" 1 $rc; has "... says how" "unless the old key hands it over" "$out"
pkgn 1.2.0 yes $T/hn1.zip
C add $T/hn1.zip --download $HD; check "add: a new key the old one hands over to" 0 $rc; has "... says so" "hello: author key $UA hands over to $UN" "$out"
check "... the entry has the new key and where it came from" "$UN ['$UA']" "$(python3 -c 'import json,sys; e=json.load(open(sys.argv[1])); print(e["uuid"], e["key_from"])' $R/catalog/hello.json)"
has "... the new key is listed" "\"$UN\"" "$(cat $R/maps/authors.json)"
C check --base main; check "check --base: the key change with key_from" 0 $rc
cp $T/hn1.zip $T/dl/hello-1.2.0.zip
F check --download --base main; check "check --download: the zip's handover checked" 0 $rc; has "... says so" "handed over from $UA" "$out"
cp $T/hn0.zip $T/dl/hello-1.2.0.zip; J $R/catalog/hello.json "d['sha256']='$(sha256sum $T/hn0.zip | cut -d' ' -f1)'"
F check --download --base main; check "check --download: key_from but no handover in the zip refused" 1 $rc; has "... says why" "\"key_from\" names $UA" "$out"
J $R/catalog/hello.json "del d['key_from']"
C check --base main; check "check --base: a key change without key_from refused" 1 $rc; has "... says why" "unless its zip hands the old key over" "$out"
G checkout -q -- .
# the handover itself (tools/catalog-handover.java): two moves in a row, and what it refuses
CH() { set +e; out=$(java -cp $CP tools/catalog-handover.java "$@" 2>&1); rc=$?; set -e; }
hn() {   # hn <python on the steps "s">: $T/hn's key-handover.json changed, signed again with the new key
    J $T/hn/key-handover.json "s=d['steps']; $1"; S sign $T/hn $T/n.key > /dev/null
}
CH $T/hn $UB; check "handover: a key it doesn't name refused" 1 $rc; has "... says why" "no step from key $UB" "$out"
HO $T/hn $T/b.key $T/a.key.pub; cp $T/hn/key-handover.json $T/ba.json; HO $T/hn $T/a.key $T/n.key.pub
hn "s.insert(0, json.load(open('$T/ba.json'))['steps'][0])"
CH $T/hn $UB; check "handover: two moves in a row" 0 $rc
CH $T/hn $UB old-hello; check "handover: a step for another id refused" 1 $rc; has "... says why" "is for hello, not old-hello" "$out"
hn "s[1]['signature']=s[0]['signature']"
CH $T/hn $UA; check "handover: a step the old key didn't sign refused" 1 $rc; has "... says why" "isn't signed by that key" "$out"
hn "s[1]['from_key']=s[0]['from_key']"
CH $T/hn $UA; check "handover: a step with another key in it refused" 1 $rc; has "... says why" "carries another key" "$out"

# a mod replacing another under a new id (review #543): the old mod's key hands its id over in key-handover.json,
# add records it in "replaces_keys", check --download checks it in the zip
G checkout -q main 2>/dev/null; G checkout -q -- .
pkgr() {   # pkgr <handover: yes|no> <zip>: hello 1.3.0 replacing old-hello (whose key is b.key), signed with a.key
    rm -rf $T/hr; cp -r mods/examples/hello $T/hr; rm -rf $T/hr/META-HMGAPI
    python3 - $T/hr/mod.json <<'P'
import json, sys
m = json.load(open(sys.argv[1])); m['version'] = '1.3.0'; m['authors'] = ['Test Author']; m['repo'] = 'https://github.com/example/hello'
m['replaces'] = ['old-hello <2.0.0']
json.dump(m, open(sys.argv[1], 'w'))
P
    [ $1 = yes ] && HO $T/hr $T/b.key $T/a.key.pub old-hello
    S sign $T/hr $T/a.key > /dev/null
    (cd $T/hr && rm -f $2 && zip -qr $2 .)
}
RD=https://github.com/example/hello/releases/download/v1.3.0/hello-1.3.0.zip
rk() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("replaces_keys"))' $R/catalog/hello.json; }
pkgr no $T/hr0.zip
C add $T/hr0.zip --download $RD; check "add: replaces, no handover from the old mod's key" 0 $rc
has "... says it's offered only where the old mod has this key" "no key hands old-hello over" "$out"
check "... no replaces_keys" None "$(rk)"
G checkout -q -- .
pkgr yes $T/hr1.zip
C add $T/hr1.zip --download $RD; check "add: replaces, handed over by the old mod's key" 0 $rc
check "... replaces_keys names that key for old-hello" "{'old-hello': ['$UB']}" "$(rk)"
C check; check "check: replaces_keys" 0 $rc
cp $T/hr1.zip $T/dl/hello-1.3.0.zip
F check --download --base main; check "check --download: the replaced id's handover checked" 0 $rc
cp $T/hr0.zip $T/dl/hello-1.3.0.zip; J $R/catalog/hello.json "d['sha256']='$(sha256sum $T/hr0.zip | cut -d' ' -f1)'"
F check --download --base main; check "check --download: replaces_keys but no such step in the zip refused" 1 $rc
has "... says why" "\"replaces_keys\" names $UB for old-hello" "$out"
J $R/catalog/hello.json "d['replaces_keys']={'other-mod': ['$UB']}"
C check; check "check: replaces_keys for an id it doesn't replace refused" 1 $rc; has "... says why" '"replaces_keys" is {' "$out"
G checkout -q -- .

# add --prerelease: catalog/prerelease/<id>.json and its index (what head units read there)
PD=$R/catalog/prerelease
G clean -fdq catalog
pkg hpre 9.0.0-beta.1 $T/a.key $T/hpre.zip
C add $T/hpre.zip --download $DL; check "a pre-release without --prerelease refused" 1 $rc; has "says how" "goes in with --prerelease" "$out"
C add $T/hpre.zip --download $DL --prerelease; check "add --prerelease" 0 $rc; has "says where" "catalog/prerelease/hello.json: hello 9.0.0-beta.1" "$out"
check "... its index written, with it" "['9.0.0-beta.1']" "$(python3 -c 'import json,sys; print([m["version"] for m in json.load(open(sys.argv[1]))["mods"]])' $PD/index.json)"
check "... the final's entry untouched" "" "$(G status --porcelain catalog/hello.json)"
C check; check "check: the pre-release" 0 $rc; has "... counted" "1 pre-releases" "$out"
C check --base HEAD; check "check --base: a new pre-release" 0 $rc
C wiki $T/wiki-pre.md; has "wiki: a Pre-releases section" "## Pre-releases" "$(cat $T/wiki-pre.md)"
has "... with the cars and the repository" "| 9.0.0-beta.1 | any car HMG-API supports | <https://github.com/example/hello> |" "$(cat $T/wiki-pre.md)"
C add $T/h1.zip --download $DL --prerelease; check "add --prerelease: a final refused" 1 $rc; has "says why" "isn't a pre-release" "$out"
pkg hpb 9.0.0-beta.2 $T/b.key $T/hpb.zip
C add $T/hpb.zip --download $DL --prerelease; check "add --prerelease: another key than the final's refused" 1 $rc; has "says why" "takes the final's key" "$out"
pkg hpo 0.0.1-beta.1 $T/a.key $T/hpo.zip
C add $T/hpo.zip --download $DL --prerelease; check "add --prerelease: not newer than the final refused" 1 $rc; has "says why" "isn't newer than the catalogue's final" "$out"
J $PD/hello.json "d['description']='changed'"
C check; check "check: an index that isn't the entries refused" 1 $rc; has "says why" "catalog/prerelease/index.json isn't the entries" "$out"; has "... and how" "index --prerelease" "$out"
C index --prerelease; C check; check "... index --prerelease writes it again" 0 $rc
check "... and no catalog/index.json (head units would read that instead of the listing)" no "$([ -e $R/catalog/index.json ] && echo yes || echo no)"
J $PD/hello.json "d['version']='9.0.0+b1'"
C check; check "check: x.y.z+build isn't a pre-release (head units leave it out)" 1 $rc; has "says why" "'9.0.0+b1' isn't a pre-release (x.y.z-tag)" "$out"
pkg hplus 9.0.0+b1 $T/a.key $T/hplus.zip
C add $T/hplus.zip --download $DL --prerelease; check "add --prerelease: x.y.z+build refused" 1 $rc; has "says why" "isn't a pre-release (x.y.z-tag)" "$out"
J $PD/hello.json "d['version']='9.0.0'"; C index --prerelease
check "index: a final in prerelease/ refused" 1 $rc; has "says why" "catalog/prerelease/hello.json: \"version\" '9.0.0' is a final release" "$out"
J $PD/hello.json "d['version']='9.0.0-beta.1'"; C index --prerelease
G add -A && G -c user.name=t -c user.email=t@t commit -qm pre
J $PD/hello.json "d['version']='8.0.0-beta.1'"; C index --prerelease
C check --base HEAD; check "check --base: a pre-release's version going back refused" 1 $rc; has "says why" "catalog/prerelease/hello.json: version went back" "$out"
G checkout -q -- .
pkg h9 9.0.0 $T/a.key $T/h9.zip
C add $T/h9.zip --download $DL; check "add: the final" 0 $rc; has "... its pre-release removed" "catalog/prerelease/hello.json: removed (9.0.0 is as new)" "$out"
check "... the folder gone with its index" "no" "$([ -e $PD ] && echo yes || echo no)"
C check --base HEAD; check "check --base: the final, its pre-release removed" 0 $rc
G checkout -q -- . && G clean -fdq catalog

# a final that came out before its pre-release's pull request was merged: the other mods aren't held up
CM() { G add -A && G -c user.name=t -c user.email=t@t commit -qm "$1"; }
G checkout -qb stale; J $R/catalog/hello.json "d['version']='9.0.0'"; CM stale
C check; check "check: a pre-release no newer than its final: a warning" 0 $rc; has "says so" "warning: catalog/prerelease/hello.json: 9.0.0-beta.1 isn't newer than the final 9.0.0" "$out"
C check --base HEAD~1; check "check --base: ... refused for the mod that changed" 1 $rc; has "says why" "FAIL  catalog/prerelease/hello.json: 9.0.0-beta.1 isn't newer than the final 9.0.0: remove it" "$out"
C wiki $T/wiki-stale.md; case "$(cat $T/wiki-stale.md)" in *"## Pre-releases"*) check "wiki: ... not listed" no yes ;; *) check "wiki: ... not listed" no no ;; esac
rm -rf $T/other; cp -r mods/examples/hello $T/other
J $T/other/mod.json "d.update(id='other', version='1.0.0', authors=['Test Author'], repo='https://github.com/example/hello')"
S sign $T/other $T/a.key > /dev/null; (cd $T/other && rm -f $T/o1.zip && zip -qr $T/o1.zip .)
C add $T/o1.zip --download $DL; check "add: another mod still goes in" 0 $rc
C check --base HEAD; check "check --base: another mod's change isn't refused for it" 0 $rc
J $R/maps/authors.json "d['authors']['$UB']={'name':'B'}"; J $PD/hello.json "d['uuid']='$UB'; d['version']='9.0.1-beta.1'"; C index --prerelease
C check; check "check: a newer pre-release by another key than the final's refused" 1 $rc; has "says why" "a pre-release takes the final's key" "$out"
G checkout -q -- . && G clean -fdq catalog
pkg h91 9.1.0 $T/a.key $T/h91.zip
C add $T/h91.zip --download $DL; check "add: the mod's next final removes it" 0 $rc; has "... says so" "catalog/prerelease/hello.json: removed (9.1.0 is as new)" "$out"
G checkout -q -- . && G clean -fdq catalog && G checkout -q main

# bump: the final's add also removes its pre-release, and that alone may go with it. Two pre-releases, so an index stays
sed 's/"id": "hello"/"id": "other"/; s/9\.0\.0-beta\.1/2.0.0-beta.1/' $PD/hello.json > $PD/other.json; C index --prerelease; CM "two pre-releases"
FD=https://github.com/example/hello/releases/download/v9.0.0/hello-9.0.0.zip
cp $T/h9.zip $T/dl/hello-9.0.0.zip
Q() { G checkout -q main; G checkout -qb "$1"; }   # a new branch off main
final() { C add $T/h9.zip --download $FD; }
BP() { CM "$1"; F bump --base ${2:-main} --head HEAD; }
Q pre1; final; check "... the other mod's pre-release stays in the index" "['other']" "$(python3 -c 'import json,sys; print([m["id"] for m in json.load(open(sys.argv[1]))["mods"]])' $PD/index.json)"
BP final; check "bump: a final with its own pre-release removed" 0 $rc; has "... says so" "its pre-release 9.0.0-beta.1 removed" "$out"
Q pre2; final; rm $PD/other.json; C index --prerelease
BP other; check "bump: another mod's pre-release removed too: refused" 1 $rc; has "says why" "not one catalogue entry" "$out"
Q pre3; rm $PD/hello.json; C index --prerelease; bump_entry $T/h2.zip
BP newer; check "bump: a pre-release newer than the final removed: refused" 1 $rc; has "says why" "removed, but it's newer than the final 1.1.0" "$out"
Q pre4; final; G checkout -q HEAD -- catalog/prerelease; J $PD/hello.json "d['version']='8.0.0-beta.1'"; C index --prerelease
BP changed; check "bump: the pre-release changed, not removed: refused" 1 $rc; has "says why" "catalog/prerelease/hello.json: changed, not removed" "$out"
Q pre5; final; echo null > $PD/hello.json
BP null; check "bump: ... nor emptied" 1 $rc; has "says why" "catalog/prerelease/hello.json: changed, not removed" "$out"
Q pre6; final; J $PD/index.json "d['mods'][0]['version']='2.0.0-beta.9'"
BP index; check "bump: an index that isn't the entries left: refused" 1 $rc; has "says why" "catalog/prerelease/index.json isn't the entries" "$out"
Q pre7; final; G checkout -q HEAD -- catalog/prerelease/index.json
BP oldindex; check "bump: the index not written again: refused" 1 $rc; has "says why" "catalog/prerelease/index.json isn't the entries" "$out"
Q pre8; final; G checkout -q HEAD -- catalog/prerelease; J $PD/index.json "d['mods'][0]['name']='Hi'"
BP onlyindex; check "bump: the index changed with no pre-release removed: refused" 1 $rc; has "says why" "changes 2 files" "$out"
Q pre9; rm $PD/hello.json; C index --prerelease
BP alone; check "bump: a pre-release removed without its final: refused" 1 $rc; has "says why" "changes 2 files" "$out"
Q pre10; final; echo x > $R/extra.txt
BP extra; check "bump: ... another file with them: refused" 1 $rc; has "says why" "extra.txt" "$out"
Q otherkey; J $PD/hello.json "d['uuid']='$UB'"; C index --prerelease; CM "by another key"
G checkout -qb pre11; final
BP key otherkey; check "bump: a pre-release by another key removed: refused" 1 $rc; has "says why" "removed, but its author key is $UB" "$out"

# a mod that only has a pre-release: its final answers to that one's key, as a final to a final's
Q preonly; rm $R/catalog/hello.json; J $PD/hello.json "d['version']='1.0.0-beta.1'"; C index --prerelease; CM "only a pre-release"
G checkout -qb first
C add $T/hb.zip --download $DL; check "add: a first final by another key than the pre-release's refused" 1 $rc; has "says why" "hello is in the catalogue under author key $UA" "$out"
C add $T/hn0.zip --download $HD; check "... by a new key without a handover too" 1 $rc
check "... nothing written" "" "$(G status --porcelain)"
C add $T/h9.zip --download $FD; check "add: ... by the same key" 0 $rc
C check --base HEAD; check "check --base: ... by the same key" 0 $rc
BP first preonly; check "bump: a mod's first final waits for a maintainer" 1 $rc; has "says why" "a new or removed entry" "$out"
G checkout -q preonly
G checkout -qb taken; C add $T/hn1.zip --download $HD; check "add: a first final by a key the pre-release's hands over to" 0 $rc
check "... where it came from recorded" "$UN ['$UA']" "$(python3 -c 'import json,sys; e=json.load(open(sys.argv[1])); print(e["uuid"], e["key_from"])' $R/catalog/hello.json)"
check "... the pre-release gone" no "$([ -e $PD/hello.json ] && echo yes || echo no)"
C check --base HEAD; check "check --base: ... with key_from" 0 $rc
cp $T/hn1.zip $T/dl/hello-1.2.0.zip
F check --download --base HEAD; check "check --download: ... its handover checked" 0 $rc; has "... says so" "handed over from $UA" "$out"
cp $T/hn0.zip $T/dl/hello-1.2.0.zip; J $R/catalog/hello.json "d['sha256']='$(sha256sum $T/hn0.zip | cut -d' ' -f1)'"
F check --download --base HEAD; check "check --download: key_from but no handover in the zip refused" 1 $rc; has "... says why" "\"key_from\" names $UA" "$out"
J $R/catalog/hello.json "del d['key_from']"
F check --download --base HEAD; check "check --base: a first final by another key without key_from refused" 1 $rc; has "... says why" "catalog/hello.json: the author key changed ($UA to $UN)" "$out"
BP taken preonly; check "bump: ... never merged by itself" 1 $rc
Q back; rm $R/catalog/hello.json; J $PD/hello.json "d['uuid']='$UB'"; J $R/maps/authors.json "d['authors']['$UB']={'name':'B'}"; C index --prerelease
C check --base HEAD; check "check --base: the final removed for a pre-release by another key refused" 1 $rc; has "... says why" "catalog/prerelease/hello.json: the author key changed" "$out"
G checkout -q -- .

# a final that moves the mod to a new key while a newer pre-release by the old one is listed
Q handover; C add $T/hn1.zip --download $HD; check "add: a key handover with a newer pre-release by the old key" 0 $rc
has "... the pre-release goes" "catalog/prerelease/hello.json: removed (9.0.0-beta.1 is by author key $UA, the final's is now $UN)" "$out"
C check --base HEAD; check "check --base: ... fine" 0 $rc
BP handover; check "bump: ... waits for a maintainer" 1 $rc
G checkout -q main

# the repo's own entries (CI's catalogue job checks the downloads too)
set +e; out=$(python3 tools/catalog.py check 2>&1); rc=$?; set -e
check "check: this repo's catalogue ($(echo "$out" | tail -1))" 0 $rc

# the Catalogue updates workflow without the app's credentials: green, and nothing after that step runs
python3 - .github/workflows/catalog-update.yml <<'P' || fail=1
import os, re, subprocess, sys, tempfile, textwrap
steps = re.split(r'(?m)^      - ', open(sys.argv[1]).read().split('    steps:\n', 1)[1])[1:]
steps = [re.sub(r'(?m)^ *#.*\n', '', s) for s in steps]
bad = 0
def check(name, want, got):
    global bad
    print('ok    ' + name if want == got else 'FAIL  %s: wanted [%r], got [%r]' % (name, want, got)); bad |= want != got
def step(sub): return next(s for s in steps if sub in s)
def cond(s): m = re.search(r'(?m)^        if: (.*)', s); return m and m[1]
creds = step('id: creds')
run = textwrap.dedent(creds.split('run: |\n', 1)[1])
for i, k in (('true', 'true'), ('true', 'false'), ('false', 'true'), ('false', 'false')):
    d = tempfile.mkdtemp(); o = os.path.join(d, 'o'); open(o, 'w').close()
    p = subprocess.run(['bash', '-e', '-c', run], stdout=subprocess.PIPE, universal_newlines=True,
                       env=dict(os.environ, HAS_ID=i, HAS_KEY=k, GITHUB_OUTPUT=o, GITHUB_STEP_SUMMARY=os.path.join(d, 's')))
    check('updates workflow: app id %s, key %s: green, %s' % (i, k, 'goes on' if i == k == 'true' else 'stops and says so'),
          (0, 'ok=1\n' if i == k == 'true' else '', i != 'true' or k != 'true'), (p.returncode, open(o).read(), 'No pull requests opened' in p.stdout))
check('updates workflow: nothing written without them', 'steps.creds.outputs.ok', cond(step('id: written')))
app = step('create-github-app-token')
check('updates workflow: no token asked for then', 'steps.written.outputs.any', cond(app))
check("updates workflow: a token GitHub doesn't give isn't a failure", True, 'continue-on-error: true' in app)
check('updates workflow: ... and no pull request without one', 'steps.app.outputs.token', cond(step('gh pr create')))
check('updates workflow: the key only in the app-token step', ['app'],
      [re.search(r'id: (\w+)', s)[1] for s in steps if re.search(r'secrets\.\w+ *}}', s)])

# ... and its last step, with a local repository for GitHub's and a gh that fails where told to
prs = textwrap.dedent(step('gh pr create').split('run: |\n', 1)[1])
def opened(fail):
    d = tempfile.mkdtemp(); j = lambda *x: os.path.join(d, *x)
    os.mkdir(j('bin')); open(j('log'), 'w').close()
    with open(j('bin', 'gh'), 'w') as f:
        f.write("""#!/bin/sh
echo "$*" >> "$LOG"
case "$*" in FAIL) exit 1 ;; esac
case "$1 $2" in
    "pr list") printf '%s\\n' "7 catalog-update/aa-1.0.0" "8 catalog-update/aa-2-1.0.0" ;;
    "pr create") echo https://github.com/o/r/pull/9 ;;
esac
""".replace('FAIL', fail))
    os.chmod(j('bin', 'gh'), 0o755)
    with open(j('gitconfig'), 'w') as f:
        f.write('[user]\n\tname = t\n\temail = t@example.org\n[url "%s"]\n\tinsteadOf = https://x-access-token:tok@github.com/o/r.git\n' % j('hub'))
    env = dict(os.environ, PATH=j('bin') + ':' + os.environ['PATH'], LOG=j('log'), APP_TOKEN='tok', GITHUB_REPOSITORY='o/r',
               RUNNER_TEMP=d, GIT_CONFIG_GLOBAL=j('gitconfig'), GIT_CONFIG_NOSYSTEM='1')
    git = lambda *x: subprocess.run(['git'] + list(x), cwd=j('w'), env=env, check=True, stdout=subprocess.PIPE, universal_newlines=True).stdout
    os.mkdir(j('w')); git('init', '-q', '--bare', j('hub')); git('init', '-q'); git('commit', '-q', '--allow-empty', '-m', 'x')
    git('branch', 'catalog-update/aa-1.1.0'); git('branch', 'catalog-update/bb-2.0.0')
    with open(j('written.txt'), 'w') as f:
        f.write('aa 1.0.0 1.1.0 https://github.com/a/a/a.zip\nbb 1.0.0 2.0.0 https://github.com/b/b/b.zip\n')
    p = subprocess.run(['bash', '-e', '-c', prs], cwd=j('w'), env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
    log = open(j('log')).read().split('\n')
    return (p.returncode, git('ls-remote', '--heads', j('hub')).replace('\t', ' ').split()[1::2],
            [re.search(r'--head (\S+)', x)[1] for x in log if x.startswith('pr create')], [x.split()[2] for x in log if x.startswith('pr close')])
A, B = 'catalog-update/aa-1.1.0', 'catalog-update/bb-2.0.0'
H = ['refs/heads/' + A, 'refs/heads/' + B]
check("updates workflow: one opened for each, the mod's older one closed (not aa-2's)", (0, H, [A, B], ['7']), opened('none'))
check("updates workflow: one that can't be opened leaves no branch, the next one still opens, the run fails",
      (1, H[1:], [A, B], []), opened('*"--head %s "*' % A))
check("updates workflow: an older one that can't be closed doesn't stop the new ones, the run fails", (1, H, [A, B], ['7']), opened('"pr close"*'))
check("updates workflow: nor does a missing label", (0, H, [A, B], ['7']), opened('api*'))
sys.exit(bad)
P

[ $fail = 0 ] && echo "catalog: all ok" || { echo "catalog: FAILED"; exit 1; }
