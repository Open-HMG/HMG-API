#!/bin/sh
# Off-car test of the USB stick screen (core/app/java/hmgapi/app/UpdatesActivity.java): every zip
# `engine usb-scan` lists, and the header counts, gets a card (StickCard.java) with an Install
# button or a line saying why not, and its two-column rows stay as tall as their cards.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); T=$(mktemp -d); trap 'rm -rf "$T" "$CP"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }

# The card rows: a horizontal row as tall as its content, the cards MATCH_PARENT. On Android 4.4,
# once any column of such a row has a fixed height (a 1 px spacer filling an odd last row), the
# row takes that height and the cards in it are squeezed to it: one zip on the stick was counted
# but drew no card (2.0.0-alpha.1). Every weighted column must be MATCH_PARENT too.
for f in core/app/java/hmgapi/app/UpdatesActivity.java core/app/java/hmgapi/app/CatalogTab.java; do
    bad=$(grep -nE 'LayoutParams\(0, *[0-9]+, *[0-9.]+f?\)' "$f" || true)
    check "$(basename "$f"): no fixed-height column in a card row" "" "$bad"
done

sh tools/engine-classes.sh "$CP" 2>/dev/null
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/StickCard.java
sig() { java -cp "$CP" hmgapi.engine.Signing "$@"; }
sig keygen $T/author.key > /dev/null; sig keygen $T/release.key > /dev/null
UR=$(sig uuid $T/release.key)
R=$T/root; U=$T/usb0; Z=$U/HMGAPI/updates
mkdir -p $R/data/hmgapi/mods $R/data/hmgapi/settings $R/data/hmgapi/state $Z
printf 'ro.board.platform=tcc803x\n' > $R/props.txt
scan() { HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_USB_DIRS=$U HMGAPI_TEST_RELEASE_UUID=$UR java -cp "$CP" hmgapi.engine.Engine usb-scan; }
# the scan's packages as StickCard draws them: "file: status line | button | why not"
cards() {
    python3 -I -c '
import json, sys
t = sys.stdin.read(); d = json.loads(t[t.index("{"):])
s = lambda p, k: "" if p.get(k) is None else str(p[k])
print(len(d["packages"]))
for p in d["packages"]:
    print("\t".join([s(p, "file").rsplit("/", 1)[-1]] + [s(p, k).replace("\t", " ").replace("\n", " ") for k in ("kind", "status", "version", "installed", "reason", "any_car")]))
' | { read n; echo "$n"; java -cp "$CP" hmgapi.app.StickCard; }
}

# the stick from the report: only a 1.x-era mod zip, its files at the zip's root (adb 1.0.1's shape:
# mod.json, patches.json, a version 1 settings.json), by an author not on the trusted list
mkdir -p $T/adb
cat > $T/adb/mod.json <<'J'
{ "id": "adb", "name": "ADB", "version": "1.0.1", "hmgapi": ">=1.0.0", "authors": ["someone"],
  "description": "adb over USB and over the hotspot.", "system": { "platform": ["tcc803x"] },
  "parts": [ { "id": "usb", "when": "settings.usb" }, { "id": "no_usb", "when": "!settings.usb" } ] }
J
cat > $T/adb/patches.json <<'J'
{ "changes": [
  { "type": "prop", "key": "persist.sys.usb.config", "value": "adb", "mirror": "sys.usb.config", "part": "usb" },
  { "type": "prop", "key": "persist.sys.usb.config", "value": "host,adb", "mirror": "sys.usb.config", "part": "no_usb" } ] }
J
cat > $T/adb/settings.json <<'J'
{ "version": 1, "settings": [ { "key": "usb", "type": "toggle", "default": true, "apply": "rebuild", "title": "ADB over USB" } ] }
J
sig sign $T/adb $T/author.key > /dev/null
(cd $T/adb && zip -q -r -X $Z/adb-1.0.1.zip .)
out=$(scan | cards)
check "one zip on the stick: counted once" 1 "$(echo "$out" | sed -n 1p)"
check "... and drawn as a card with Install" "adb-1.0.1.zip: New mod  ·  1.0.1 | Install | -" "$(echo "$out" | sed -n 2p)"

# every other kind of zip the scan knows, beside it
mod() {   # mod <id> <version> <zip> [system]: a mod in a folder of its own
    rm -rf $T/m; mkdir -p $T/m/$1
    printf '{"id": "%s", "name": "Mod %s", "version": "%s", "hmgapi": ">=1.0.0"%s}\n' "$1" "$1" "$2" "${4:+, \"system\": $4}" > $T/m/$1/mod.json
    sig sign $T/m/$1 $T/author.key > /dev/null
    (cd $T/m && zip -q -r -X $3 $1)
}
mod beta 2.0.0 $Z/beta-2.0.0.zip
mod same 1.0.0 $Z/same-1.0.0.zip
mod old 1.0.0 $Z/old-1.0.0.zip
mod other 1.0.0 $Z/other-1.0.0.zip '{"platform": ["tcc897x"]}'
echo junk > $Z/junk.zip
for m in beta:1.0.0 same:1.0.0 old:2.0.0; do   # installed already, by the same author
    rm -rf $T/i; mkdir -p $T/i/${m%:*}
    printf '{"id": "%s", "version": "%s", "hmgapi": ">=1.0.0"}\n' "${m%:*}" "${m#*:}" > $T/i/${m%:*}/mod.json
    sig sign $T/i/${m%:*} $T/author.key > /dev/null; cp -r $T/i/${m%:*} $R/data/hmgapi/mods/
done
mkdir -p $T/r/hmgapi-9.9.9; printf '9.9.9\n' > $T/r/hmgapi-9.9.9/VERSION; printf '#!/bin/sh\n' > $T/r/hmgapi-9.9.9/install.sh
sig sign-hmgapi $T/r/hmgapi-9.9.9 $T/release.key > /dev/null; (cd $T/r && zip -q -r -X $Z/hmgapi-9.9.9.zip hmgapi-9.9.9)
out=$(scan | cards)
n=$(echo "$out" | sed -n 1p)
check "every zip on the stick counted" 7 "$n"
check "... and every one drawn as a card" "$n" "$(echo "$out" | sed 1d | wc -l | tr -d ' ')"
check "... each with a button or a line saying why not" "" "$(echo "$out" | sed 1d | grep ' | - | -$' | grep -v 'older than the installed' || true)"
has() { case "$out" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$out]"; fail=1 ;; esac; }
has "an update" "beta-2.0.0.zip: Update 1.0.0  →  2.0.0 | Update | -"
has "the installed version" "same-1.0.0.zip: 1.0.0, installed | Reinstall | -"
has "an older mod: refused, saying why" "old-1.0.0.zip: Can't install | - | old 1.0.0 is older than the installed 2.0.0"
has "another head unit's mod: why, and Install anyway" "other-1.0.0.zip: Can't install | Install anyway… | "
has "junk: why not" "junk.zip: Can't install | - | not a HMG-API mod package or release"
has "a HMG-API release" "  →  9.9.9 | Update HMG-API | -"

# what a newer engine might say: still a card, never mistaken for an older version
got=$(printf 'x.zip\tmod\tblocked\t1.0.0\t\t\t\n' | java -cp "$CP" hmgapi.app.StickCard)
check "a status this app doesn't know: a card saying so, no button" \
    "x.zip: Can't tell what installing it would do | - | The scan gave it no status this app knows (blocked): check the stick again, or update HMG-API." "$got"
got=$(printf 'y.zip\tmod\trefused\t1.0.0\t\t\t\n' | java -cp "$CP" hmgapi.app.StickCard)
check "refused with no reason: still says why not" "y.zip: Can't install | - | HMG-API didn't say why: check the stick again." "$got"
exit $fail
