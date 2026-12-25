#!/bin/sh
# Off-car test of the undo of an apply Android doesn't start with (#628): the engine's list of what
# /system was at the last good start (Undo), and boot.sh putting it back with sh alone when the boot
# guard acted, power cuts at every step included. The real engine and the real boot.sh on a fake
# head unit; hmgapid, getprop, log and the unit's md5 are stand-ins.
# UNIT_SH: the shell boot.sh runs with (mksh is the unit's).
set -e
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
CP=$(mktemp -d)
T=$(mktemp -d)
trap 'rm -rf "${T:?}" "${CP:?}"' EXIT
sh tools/engine-classes.sh "$CP"
R=$T/root
D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
yes_no() { if [ -e "$1" ]; then echo yes; else echo no; fi; }
rec() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$@"; }
FW=kia/daudio/daudio:4.4.2/260507
export HMGAPI_PROPS="ro.build.fingerprint=$FW"
cat > "$T/eng.sh" <<E
#!/bin/sh
export HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us
exec java -cp "$CP" hmgapi.engine.Engine "\$@"
E
eng() { set +e; out=$(sh "$T/eng.sh" "$@" 2>&1); rc=$?; set -e; }

# ---- the unit's commands boot.sh uses that this machine hasn't, and ones that cut the power: with
# $T/cut holding N, the Nth of them kills the undo (its pid is in its lock) instead of running
mkdir -p "$T/bin" "$T/cutbin" "$T/m"
printf '#!/bin/sh\nexec md5sum "$@"\n' > "$T/bin/md5"
printf '#!/bin/sh\ncase $1 in sys.boot_completed) cat "%s/booted" 2>/dev/null ;; ro.build.fingerprint) cat "%s/fw" ;; esac\n' "$T" "$T" > "$T/bin/getprop"
printf '#!/bin/sh\necho "$*" >> "%s/log.calls"\n' "$T" > "$T/bin/log"
printf '#!/bin/sh\necho "$*" >> "%s/label.calls"\n' "$T" > "$T/bin/chcon"
printf '#!/bin/sh\necho "$1 ${2#%s}" >> "%s/owner.calls"\n' "$R" "$T" > "$T/bin/chown"
chmod +x "$T"/bin/*
for c in cp mv rm sync chmod cat; do
    real=$(command -v $c)
    cat > "$T/cutbin/$c" <<E
#!/bin/sh
n=\$(/bin/cat $T/cut 2>/dev/null || echo 0)
if [ "\$n" -gt 0 ]; then
    n=\$((n - 1)); echo \$n > $T/cut
    [ \$n -gt 0 ] || { kill -9 \$(/bin/cat $R/dev/.hmgapi-undo/pid); exit 137; }
fi
exec $real "\$@"
E
done
chmod +x "$T"/cutbin/*
cat > "$T/hmgapid" <<E
#!/bin/sh
echo "\$*" >> $T/hmgapid.calls
case "\$1" in
    vehicle) printf 'gear.park 1\npower logic_on\nparked 1\n' ;;
    remount) [ ! -f $T/no-remount ] ;;
    engine) shift; [ -f $T/no-dalvik ] && { echo "CANNOT LINK EXECUTABLE"; exit 1; }; exec sh $T/eng.sh "\$@" ;;
esac
E
chmod +x "$T/hmgapid"

# ---- a fake head unit: a library, a program and an xml (stock); mods a and b
for i in stock a a2; do echo "library $i" > "$T/m/lib.$i"; done
echo "stock tool" > "$T/m/tool"; echo "stock xml" > "$T/m/zz"
m5() { md5sum < "$1" | cut -c1-32; }
SYS() { (cd "$R" && find system -type f ! -name hmgapid | LC_ALL=C sort | while read -r f; do echo "$(ls -l "$f" | cut -c1-10) $(m5 "$f") $f"; done); }
mod() {   # mod <id> <changes>
    d=$D/mods/$1; mkdir -p "$d/patches/ev6" "$d/files"
    printf '{"id": "%s", "version": "1.0.0"}\n' "$1" > "$d/mod.json"
    printf '{"cars": {"CVEV.USA.": "ev6"}, "changes": [%s]}\n' "$2" > "$d/patches.json"
    : > "$d/patches/ev6/stock"
}
boot() {   # boot <n>: the power was off; Android not up yet
    echo "boot-$1" > "$R/proc/sys/kernel/random/boot_id"
    rm -rf "${R:?}/dev"; mkdir -p "$R/dev"
    echo 1 > "$D/hook/starts"; : > "$T/booted"
}
unit() {   # a fresh unit
    [ ! -d "$D/state" ] || rm -rf "$D/state/undo"   # ends a watch the last one left
    rm -rf "${R:?}"
    rm -f "$T/hmgapid.calls" "$T/no-dalvik" "$T/no-remount" "$T/cut" "$T/log.calls" "$T/owner.calls" "$T/label.calls"
    mkdir -p "$R/system/lib" "$R/system/bin" "$R/system/etc" "$R/data/dalvik-cache" "$R/proc/sys/kernel/random" \
        "$D/mods" "$D/settings" "$D/hook" "$D/public" "$D/state"
    printf 'ro.build.product=CVEV.USA.0000.V015\n' > "$R/system/build.prop"
    cp "$T/m/lib.stock" "$R/system/lib/libtest.so"; chmod 644 "$R/system/lib/libtest.so"
    cp "$T/m/tool" "$R/system/bin/tool"; chmod 750 "$R/system/bin/tool"
    cp "$T/m/zz" "$R/system/etc/zz.xml"; chmod 644 "$R/system/etc/zz.xml"
    printf '/system/bin/tool 0 2000 u:object_r:system_file:s0\n' > "$R/meta.txt"
    cp "$T/hmgapid" "$R/system/bin/hmgapid"
    cp install/common/boot.sh "$D/boot.sh"
    echo "$FW" > "$T/fw"
    : > "$D/hook/enable"; boot 1
}
A='{"type": "add", "path": "/system/lib/libtest.so", "src": "files/lib", "stock": "any"},
   {"type": "add", "path": "/system/bin/tool", "src": "files/tool", "mode": "755", "stock": "any"},
   {"type": "add", "path": "/system/lib/libnew.so", "src": "files/lib", "stock": "any"}'
mod_a() { mod a "$A"; cp "$T/m/lib.${1:-a}" "$D/mods/a/files/lib"; echo "tool a" > "$D/mods/a/files/tool"; }
mod_b() { mod b '{"type": "add", "path": "/system/etc/zz.xml", "src": "files/zz", "stock": "any"}'; echo "xml b" > "$D/mods/b/files/zz"; }
guard() { echo "boot guard" > "$D/SAFE"; }
BOOT() { : > "$T/hmgapid.calls"; env PATH="$T/bin:$PATH" ROOT="$R" HMGAPI_PARK_POLL=1 HMGAPI_UNDO_POLL=1 HMGAPI_UNDO_GOOD=3 $SH "$D/boot.sh" > "$T/boot.out" 2>&1; }
U() { set +e; out=$(env PATH="$T/bin:$PATH" ROOT="$R" $SH "$D/boot.sh" undo "$@" 2>&1); rc=$?; set -e; }
until_() { n=0; until eval "$1" || [ $n -ge 200 ]; do sleep 0.1; n=$((n + 1)); done; }
calls() { grep -c "^$1" "$T/hmgapid.calls" || :; }

# ---- the list
unit; mod_a; BEFORE=$(SYS)
eng apply
check "apply" 0 $rc
[ $rc = 0 ] || echo "$out"
check "... the journal gone" no "$(yes_no "$D/state/journal.json")"
check "... each file as it was: md5, mode, owner, label, mods (and the copy's name)" \
    "/system/bin/tool $(m5 "$T/m/tool") 750 0 2000 u:object_r:system_file:s0 a|/system/lib/libnew.so absent - - - - a|/system/lib/libtest.so $(m5 "$T/m/lib.stock") 644 0 0 - a|" \
    "$(grep '^file' "$D/state/undo/list" | while read -r f m o u g l c mods p; do echo "$p $m $o $u $g $l $mods"; done | LC_ALL=C sort | tr '\n' '|')"
check "... the boot and the firmware it's from" "boot boot-1|firmware $FW|binds -|" "$(grep -v '^file' "$D/state/undo/list" | tr '\n' '|')"
eng status
has "status: says it isn't proven yet" "unproven 3 file(s) changed since the last good start" "$out"

# ---- Android doesn't start: safe mode by the guard; no Dalvik at all
AFTER=$(SYS)
boot 2; : > "$T/no-dalvik"
BOOT; sleep 1
check "a start the guard hasn't acted on: nothing put back" "$AFTER" "$(SYS)"
guard
until_ '[ -d "$D/state/undone" ]'; until_ 'grep -q ^reboot "$T/hmgapid.calls"'
check "the guard acts in that same boot: every file back as it was, modes too, the added one gone" "$BEFORE" "$(SYS)"
has "... its owner" "0:2000 /system/bin/tool.hmgapi-new" "$(cat "$T/owner.calls")"
has "... its label" "u:object_r:system_file:s0" "$(cat "$T/label.calls")"
check "... /system rw for it, then ro" "remount rw|remount ro|" "$(grep '^remount' "$T/hmgapid.calls" | tr '\n' '|')"
check "... the mod that changed them turned off" yes "$(yes_no "$D/mods/a/.disabled")"
has "... the owner told, in the app" "Android failed to start several times in a row after a change, so HMG-API put the files mods changed on /system back as they were at the last good start, and turned off: a. Something else may have stopped it" "$(cat "$D/public/undone")"
check "... which it can read" "-rw-r--r--" "$(ls -l "$D/public/undone" | cut -c1-10)"
has "... and in HMG-API's log" "-p e -t HMG-API boot: Android failed to start" "$(cat "$T/log.calls")"
check "... one restart" 1 "$(calls reboot)"
check "... safe mode stays on" yes "$(yes_no "$D/SAFE")"

# ---- the next start: no second undo or restart, and the engine's record follows
boot 3; rm "$T/no-dalvik"
BOOT; sleep 1
check "the next start: no second undo" 0 "$(calls remount)"
check "... no second restart" 0 "$(calls reboot)"
check "... the engine put it on its record" "[]" "$(rec "$D/state/files.json" 'list(s["files"])')"
check "... once" no "$(yes_no "$D/state/undone")"
eng status
check "status: every file as recorded" 0 $rc
has "... and what was undone" "undone   Android failed to start" "$out"
eng apply
check "the next apply doesn't put the change back by itself" "0 $BEFORE" "$rc $(SYS)"
check "... and the notice goes" no "$(yes_no "$D/public/undone")"
rm "$D/mods/a/.disabled"; eng apply
check "... the owner turned the mod on again: applied" "$AFTER" "$(SYS)"
check "... safe mode was on already then: noted" yes "$(yes_no "$D/state/undo/was-safe")"
boot 4; BOOT; sleep 1
check "... so it isn't undone for that" "$AFTER" "$(SYS)"
echo "row 6 1" > "$D/hook/tripped"
until_ '[ -d "$D/state/undone" ]'; until_ 'grep -q ^reboot "$T/hmgapid.calls"'
check "... but the guard tripping in safe mode does it" "$BEFORE" "$(SYS)"

# ---- a good start: the undo goes, only after a later kernel boot
unit; mod_a; eng apply; AFTER=$(SYS)
echo 0 > "$D/hook/starts"; echo 1 > "$T/booted"
U proven
check "a good start in the boot the apply ran in: kept (nothing started with its files yet)" "0 yes" "$rc $(yes_no "$D/state/undo/list")"
boot 2; BOOT; sleep 5
check "a start that hasn't booted: kept" yes "$(yes_no "$D/state/undo/list")"
echo 1 > "$T/booted"; sleep 5
check "... Android up, the wrapper still counting it as failed: kept" yes "$(yes_no "$D/state/undo/list")"
echo 0 > "$D/hook/starts"
until_ '[ ! -d "$D/state/undo" ]'
check "... booted: the undo and its copies gone" no "$(yes_no "$D/state/undo")"
guard; boot 3; BOOT; sleep 1
check "the guard acting later: nothing undone" "$AFTER 0" "$(SYS) $(calls reboot)"
rm "$D/SAFE"; mod_b; eng apply; boot 4; rm "$D/hook/enable"
BOOT; echo 1 > "$T/booted"
until_ '[ ! -d "$D/state/undo" ]'
check "hooks off (nothing counts starts): Android up is a good start" no "$(yes_no "$D/state/undo")"

# ---- several applies, no good start in between: back to the last good start
unit; mod_a; eng apply; mod_a a2; mod_b; eng apply
check "a second apply: still one copy a file, the first" "library stock" \
    "$(cat "$D/state/undo/files/$(grep libtest.so "$D/state/undo/list" | { read -r x m o u g l c mods p; echo "$c"; })")"
boot 2; guard; BOOT
check "the guard acts: both undone" "$BEFORE" "$(SYS)"
check "... both mods off" "yes yes" "$(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled")"
unit; mod_a; eng apply; boot 2; U proven; AFTER=$(SYS)
mod_b; eng apply; boot 3; guard; BOOT
check "only what changed since: a proven mod's files stay" "$AFTER" "$(SYS)"
check "... and it stays on" "no yes" "$(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled")"
eng status
check "... its record too" "0 ['/system/bin/tool', '/system/lib/libnew.so', '/system/lib/libtest.so']" "$rc $(rec "$D/state/files.json" 'sorted(s["files"])')"

# ---- a bind goes back with the files; one alone counts too
unit; mod a '{"type": "bind", "src": "files/x", "target": "/sbin/adbd", "service": "adbd"}'; echo x > "$D/mods/a/files/x"
eng apply
check "a bind alone: listed" "binds a" "$(grep '^binds' "$D/state/undo/list")"
boot 2; guard; BOOT
check "... undone" "|yes" "$(cat "$D/state/binds.txt")|$(yes_no "$D/mods/a/.disabled")"
check "... before this start's binds" 0 "$(calls binds)"

# ---- not when it can't be right
unit; mod_a; eng apply; AFTER=$(SYS); boot 2; guard; echo other/firmware > "$T/fw"; BOOT
check "another firmware since: nothing put back, and the copies go" "$AFTER no" "$(SYS) $(yes_no "$D/state/undo")"
unit; mod_a; eng apply; : > "$D/mods/a/.disabled"; eng apply; rm "$D/mods/a/.disabled"; boot 2; guard; BOOT; sleep 1
check "the files are back already: no undo, no restart, the mod stays as it is" "no 0 no" "$(yes_no "$D/state/undo") $(calls reboot) $(yes_no "$D/mods/a/.disabled")"
unit; mod_a; eng apply; mod_b; eng restore
check "engine restore: stock is never undone" "0 no $BEFORE" "$rc $(yes_no "$D/state/undo") $(SYS)"
unit; mod_a; eng apply; AFTER=$(SYS)
mkdir -p "$R/proc/77"; echo "app_process hmgapi.engine.Engine apply" > "$R/proc/77/cmdline"; echo "apply 77" > "$D/state/engine.lock"
U guard
check "an engine at work: not now" "2 $AFTER no" "$rc $(SYS) $(yes_no "$R/dev/.hmgapi-undo")"
rm "$R/proc/77/cmdline"; : > "$T/no-remount"; U guard
check "/system won't remount: not now" "2 $AFTER" "$rc $(SYS)"
rm "$T/no-remount"; mkdir -p "$R/dev/.hmgapi-install"; echo 77 > "$R/dev/.hmgapi-install/pid"
echo "sh /data/hmgapi/uninstall.sh" > "$R/proc/77/cmdline"; : > "$T/hmgapid.calls"; U guard
check "an install or uninstall at work: not now, and /system isn't touched" "2 $AFTER 0" "$rc $(SYS) $(calls remount)"
rm -r "$R/dev/.hmgapi-install" "$R/proc/77/cmdline"; : > "$T/fw"; U guard
check "the firmware can't be read: not now, and the undo stays" "2 $AFTER yes" "$rc $(SYS) $(yes_no "$D/state/undo/list")"
echo "$FW" > "$T/fw"; mkdir -p "$R/dev/.hmgapi-undo" "$R/proc/88"; echo 88 > "$R/dev/.hmgapi-undo/pid"; echo "sh /data/hmgapi/boot.sh undo guard" > "$R/proc/88/cmdline"
U; check "another undo at work: not now" 2 $rc
(sleep 3; rm "$R/proc/88/cmdline") & s=$(date +%s); eng recover
check "... and the engine waits for it" "0 yes" "$rc $([ $(($(date +%s) - s)) -ge 2 ] && echo yes || echo no)"
U; check "by hand, over adb, with no guard: undone" "0 $BEFORE" "$rc $(SYS)"
has "... and says to restart" "Restart the head unit." "$out"
U; check "... again: nothing left to undo" 1 $rc

# ---- copies damaged, /system full
copy() { grep "$1\$" "$D/state/undo/list" | { read -r x m o u g l c mods p; echo "$D/state/undo/files/$c"; }; }
unit; mod_a; eng apply; echo x >> "$(copy libtest.so)"; U guard
check "a saved copy damaged: the stock backup with the same bytes" "0 $BEFORE" "$rc $(SYS)"
unit; mod_a; eng apply; rm "$(copy libtest.so)" "$D/stock/system/lib/libtest.so"; U guard
check "... neither there: that file left, the rest back" "0 library a stock tool no" "$rc $(cat "$R/system/lib/libtest.so") $(cat "$R/system/bin/tool") $(yes_no "$R/system/lib/libnew.so")"
has "... and named" "Not put back (the saved copy is gone or damaged): /system/lib/libtest.so" "$(cat "$D/public/undone")"
eng recover
check "... it stays on the record" "['/system/lib/libtest.so']" "$(rec "$D/state/files.json" 'list(s["files"])')"
unit; mod_a; eng apply
cat > "$T/bin/cp" <<'E'
#!/bin/sh
[ -e "${2%.hmgapi-new}" ] && { echo short > "$2"; exit 1; }
exec /bin/cp "$@"
E
chmod +x "$T/bin/cp"
U guard; rm "$T/bin/cp"
check "/system full: the changed file goes first" "0 $BEFORE" "$rc $(SYS)"
unit; mod_a; eng apply; AFTER=$(cat "$R/system/lib/libtest.so" "$R/system/bin/tool")
cat > "$T/bin/cp" <<'E'
#!/bin/sh
case $2 in *.hmgapi-new) echo short > "$2"; exit 1 ;; esac
exec /bin/cp "$@"
E
chmod +x "$T/bin/cp"
U guard; rm "$T/bin/cp"
check "no copy goes on /system at all: the files there stay, none missing" "2 $AFTER" "$rc $(cat "$R/system/lib/libtest.so" "$R/system/bin/tool")"
U guard; check "... tried again" "0 $BEFORE" "$rc $(SYS)"

# ---- HMG-API's own change set (the base state, home Wi-Fi) isn't a mod: said as what it is
unit; mod_a; eng apply; sed 's/ a \(.*libtest\)/ a,hmgapi \1/' "$D/state/undo/list" > "$T/list"; cp "$T/list" "$D/state/undo/list"; U guard
has "HMG-API's own change went back too: not called a mod that's off" "turned off: a. HMG-API's own Wi-Fi change went back too" "$(cat "$D/public/undone")"

# ---- the engine's record of an undo, cut off or damaged: never in the way of every later command
unit; mod_a; eng apply; U guard; echo '{"files": {' > "$D/state/undone/files.json"; eng restore
check "the good start's record damaged: engine commands go on" "0 no $BEFORE" "$rc $(yes_no "$D/state/undone") $(SYS)"
unit; mod_a; eng apply; boot 2; U proven; AFTER=$(SYS); mod_a a2; eng apply; U guard; rm "$D/state/undone/files.json"; eng recover
check "... or gone (a cut while it was removed): a proven mod's files stay on the record" "0 3 $AFTER" "$rc $(rec "$D/state/files.json" 'len(s["files"])') $(SYS)"

# ---- the power goes at each step of the undo, then once more in the next try: always the same end
unit; mod_a; mod_b; eng apply; cp -Rp "$R" "$T/keep"
i=0; bad=
while :; do
    i=$((i + 1)); rm -rf "${R:?}"; cp -Rp "$T/keep" "$R"; guard
    left=0
    for again in $i $((i % 7 + 1)); do
        rm -rf "${R:?}/dev"; mkdir "$R/dev"
        echo "$again" > "$T/cut"
        (env PATH="$T/cutbin:$T/bin:$PATH" ROOT="$R" $SH "$D/boot.sh" undo guard) > /dev/null 2>&1 || :
        [ "$again" != "$i" ] || [ "$left" != 0 ] || left=$(cat "$T/cut")
        for f in lib/libtest.so bin/tool etc/zz.xml; do   # never part of a file
            case "$(cat "$R/system/$f" 2>/dev/null)" in "library a"|"library stock"|"tool a"|"stock tool"|"xml b"|"stock xml") ;; *) bad="$bad $i:$f" ;; esac
        done
    done
    rm -rf "${R:?}/dev"; mkdir "$R/dev"; echo 0 > "$T/cut"
    U guard
    [ "$(SYS)" = "$BEFORE" ] && [ -e "$D/mods/a/.disabled" ] && [ -e "$D/mods/b/.disabled" ] && [ -s "$D/public/undone" ] \
        && [ ! -d "$D/state/undo" ] && [ -d "$D/state/undone" ] || bad="$bad $i"
    [ "$left" = 0 ] && [ $i -lt 200 ] || break
done 2>/dev/null
check "a power cut at each of the undo's steps, and another in the next try: always the same end" "" "$bad"
check "... (more than 20 steps cut, all of them)" yes "$([ $i -gt 20 ] && [ $i -lt 200 ] && echo yes || echo "$i")"

# ---- the apply itself cut off, Dalvik gone with it (recover can't run): undone the same way
unit; mod_a; eng apply; boot 2; U proven; AFTER=$(SYS)
mod_a a2; export HMGAPI_TEST_FAIL="halt:/system/lib/libtest.so"; eng apply; unset HMGAPI_TEST_FAIL
check "an apply cut off: its journal and the undo are there" "yes yes" "$(yes_no "$D/state/journal.json") $(yes_no "$D/state/undo/list")"
boot 3; U proven
check "... a good start keeps the undo then: the journal's saved copies are in it" "0 yes" "$rc $(yes_no "$D/state/undo/list")"
echo garbage > "$R/system/lib/libtest.so"
boot 4; : > "$T/no-dalvik"; BOOT; guard; until_ '[ -d "$D/state/undone" ]'
check "... undone without the engine" "$AFTER" "$(SYS)"
until_ 'grep -q ^reboot "$T/hmgapid.calls"'; boot 5; rm "$T/no-dalvik"; BOOT; sleep 1
check "... then its journal closed" "no no $AFTER" "$(yes_no "$D/state/journal.json") $(yes_no "$D/state/undone") $(SYS)"
eng status
check "... every file as recorded" 0 $rc

# ---- a trial: the next start undoes it as before (engine recover), with the copy it shares with the undo
unit; mod_a; eng apply; boot 2; U proven; AFTER=$(SYS); mod_a a2; eng apply --trial
check "a trial apply: not proven either" "0 yes" "$rc $(yes_no "$D/state/undo/list")"
boot 3; BOOT; sleep 1
check "... undone at the next start, the mod left on" "$AFTER no" "$(SYS) $(yes_no "$D/mods/a/.disabled")"
check "... one restart" 1 "$(calls reboot)"
echo 0 > "$D/hook/starts"; echo 1 > "$T/booted"; sleep 6
check "... and that start isn't a good one of what went back: the undo waits for the next" yes "$(yes_no "$D/state/undo/list")"
rm -rf "$D/state/undo"   # ends its watch
exit $fail
