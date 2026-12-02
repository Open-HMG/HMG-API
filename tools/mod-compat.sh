#!/bin/sh
# Every catalogue mod's listed release against this tree's engine: what a mod that never
# updates gets from this HMG-API (#468, mods keep working on 2.0). Per mod, on a made-up
# head unit:
#   - its download (the catalogue's "download"), checked against the catalogue's "sha256"
#   - engine install --any-car (which car doesn't matter here), plan, remove
#   - every point in its hooks.points is in this tree's catalogue (core/hookpoints)
# A mod fails on: a download that isn't the catalogue's sha256, an install the engine refuses
# (needs another HMG-API, a mod.json this engine can't read, its signature), an engine error,
# a hook point this tree doesn't have, or a remove that fails. Problems in the plan about the
# made-up unit's files (a file it doesn't have, not the stock bytes a mod expects) belong to
# the made-up unit, not the mod: shown, never a failure.
#   tools/mod-compat.sh [catalog/<id>.json ...]       default: every catalog/*.json
# MODCOMPAT_DL=<dir>: keep the downloads there (else a temporary folder).
# Needs: java, javac, curl, python3. Downloads are only data for the engine, which checks them.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
DL=${MODCOMPAT_DL:-$T/dl}; mkdir -p "$DL"
CP=$T/cp; mkdir -p "$CP"; sh tools/engine-classes.sh "$CP" 2>/dev/null
POINTS=$T/points.txt
python3 -I - core/hookpoints/*.json > "$POINTS" <<'PY'
import json, sys
print("\n".join(sorted({p["id"] for f in sys.argv[1:] for p in json.load(open(f))["points"]})))
PY
[ $# -gt 0 ] || set -- catalog/*.json
field() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$1" "$2"; }
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }   # macOS: shasum
bad=0; n=0
for c in "$@"; do
    id=$(field "$c" id); url=$(field "$c" download); sha=$(field "$c" sha256); ver=$(field "$c" version)
    n=$((n + 1)); why=
    z=$DL/$id-$ver.zip
    if [ ! -f "$z" ] && ! curl -fsSL --retry 2 -o "$z.part" "$url"; then
        why="can't download $url"
    else
        [ -f "$z" ] || mv "$z.part" "$z"
        have=$(sha256 "$z")
        [ "$have" = "$sha" ] || why="download's sha256 is $have, the catalogue says $sha"
    fi
    if [ -z "$why" ]; then
        R=$T/root-$id; rm -rf "$R"
        mkdir -p "$R/system/lib" "$R/system/app" "$R/system/onebin/cvev_us" "$R/system/etc/permissions" "$R/data/hmgapi/mods" "$R/data/hmgapi/settings"
        printf '#-/system/etc/permissions/com.hkmc.software.wifihotspot.xml\n' > "$R/system/onebin/cvev_us/featurexml.cfg"
        eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015.012.260507 \
                HMGAPI_ONEBIN=cvev_us java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }
        eng install "$z" --any-car
        if [ $rc != 0 ]; then
            why="engine install refused it (exit $rc): $(echo "$out" | grep -v '^WARNING' | grep . | head -1)"
        else
            eng plan
            case "$out" in *"engine error"*) why="engine plan: $(echo "$out" | grep 'engine error' | head -1)" ;; esac
            [ $rc = 0 ] || [ $rc = 3 ] || why="${why:-engine plan exit $rc}"
            mock=$(echo "$out" | grep -E "^(problem|  )" | grep -v -E "^  safety" || true)
            unknown=$(unzip -p "$z" mod.json | python3 -I -c '
import json, sys
pts = set(open(sys.argv[1]).read().split())
m = json.load(sys.stdin)
print(" ".join(sorted(p for p in ((m.get("hooks") or {}).get("points") or {}) if p not in pts)))' "$POINTS")
            [ -z "$unknown" ] || why="${why:+$why; }hook points this HMG-API doesn't have: $unknown"
            eng remove "$id"
            [ $rc = 0 ] || why="${why:+$why; }engine remove failed (exit $rc)"
        fi
    fi
    if [ -n "$why" ]; then
        echo "FAIL  $id $ver: $why"; bad=$((bad + 1))
    else
        echo "ok    $id $ver: installs, plans and removes on this HMG-API$( [ -n "$mock" ] && echo ' (the made-up unit lacks some of its files: not the mod'"'"'s problem)')"
    fi
done
echo "$((n - bad)) of $n catalogue mods work on this HMG-API"
[ $bad = 0 ]
