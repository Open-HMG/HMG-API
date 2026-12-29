#!/bin/sh
# Off-car test of the folders the engine makes on /system: hmgapid's umask (077) must not leave one
# for root only (every app then fails to read the mod's file in it), and each goes again with the last
# file in it: a mod removed, a failed or cut-off apply, a trial, and boot.sh's undo without the engine.
# One an earlier HMG-API left so is opened by the next apply. Any other folder stays as it is.
# UNIT_SH: the shell boot.sh runs with (mksh is the unit's).
set -e
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
CP=$(mktemp -d)
T=$(mktemp -d)
trap 'rm -rf "${T:?}" "${CP:?}"' EXIT
sh tools/engine-classes.sh "$CP"
mkdir "$CP/app"; javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP/app" core/app/java/hmgapi/app/PlanLines.java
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
yn() { [ -e "$R$1" ] && echo yes || echo no; }
mode() { own "$1" | cut -d' ' -f1; }
rec() { python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]))' "$D/state/files.json" "$1"; }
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

undo_cut() {   # the undo with the power going at its first rmdir: the files are done, the folders not
    mkdir -p "$T/cutbin"; printf '#!/bin/sh\nkill -9 $(cat "%s/dev/.hmgapi-undo/pid")\nexit 137\n' "$R" > "$T/cutbin/rmdir"; chmod +x "$T/cutbin/rmdir"
    { (env PATH="$T/cutbin:$T/bin:$PATH" ROOT="$R" $SH "$D/boot.sh" undo) || :; } > /dev/null 2>&1
    rm -rf "$R/dev/.hmgapi-undo"   # /dev is new at each start
}
unit; mod a $F; eng apply; undo_cut
check "one cut off between the files and their folders" "no yes" "$(yn "$F") $(yn /system/etc/a.b/deep)"
undo
check "... the next one takes the folders too" "0 $STOCK" "$rc $(dirs)"
unit; mod a $F; eng apply; mod b /system/etc/b.c/y.conf; eng apply; undo
check "two applies in one start undone: the folders of both gone" "0 $STOCK" "$rc $(dirs)"

# ---- a folder of that name made by someone else after an undo took ours away: theirs
unit; mod a $F; eng apply; undo; eng apply
check "an undo: its folders are off the record at the next engine command" "" "$(grep a.b "$D/state/files.json" || :)"
mkdir -m 700 "$R/system/etc/a.b"; echo mine > "$R/system/etc/a.b/owners"; mod b /system/etc/b.c/y.conf; eng apply
check "... a private one made there later stays private" "0 700 mine" "$rc $(mode /system/etc/a.b) $(cat "$R/system/etc/a.b/owners")"
rm "$R/system/etc/a.b/owners"; rm -r "$D/mods/b"; eng apply
check "... and empty, it stays" "0 700 no" "$rc $(mode /system/etc/a.b) $(yn /system/etc/b.c)"
unit; mod a $F; eng apply; undo; mkdir -m 700 "$R/system/etc/a.b"; mod b /system/etc/b.c/y.conf; eng apply; rm -r "$D/mods/b"; eng apply
check "... one made before that command too" "0 700" "$rc $(mode /system/etc/a.b)"
unit; mod a $F; eng apply; mkdir -m 700 "$T/was"; mv "$R$F" "$T/was/"; rm -r "$R/system/etc/a.b/deep"; mkdir -m 700 "$R/system/etc/a.b/deep"
mv "$T/was/x.conf" "$R$F"; rm -r "$T/was"; echo mine > "$R/system/etc/a.b/deep/owners"; mod b /system/etc/b.c/y.conf; eng apply
check "a folder on record that's private now, with someone else's file in it: not opened" "0 700" "$rc $(mode /system/etc/a.b/deep)"

# ---- recover when /system can't be made writable
unit; mod a $F; eng apply; undo_cut
rmdir "$R/system/etc/a.b/deep" "$R/system/etc/a.b"   # (cut a moment later)
engf "halt-put:$F" apply
check "an apply over an unfinished undo, cut off with only a folder made" "yes yes no" "$(yn /system/etc/a.b/deep) $(yn /data/hmgapi/state/journal.json) $(yn /data/hmgapi/state/undo/changed)"
engf "remount:rw" recover
check "... recover without a writable /system: done, and that undo still goes on" "0 no yes yes" "$rc $(yn /data/hmgapi/state/journal.json) $(yn /data/hmgapi/state/undo/by-owner) $(yn /data/hmgapi/state/undo/changed)"
has "... it says the folder stays" "note     /system/etc/a.b/deep: " "$out"
eng restore
check "... on record, so a restore takes it away" "0 $STOCK" "$rc $(dirs)"

# ---- the head unit's software updated: a folder there now is the new firmware's
unit; mod a $F; mod b /system/etc/b.c/y.conf; eng apply; rm -r "$R/system/etc/a.b"; mkdir -m 700 "$R/system/etc/a.b"; rm -r "$D/mods/a"
eng firmware-reset
check "a firmware update: only the folder our file is still in stays on record" "0 ['/system/etc/b.c']" "$rc $(rec folders)"
rm -r "$D/mods/b"; eng apply
check "... the new firmware's own is left alone" "0 700 no" "$rc $(mode /system/etc/a.b) $(yn /system/etc/b.c)"

# ---- what an earlier HMG-API left: folders for root only, not on record. It can't be told for sure
# from a stock one that's empty and for root only, so it's opened for the mod's file and never removed,
# and a restore makes it root's only again
old() { python3 -c 'import json, sys; s = json.load(open(sys.argv[1])); s.pop("folders", None); json.dump(s, open(sys.argv[1], "w"))' "$D/state/files.json"
        chmod 700 "$R/system/etc/a.b" "$R/system/etc/a.b/deep"; proven; }
modes() { echo "$(mode /system/etc/a.b) $(mode /system/etc/a.b/deep)"; }
unit; mod a $F; eng apply; old; eng plan
has "folders an earlier HMG-API made too tight: the plan has them as changes" "change   /system/etc/a.b/deep/ [a] (folder: " "$out"
echo "$out" > "$T/plan"
check "... that the app offers to apply, in P" "changes: true files: true" "$(java -cp "$CP/app" hmgapi.app.PlanLines --changes < "$T/plan" | tail -1)"
check "... and changes nothing" 700 "$(mode /system/etc/a.b/deep)"
printf '#!/bin/sh\necho "gear.park 0"\n' > "$T/bin/gear"; chmod +x "$T/bin/gear"
HMGAPI_HMGAPID=$T/bin/gear; export HMGAPI_HMGAPID; eng apply; unset HMGAPI_HMGAPID
check "... not in P: refused, as any change to /system" "75 700" "$rc $(mode /system/etc/a.b/deep)"
eng apply
check "... the next apply opens them, with no file to change" "0 $OPEN|$OPEN" "$rc $(own /system/etc/a.b)|$(own /system/etc/a.b/deep)"
has "... and asks for the restart the file's readers need" "restart the head unit" "$out"
eng apply; has "... once" "nothing to do" "$out"
rm -r "$D/mods/a"; eng apply
check "... the mod removed: they stay" "0 755 755 no" "$rc $(modes) $(yn $F)"
undo
check "... that undone: its file back, open" "0 755 755 file of a" "$rc $(modes) $(cat "$R$F")"
eng restore
check "... a restore: root's only again, as they were found" "0 700 700 no" "$rc $(modes) $(yn $F)"
check "... nothing of them on record" "" "$(grep a.b "$D/state/files.json" || :)"
eng restore; has "... once" "nothing to do" "$out"
unit; mod a $F; eng apply; old; eng apply --own --installer
check "an HMG-API update's own apply opens them too" "0 755 755" "$rc $(modes)"
engf "state:files.json" restore
check "a restore that fails: the file is back in open folders" "1 755 755 file of a" "$rc $(modes) $(cat "$R$F")"
unit; mod a $F; eng apply; old; eng restore
check "a restore first: they stay as they were" "0 700 700 no" "$rc $(modes) $(yn $F)"

left() { unit; mkdir -p "$R/system/etc/a.b/deep"; chmod 700 "$R/system/etc/a.b" "$R/system/etc/a.b/deep"; }
left; eng apply; mod a $F; eng plan
has "empty ones left when their mod went: the plan says they'll be opened" "change   /system/etc/a.b/ [a] (folder: " "$out"
eng apply
check "... the mod back: one apply opens them, and its file is readable" "0 755 755 644" "$rc $(modes) $(mode $F)"
left; mod b /system/etc/b.c/y.conf; eng apply
check "... with no mod's file to go in: left alone" "0 700 700" "$rc $(modes)"
left; mod a /system/etc/a.b/y.conf; eng apply
check "... a file beside an empty one: only the folder it's in is opened" "0 755 700" "$rc $(modes)"
left; mod a $F; engf "put:$F" apply; eng restore
check "an apply into them that fails, then a restore: as they were" "0 700 700" "$rc $(modes)"

# ---- one it opened goes back exactly as it was found: its own label too, not its parent's
labelled() { left; printf '%s 0 0 u:object_r:own_file:s0\n' /system/etc/a.b /system/etc/a.b/deep >> "$R/meta.txt"; }
owns() { echo "$(own /system/etc/a.b)|$(own /system/etc/a.b/deep)"; }
FOUND="700 0 0 u:object_r:own_file:s0|700 0 0 u:object_r:own_file:s0"
labelled; mod a $F; eng apply
check "folders with a label of their own: opened with their parent's" "0 $OPEN|$OPEN" "$rc $(owns)"
eng restore
check "... and as found after a restore" "0 $FOUND" "$rc $(owns)"
labelled; mod a $F; eng apply; undo; eng restore
check "... also after an undo of that apply" "0 $FOUND" "$rc $(owns)"
labelled; mod a $F; eng apply; proven; rm -r "$D/mods/a"; eng apply; undo; eng firmware-reset; eng restore
check "... after the undo of a later one, and a firmware update that left the file" "0 $FOUND" "$rc $(owns)"
left; mod a $F; eng apply
python3 -c 'import json, sys; s = json.load(open(sys.argv[1])); s["opened"] = ["/system/etc/a.b", "/system/etc/a.b/deep"]; json.dump(s, open(sys.argv[1], "w"))' "$D/state/files.json"
eng restore
check "... a record without how they were found: root's only" "0 700 700 None" "$rc $(modes) $(rec opened)"

# ---- a folder that can't be set (a refused chown, a label that doesn't take): noted, and nothing stops for it
labelled; mod a $F; eng apply; engf "folder:/system/etc/a.b/deep" restore
check "a restore that can't close one: every file is back all the same" "0 700 755 no" "$rc $(modes) $(yn $F)"
has "... it says so" "note     /system/etc/a.b/deep: " "$out"
has "... and that one stays on record" "'path': '/system/etc/a.b/deep'" "$(rec opened)"
files_left=$(grep '^files_left() ' install/common/uninstall.sh)
check "... which an uninstall doesn't take for a file that's still changed" "0" "$(S=$D/state; eval "$files_left"; files_left && echo left || echo 0)"
eng restore
check "... the next restore closes it, as found" "0 $FOUND None" "$rc $(owns) $(rec opened)"
labelled; mod a $F; eng apply; proven; export HMGAPI_TEST_CUT=settings; eng restore; unset HMGAPI_TEST_CUT
check "a restore cut off with the folders closed" "700 700 no yes" "$(modes) $(yn $F) $(yn /data/hmgapi/state/journal.json)"
engf "folder:/system/etc/a.b/deep" recover
check "... a recover that can't open one again: done, the file is back" "0 755 700 yes no" "$rc $(modes) $(yn $F) $(yn /data/hmgapi/state/journal.json)"
has "... it says so" "note     /system/etc/a.b/deep: " "$out"
eng apply
check "... the next apply opens it" "0 755 755" "$rc $(modes)"
eng restore
check "... and a restore still has them as found" "0 $FOUND" "$rc $(owns)"
left; mod a $F; engf "folder:/system/etc/a.b/deep" apply
check "an apply that can't open one: its file goes in all the same" "0 755 700 yes" "$rc $(modes) $(yn $F)"
eng apply
check "... the next apply opens it" "0 755 755" "$rc $(modes)"
unit; mod a $F; eng apply; proven; rm -r "$D/mods/a"; export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT; engf "folder:/system/etc/a.b/deep" recover
check "a removal cut off, and a recover that can't open the folder it makes again: done, the file is back" "0 755 700 yes no" "$rc $(modes) $(yn $F) $(yn /data/hmgapi/state/journal.json)"
mod a $F; eng apply
check "... the next apply opens it" "0 755 755" "$rc $(modes)"

# ... or only its mode could: the label is tried again too
HALF="755 0 0 u:object_r:own_file:s0"; own_label() { own /system/etc/a.b/deep; }
labelled; mod a $F; engf "label:/system/etc/a.b/deep" apply
check "an apply that sets one's mode, but not its label: its file goes in" "0 $OPEN|$HALF yes" "$rc $(owns) $(yn $F)"
has "... it says so" "note     /system/etc/a.b/deep: couldn't set all of" "$out"
eng plan; has "... it's still a change" "change   /system/etc/a.b/deep/ [a] (folder: " "$out"
eng apply
check "... the next apply sets it" "0 $OPEN|$OPEN" "$rc $(owns)"
eng apply; has "... once" "nothing to do" "$out"
eng restore
check "... and a restore has them as found" "0 $FOUND" "$rc $(owns)"
labelled; mod a $F; engf "label:/system/etc/a.b" apply
check "the outer one's label: the inner one doesn't take it over" "0 $HALF|$OPEN" "$rc $(owns)"
eng apply; eng apply
has "... the next apply sets it, once" "nothing to do" "$out"
check "... both open" "$OPEN|$OPEN" "$(owns)"
labelled; mod a $F; engf "halt-label:/system/etc/a.b/deep" apply
check "a power cut between the mode and the label" "$HALF yes" "$(own_label) $(yn /data/hmgapi/state/journal.json)"
eng recover; eng apply
check "... recovered, the next apply sets it" "0 $OPEN|$OPEN yes" "$rc $(owns) $(yn $F)"
eng restore
check "... and a restore has them as found" "0 $FOUND" "$rc $(owns)"
labelled; mod a $F; eng apply; proven; export HMGAPI_TEST_CUT=settings; eng restore; unset HMGAPI_TEST_CUT; engf "label:/system/etc/a.b/deep" recover
check "a recover that opens one again, but not its label: done, the file is back" "0 $HALF yes no" "$rc $(own_label) $(yn $F) $(yn /data/hmgapi/state/journal.json)"
eng apply
check "... the next apply sets it" "0 $OPEN|$OPEN" "$rc $(owns)"
engf "label:/system/etc/a.b/deep" restore
check "a restore that closes one, but not its label: the file is gone, and it's still on record" "0 700 0 0 u:object_r:system_file:s0 no" "$rc $(own_label) $(yn $F)"
eng restore
check "... the next restore sets it" "0 $FOUND None" "$rc $(owns) $(rec opened)"

# ---- how they were found is on record before the first is opened, not only in the journal
labelled; mod a $F; export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT; echo '{"cut' > "$D/state/journal.json"
eng recover; eng apply; eng restore
check "a first apply cut off, its journal damaged, then a restore: as found" "0 $FOUND" "$rc $(owns)"

# ---- the undo's list: a folder line is checked as a file line is
unit; mod a $F; eng apply; echo "folder /system/../data/hmgapi/public" >> "$D/state/undo/list"; mod b /system/etc/b.c/y.conf; eng apply
check "a folder line that isn't a plain /system path: that list isn't used" "0 folder /system/etc/b.c" "$rc $(grep '^folder' "$D/state/undo/list")"

# ---- a folder that isn't HMG-API's: never touched
unit; chmod 700 "$R/system/etc/stock" "$R/system/etc/empty"; mod a /system/etc/stock/x.conf; eng apply; eng apply
check "a file added to a stock folder: its mode stays" "0 700 700" "$rc $(mode /system/etc/stock) $(mode /system/etc/empty)"
chmod 755 "$R/system/etc/stock"; rm -r "$D/mods/a" "$R/system/etc/stock/conf"; eng apply
check "... and it stays when the mod goes, even if that leaves it empty" "0 $STOCK" "$rc $(dirs)"
unit; chmod 700 "$R/system/etc/empty"; mod a /system/etc/empty/x.conf; eng apply; eng apply; rm -r "$D/mods/a"; eng apply
check "an empty private stock one a mod's file was in: it stays when the mod goes" "0 $STOCK" "$rc $(dirs)"
eng restore
check "... private again after a restore" "0 700" "$rc $(mode /system/etc/empty)"
unit; mkdir -m 700 "$R/system/lost+found"; mod a /system/lost+found/x; eng apply; eng apply
check "lost+found: never opened" "0 700" "$rc $(mode /system/lost+found)"
rm -r "$D/mods/a"; eng apply
check "... nor removed" "0 700" "$rc $(mode /system/lost+found)"
exit $fail
