#!/bin/sh
# Off-car test of the folders the engine makes on /system: hmgapid's umask (077) must not leave one
# for root only (every app then fails to read the mod's file in it), one an earlier HMG-API left so
# is opened by the next apply, and each goes again with the last file in it: a mod removed, a failed
# or cut-off apply, a trial, and boot.sh's undo without the engine. Any other folder stays as it is.
# UNIT_SH: the shell boot.sh runs with (mksh is the unit's).
set -e
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
CP=$(mktemp -d)
T=$(mktemp -d)
trap 'rm -rf "${T:?}" "${CP:?}"' EXIT
sh tools/engine-classes.sh "$CP"
umask 077   # as hmgapid runs the engine
R=$T/root
D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
. core/runtime/test-meta.sh
export HMGAPI_PROPS="ro.build.fingerprint=fw1"
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
        java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }
engf() { HMGAPI_TEST_FAIL=$1; export HMGAPI_TEST_FAIL; shift; eng "$@"; unset HMGAPI_TEST_FAIL; }
mkdir "$T/bin"
printf '#!/bin/sh\nexec md5sum "$@"\n' > "$T/bin/md5"
printf '#!/bin/sh\n[ "$1" != ro.build.fingerprint ] || echo fw1\n' > "$T/bin/getprop"
for c in log chown chcon; do printf '#!/bin/sh\n' > "$T/bin/$c"; done
chmod +x "$T"/bin/*
undo() { set +e; out=$(PATH="$T/bin:$PATH" ROOT="$R" $SH "$D/boot.sh" undo 2>&1); rc=$?; set -e; }
proven() { rm -rf "$D/state/undo"; }   # a good start since

mod() {   # mod <id> <path>...: a mod that adds these files
    id=$1; shift; mkdir -p "$D/mods/$id"
    c=; for p in "$@"; do c="$c${c:+,}{\"type\": \"add\", \"path\": \"$p\", \"src\": \"f\"}"; done
    echo "file of $id" > "$D/mods/$id/f"
    printf '{"id": "%s", "version": "1.0.0"}\n' "$id" > "$D/mods/$id/mod.json"
    printf '{"changes": [%s]}\n' "$c" > "$D/mods/$id/patches.json"
}
unit() {
    rm -rf "${R:?}"
    mkdir -p "$R/system/bin" "$R/system/etc/stock" "$R/system/etc/empty" "$R/proc/sys/kernel/random" "$R/dev" "$D/mods" "$D/settings" "$D/public" "$D/state"
    echo stock > "$R/system/etc/stock/conf"
    find "$R/system" -type d -exec chmod 755 {} +
    printf 'ro.build.product=CVEV.USA.0000.V015\n' > "$R/system/build.prop"
    printf '#!/bin/sh\n' > "$R/system/bin/hmgapid"; chmod 755 "$R/system/bin/hmgapid"
    echo "/system/etc 0 0 u:object_r:system_file:s0" > "$R/meta.txt"
    echo boot-1 > "$R/proc/sys/kernel/random/boot_id"
    cp install/common/boot.sh "$D/boot.sh"
}
dirs() { (cd "$R" && find system -type d | LC_ALL=C sort | tr '\n' ' '); }
F=/system/etc/a.b/deep/x.conf
OPEN="755 0 0 u:object_r:system_file:s0"

unit; STOCK=$(dirs)
mod a $F; eng apply
check "a mod's file in a new folder" "0 file of a" "$rc $(cat "$R$F")"
check "... every new level as stock's: mode, owner, label" "$OPEN|$OPEN" "$(own /system/etc/a.b)|$(own /system/etc/a.b/deep)"
check "... the file's own mode" "644" "$(own $F | cut -d' ' -f1)"
check "... folders under /data still root's only" "700 700" "$(own /data/hmgapi/state | cut -d' ' -f1) $(own /data/hmgapi/state/undo | cut -d' ' -f1)"
eng apply; has "the same again: nothing to do" "nothing to do" "$out"
mod b /system/etc/a.b/y.conf; eng apply
rm -r "$D/mods/a"; eng apply
check "that mod removed, another's file still in the outer folder: only the inner one goes" "0 no file of b" "$rc $([ -e "$R/system/etc/a.b/deep" ] && echo yes || echo no) $(cat "$R/system/etc/a.b/y.conf")"
rm -r "$D/mods/b"; eng apply
check "the last mod removed: the folders are as they were, an empty stock one too" "0 $STOCK" "$rc $(dirs)"
check "... nothing of them on record" "" "$(grep a.b "$D/state/files.json" "$R/meta.txt" || :)"

unit; mod a $F; eng apply; echo mine > "$R/system/etc/a.b/owners"; eng restore
check "a restore with someone else's file in our folder: that stays" "0 mine no" "$rc $(cat "$R/system/etc/a.b/owners") $([ -e "$R/system/etc/a.b/deep" ] && echo yes || echo no)"

# ---- an apply that doesn't go through
unit; mod a $F
engf "put:$F" apply
check "an apply that fails: its new folders go with it" "1 $STOCK" "$rc $(dirs)"
engf "halt-put:$F" apply
check "one cut off between the folder and its file" "$OPEN" "$(own /system/etc/a.b/deep)"
eng recover
check "... recover takes the folders back" "0 $STOCK" "$rc $(dirs)"
export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT; echo '{"cut' > "$D/state/journal.json"; eng recover
check "... with a damaged journal too" "0 $STOCK" "$rc $(dirs)"
eng apply --trial; eng recover
check "a trial undone" "0 $STOCK" "$rc $(dirs)"
eng apply; proven; rm -r "$D/mods/a"; engf "state:files.json" apply
check "a removal that fails: the folders and the file are back, open" "1 file of a $OPEN" "$rc $(cat "$R$F") $(own /system/etc/a.b/deep)"
eng restore
check "... and still go at the next one" "0 $STOCK" "$rc $(dirs)"

# ---- the boot guard's undo (boot.sh, no engine)
unit; mod a $F; eng apply; undo
check "an undo of the apply: folders gone" "0 $STOCK" "$rc $(dirs)"
unit; mod a $F; eng apply; proven; rm -r "$D/mods/a"; eng apply
check "a mod removed" "0 $STOCK" "$rc $(dirs)"
undo
check "... that undone: its file back in folders every app can read" "0 file of a 755 755" "$rc $(cat "$R$F") $(own /system/etc/a.b | cut -d' ' -f1) $(own /system/etc/a.b/deep | cut -d' ' -f1)"
eng restore
check "... still known as HMG-API's: a restore takes them away" "0 $STOCK" "$rc $(dirs)"

# ---- what an earlier HMG-API left: folders for root only, not on record
old() { python3 -c 'import json, sys; s = json.load(open(sys.argv[1])); s.pop("folders", None); json.dump(s, open(sys.argv[1], "w"))' "$D/state/files.json"
        chmod 700 "$R/system/etc/a.b" "$R/system/etc/a.b/deep"; proven; }
unit; mod a $F; eng apply; old; eng plan
has "folders an earlier HMG-API made too tight: the plan says so" "note     /system/etc/a.b/deep: apps couldn't read" "$out"
check "... and changes nothing" 700 "$(own /system/etc/a.b/deep | cut -d' ' -f1)"
eng apply
check "... the next apply opens them, with no file to change" "0 $OPEN|$OPEN" "$rc $(own /system/etc/a.b)|$(own /system/etc/a.b/deep)"
eng apply; has "... once" "nothing to do" "$out"
rm -r "$D/mods/a"; eng apply
check "... and they go with the mod" "0 $STOCK" "$rc $(dirs)"
unit; mod a $F; eng apply; old; eng restore
check "a restore first: they go too" "0 $STOCK" "$rc $(dirs)"

# ---- a folder that isn't HMG-API's: never touched
unit; chmod 700 "$R/system/etc/stock" "$R/system/etc/empty"; mod a /system/etc/stock/x.conf; eng apply; eng apply
check "a file added to a stock folder: its mode stays" "0 700 700" "$rc $(own /system/etc/stock | cut -d' ' -f1) $(own /system/etc/empty | cut -d' ' -f1)"
chmod 755 "$R/system/etc/stock"; rm -r "$D/mods/a" "$R/system/etc/stock/conf"; eng apply
check "... and it stays when the mod goes, even if that leaves it empty" "0 $STOCK" "$rc $(dirs)"
exit $fail
