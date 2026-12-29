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
# the power off: a start's watch lasts until then, with whatever it runs (the engine: java -cp $CP)
quit() { while pkill -f "$T/" || pkill -f "$CP"; do sleep 0.1; done; }
trap 'quit; rm -rf "${T:?}" "${CP:?}"' EXIT
sh tools/engine-classes.sh "$CP"
R=$T/root
D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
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
# toolbox's ps <name> ($T/server: system_server's pid, a new one at each call with "crash") and Android's pm
cat > "$T/bin/ps" <<E
#!/bin/sh
echo "USER     PID   PPID  VSIZE  RSS     WCHAN    PC         NAME"
[ "\$1" = system_server ] && [ -s "$T/server" ] || exit 0
p=\$(cat "$T/server"); [ "\$p" != crash ] || { p=\$(cat "$T/n" 2>/dev/null || echo 700); p=\$((p + 1)); echo \$p > "$T/n"; }
echo "system    \$p   122   562200 61900 ffffffff 400e2408 S system_server"
E
cat > "$T/bin/pm" <<E
#!/bin/sh
# each call with what boot.sh goes by at that moment: a check that fails says why it was asked
echo "\$* (\$(cat $R/proc/sys/kernel/random/boot_id), up [\$(cat $T/booted)], failed starts [\$(cat $D/hook/starts)], hook: \$(echo \$(ls $D/hook)), dev: \$(echo \$(ls -A $R/dev)))" >> "$T/pm.calls" 2>&1
[ ! -f "$T/no-pm" ] && echo "package:/system/framework/framework-res.apk"
E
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
    vehicle)
        [ ! -f $T/no-gear ] || exit 0
        [ \$# = 2 ] || { printf 'gear.park 1\npower logic_on\nparked 1\n'; exit 0; }
        echo "gear.park \$(cat $T/gear 2>/dev/null || echo 1)" ;;
    reboot) [ ! -f $T/refuse ] || { echo "the next start would run no zygote"; exit 78; } ;;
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
    quit
    echo "boot-$1" > "$R/proc/sys/kernel/random/boot_id"
    rm -rf "${R:?}/dev"; mkdir -p "$R/dev"
    echo 1 > "$D/hook/starts"; : > "$T/booted"
}
unit() {   # a fresh unit
    quit
    rm -rf "${R:?}"
    rm -f "$T/hmgapid.calls" "$T/no-dalvik" "$T/no-remount" "$T/cut" "$T/log.calls" "$T/owner.calls" "$T/label.calls" "$T/server" "$T/no-pm" "$T/pm.calls" "$T/opened" "$T/gear" "$T/no-gear" "$T/refuse"
    mkdir -p "$R/system/lib" "$R/system/bin" "$R/system/etc" "$R/data/dalvik-cache" "$R/proc/sys/kernel/random" \
        "$D/mods" "$D/settings" "$D/hook" "$D/public" "$D/state"
    printf 'ro.build.product=CVEV.USA.0000.V015\n' > "$R/system/build.prop"
    cp "$T/m/lib.stock" "$R/system/lib/libtest.so"; chmod 644 "$R/system/lib/libtest.so"
    cp "$T/m/tool" "$R/system/bin/tool"; chmod 750 "$R/system/bin/tool"
    cp "$T/m/zz" "$R/system/etc/zz.xml"; chmod 644 "$R/system/etc/zz.xml"
    printf '/system/bin/tool 0 2000 u:object_r:system_file:s0\n' > "$R/meta.txt"
    cp "$T/hmgapid" "$R/system/bin/hmgapid"
    cp install/common/boot.sh "$D/boot.sh"
    echo "echo opened >> $T/opened" > "$D/open.sh"
    echo "$FW" > "$T/fw"
    : > "$D/hook/enable"; boot 1
}
A='{"type": "add", "path": "/system/lib/libtest.so", "src": "files/lib", "stock": "any"},
   {"type": "add", "path": "/system/bin/tool", "src": "files/tool", "mode": "755", "stock": "any"},
   {"type": "add", "path": "/system/lib/libnew.so", "src": "files/lib", "stock": "any"}'
mod_a() { mod a "$A"; cp "$T/m/lib.${1:-a}" "$D/mods/a/files/lib"; echo "tool a" > "$D/mods/a/files/tool"; }
mod_b() { mod b '{"type": "add", "path": "/system/etc/zz.xml", "src": "files/zz", "stock": "any"}'; echo "xml b" > "$D/mods/b/files/zz"; }
# the count of failed starts as the unit writes it (zygote.c, the engine): in one piece. With a plain ">" a
# watching boot.sh can read it empty, on a busy machine for longer, and takes that for the guard having acted
starts() { echo "$1" > "$D/hook/starts.new"; mv "$D/hook/starts.new" "$D/hook/starts"; }
guard() { echo "boot guard" > "$D/SAFE"; }
BOOT() { : > "$T/hmgapid.calls"; env PATH="$T/bin:$PATH" ROOT="$R" HMGAPI_PARK_POLL=1 HMGAPI_PARK_TRIES=3 HMGAPI_TEST_SETTLE=${SETTLE:-0} HMGAPI_UNDO_POLL=1 HMGAPI_UNDO_GOOD=3 HMGAPI_UNDO_TRIES=3 HMGAPI_UNDO_IDLE=1 HMGAPI_TEST_STEP=1 HMGAPI_TEST_WATCH=1 $SH "$D/boot.sh" > "$T/boot.out" 2>&1; }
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
check "... and the notice stays: it changed nothing" yes "$(yes_no "$D/public/undone")"
cp "$D/public/undone" "$T/undone"; rm "$D/mods/a/.disabled"; eng apply --installer
check "... an install's own apply keeps it too" "0 $AFTER yes" "$rc $(SYS) $(yes_no "$D/public/undone")"
eng safe off
check "... turning safe mode off takes it away" no "$(yes_no "$D/public/undone")"
guard; eng restore; cp "$T/undone" "$D/public/undone"; eng apply
check "... the owner turned the mod on again: applied, and the notice goes" "$AFTER no" "$(SYS) $(yes_no "$D/public/undone")"
hasnt "... no warning: the guard watches" "WARNING" "$out"
check "... safe mode was on already then: noted" yes "$(yes_no "$D/state/undo/was-safe")"
boot 4; BOOT; sleep 1
check "... so it isn't undone for that" "$AFTER" "$(SYS)"
echo "row 6 1" > "$D/hook/tripped"
until_ '[ -d "$D/state/undone" ]'; until_ 'grep -q ^reboot "$T/hmgapid.calls"'
check "... but the guard tripping in safe mode does it" "$BEFORE" "$(SYS)"
until_ '[ ! -f "$D/hook/tripped" ]'
check "... and the guard counts from 0 again, safe mode still on" "0 no no yes" "$(cat "$D/hook/starts") $(yes_no "$D/hook/tripped") $(yes_no "$D/hook/boot") $(yes_no "$D/SAFE")"
boot 5; BOOT; sleep 1; rm "$D/mods/a/.disabled"; eng apply
check "... so the next try is watched too" "0 $AFTER no" "$rc $(SYS) $(yes_no "$D/state/undo/was-tripped")"
boot 6; echo "row 6 1" > "$D/hook/tripped"; echo "boot-6 3" > "$D/hook/boot"; BOOT
until_ '[ ! -f "$D/hook/tripped" ]'
check "... and undone as well" "$BEFORE 0 no" "$(SYS) $(cat "$D/hook/starts") $(yes_no "$D/hook/boot")"

# ---- the owner told: the app opens once, in P, after the undo's restart and never before it
opened() { echo "$(cat "$T/opened" 2>/dev/null | grep -c .) $(yes_no "$D/state/open-once")"; }   # times, and still to do
undone_() { until_ 'grep -q ^reboot "$T/hmgapid.calls"'; sleep 2; }
unit; : > "$D/state/open-once"; mod_a; eng apply; BOOT; sleep 1; guard; until_ '[ -d "$D/state/undone" ]'; echo 1 > "$T/booted"; undone_
check "undone in the middle of a start, one an install's own open was waiting in: not opened before the restart" "0 yes" "$(opened)"
boot 2; BOOT; sleep 2
check "... after it, Android not up yet: not opened" "0 yes" "$(opened)"
echo 0 > "$T/gear"; echo 1 > "$T/booted"; sleep 3
check "... not in P: not opened" "0 yes" "$(opened)"
echo 1 > "$T/gear"; until_ '[ ! -f "$D/state/open-once" ]'
check "... in P: opened" "1 no" "$(opened)"
boot 3; BOOT; echo 1 > "$T/booted"; sleep 3
check "... once: not at the next start, the guard's safe mode still on" "1 no" "$(opened)"
unit; mod_a; eng apply; boot 2; echo 1 > "$T/booted"; guard; BOOT; undone_
check "undone at the beginning of a start: not opened before the restart" "0 yes" "$(opened)"
boot 3; echo 'echo opened >> "$ROOT/../opened"; exit 1' > "$D/open.sh"; BOOT; echo 1 > "$T/booted"; sleep 4
check "... Android fails again and the app can't be opened: one try a start" "1 yes" "$(opened)"
boot 4; echo 'echo opened >> "$ROOT/../opened"' > "$D/open.sh"; BOOT; echo 1 > "$T/booted"; until_ '[ ! -f "$D/state/open-once" ]'
check "... opened at the next one it can" "2 no" "$(opened)"
unit; mod_a; eng apply; U
check "undone by hand: they know, nothing to open" "0 0 no" "$rc $(opened)"
unit; mod_a; eng apply; mkdir "$D/state/open-once"; U guard
check "the note to open can't be written: undone all the same" "0 $BEFORE" "$rc $(SYS)"
boot 2; BOOT; echo 1 > "$T/booted"; sleep 3
check "... and nothing opens" 0 "$(opened | cut -d' ' -f1)"
# the restart doesn't come by itself: the app opens without it, or it would wait for a start that may be weeks away
unit; mod_a; eng apply; boot 2; guard; : > "$T/no-gear"; BOOT; echo 1 > "$T/booted"
until_ 'grep -q "left to the owner" "$D/public/restart-needed"'; sleep 2
check "the gear can't be read: no restart, and never taken for P" "0 0 yes" "$(calls reboot) $(opened)"
echo 'stock_gear_park() { echo 1; }' > "$D/lib.sh"; until_ '[ ! -f "$D/state/open-once" ]'
check "... the car's own service says P: opened in that same start" "0 1 no" "$(calls reboot) $(opened)"
unit; mod_a; eng apply; boot 2; guard; : > "$T/no-gear"; BOOT; echo 1 > "$T/booted"
until_ 'grep -q "left to the owner" "$D/public/restart-needed"'; boot 3; rm "$T/no-gear"; BOOT; echo 1 > "$T/booted"
until_ '[ ! -f "$D/state/open-once" ]'
check "... nothing says P in that start: opened at one that reads it" "1 no" "$(opened)"
unit; mod_a; eng apply; boot 2; guard; : > "$T/refuse"; BOOT; echo 1 > "$T/booted"; until_ '[ ! -f "$D/state/open-once" ]'
check "hmgapid refuses the restart: opened, and the app says why" "1 no yes" "$(opened) $(yes_no "$D/public/restart-lost")"
unit; mod_a; eng apply; boot 2; guard; : > "$T/refuse"; : > "$T/no-pm"; BOOT; echo 1 > "$T/booted"
until_ '[ -f "$D/public/restart-lost" ]'; sleep 3
check "... Android still coming back from its crashes: the one try waits for it" "0 yes" "$(opened)"
rm "$T/no-pm"; until_ '[ ! -f "$D/state/open-once" ]'
check "... and opens then" "1 no" "$(opened)"
unit; : > "$D/state/open-once"; mod_a; eng apply; echo 1 > "$T/booted"; : > "$T/refuse"; SETTLE=8 BOOT; guard
until_ '[ -f "$D/public/restart-lost" ]'; until_ '[ ! -f "$D/state/open-once" ]'; sleep 9
check "... with an install's own open still waiting: opened once, not by both" "1 no" "$(opened)"
: > "$D/state/open-once"; sleep 3
check "... an install later in that same start: its open left for after its own restart" "1 yes" "$(opened)"
# the guard tripped with nothing to undo: the hooks stay off, so the app opens in this start to say so
unit; boot 2; echo 1 > "$T/booted"; BOOT; sleep 1; echo "row 6 1" > "$D/hook/tripped"; until_ '[ -s "$T/opened" ]'; sleep 2
check "tripped in the middle of a start, nothing to undo: opened once, for the reset" "1 no yes 0" "$(opened) $(yes_no "$D/hook/tripped") $(calls reboot)"
# with something to undo, the undo resets the guard and its restart comes first
unit; mod_a; eng apply; boot 2; echo 1 > "$T/booted"; SETTLE=4 BOOT; sleep 1; guard; echo "row 6 1" > "$D/hook/tripped"; undone_; sleep 4
check "... with a change to undo: not opened before the undo's restart" "0 yes no" "$(opened) $(yes_no "$D/hook/tripped")"
# an apply cut off, rolled back by the engine: its restart closes the app the same way
unit; mod_a; export HMGAPI_TEST_FAIL="halt:/system/lib/libtest.so"; eng apply; unset HMGAPI_TEST_FAIL
boot 2; : > "$D/state/open-once"; echo 1 > "$T/booted"; SETTLE=8 BOOT; undone_; sleep 8
check "an unfinished apply rolled back while an install's own open waits: not opened before that restart" "1 0 yes" "$(calls reboot) $(opened)"
# uninstalled while it waits (uninstall.sh takes the note)
unit; mod_a; eng apply; U guard; boot 2; echo 0 > "$T/gear"; BOOT; echo 1 > "$T/booted"; sleep 2
rm -f "$D/state/open-once"; echo 1 > "$T/gear"; sleep 3
check "the note taken while the open waits for P (an uninstall): not opened" "0 no" "$(opened)"

# ---- the undo cut off before it's done leaves the guard's mark, or the next start wouldn't finish it
unit; mod_a; eng apply; boot 2; guard; echo "row 6 1" > "$D/hook/tripped"; : > "$T/no-remount"; U guard
check "an undo that isn't finished: the guard stays as it is" "2 yes 1" "$rc $(yes_no "$D/hook/tripped") $(cat "$D/hook/starts")"

# ---- one begun by hand and cut off, the hooks off: the next start finishes it before it can count as good
unit; mod_a; mod_b; eng apply; AFTER=$(SYS); rm "$D/hook/enable"; cp -Rp "$R" "$T/keep"
cut_() {   # cut_ <n>: a manual undo with the power going at its nth step
    quit; rm -rf "${R:?}"; cp -Rp "$T/keep" "$R"; echo "$1" > "$T/cut"
    (env PATH="$T/cutbin:$T/bin:$PATH" ROOT="$R" $SH "$D/boot.sh" undo) > /dev/null 2>&1 || :
    left=$(cat "$T/cut"); echo 0 > "$T/cut"
}
i=0; bad=; half=
while :; do
    i=$((i + 1)); cut_ $i 2>/dev/null; rm -f "$T/opened"; now=$(SYS)
    [ "$left" = 0 ] || break
    if [ "$now" != "$BEFORE" ] && [ "$now" != "$AFTER" ]; then [ -n "$half" ] || half=$i; fi
    boot 2; U proven
    [ -s "$D/state/undo/list" ] || [ "$now" = "$AFTER" ] || [ -d "$D/state/undone" ] || bad="$bad $i:dropped"
    U resume
    if [ -d "$D/state/undone" ]; then
        [ "$(SYS) $(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled")" = "$BEFORE yes yes" ] || bad="$bad $i"
    else [ "$now" = "$AFTER" ] && [ "$(SYS)" = "$AFTER" ] || bad="$bad $i:left"; fi
    [ ! -e "$D/state/open-once" ] || bad="$bad $i:opens"
    [ $i -lt 200 ] || break
done
check "by hand, cut off at each of its steps: a good start keeps what it needs, and it's finished" "" "$bad"
check "... (one of them with some files back and some not)" yes "$([ -n "$half" ] && [ $i -gt 20 ] && [ $i -lt 200 ] && echo yes || echo "$half $i")"
cut_ "$half"; echo 812 > "$T/server"; boot 2; echo 1 > "$T/booted"; BOOT; undone_
check "... at the next start, by itself, the hooks off: all back, the mods off, one restart" "$BEFORE yes yes 1" \
    "$(SYS) $(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled") $(calls reboot)"
hasnt "... not told as the boot guard's" "Android failed to start" "$(cat "$D/public/undone")"
boot 3; echo 1 > "$T/booted"; BOOT; sleep 3
check "... and the app isn't opened for it, not after the restart either" "0 no" "$(opened)"
cut_ "$half"; boot 2; mkdir "$R/dev/.hmgapi-undo"; mkdir -p "$R/proc/88"; echo 88 > "$R/dev/.hmgapi-undo/pid"; echo "sh boot.sh undo" > "$R/proc/88/cmdline"
echo 812 > "$T/server"; echo 1 > "$T/booted"; BOOT; sleep 6
check "... one that can't go on yet: the good start doesn't take its copies" yes "$(yes_no "$D/state/undo/list")"
rm "$R/proc/88/cmdline"; undone_
check "... and it's finished later in that start" "$BEFORE" "$(SYS)"
cut_ "$half"; now=$(SYS); rm "$D/state/undo/by-owner"; boot 2; echo 1 > "$T/booted"; BOOT; undone_
check "one the guard began, its mark gone since: finished too, and the app is to open" "$BEFORE yes" "$(SYS) $(yes_no "$D/state/open-once")"
cut_ "$half"; eng apply
check "an apply while an undo isn't finished: goes ahead, and ends it" "0 $AFTER yes no" "$rc $(SYS) $(yes_no "$D/state/undo/list") $(ls "$D/state/undo" | grep -e by-owner -e changed || echo no)"
boot 2; guard; BOOT; undone_
check "... still undone if Android then doesn't start" "$BEFORE" "$(SYS)"
# an update's own apply (--own) leaves the mods' files as they are, so it can't end the undo of those
cut_ "$half"; now=$(m5 "$R/system/lib/libtest.so") CL=$R/system/etc/permissions/android.hardware.wifi.xml
mkdir -p "$R/system/wifi" "$R/system/etc/permissions" "$R/system/onebin/cvev_us"
: > "$R/system/wifi/bcmdhd.ko"; : > "$R/system/wifi/fw_bcmdhd.bin"; : > "$R/system/bin/hostapd"; : > "$R/system/onebin/cvev_us/featurexml.cfg"
echo '<permissions><feature name="com.hkmc.software.wifi.module"/></permissions>' > "$R/system/etc/permissions/com.hkmc.software.wifi.module.xml"
eng apply --own --installer
check "apply --own while an undo isn't finished: HMG-API's own files go in, the undo stays begun" "0 yes yes $now" \
    "$rc $(yes_no "$CL") $(ls "$D/state/undo" | grep -q -e by-owner -e changed && echo yes || echo no) $(m5 "$R/system/lib/libtest.so")"
boot 2; U resume
check "... and is finished at the next start: the mods' files back, both off" "$(m5 "$T/m/lib.stock") $(m5 "$T/m/tool") $(m5 "$T/m/zz") yes yes" \
    "$(m5 "$R/system/lib/libtest.so") $(m5 "$R/system/bin/tool") $(m5 "$R/system/etc/zz.xml") $(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled")"
eng apply --own --installer
check "... HMG-API's own files in again at the next one" "0 yes" "$rc $(yes_no "$CL")"
cut_ "$half"; eng restore
check "a restore while one isn't finished: stock" "0 $BEFORE no" "$rc $(SYS) $(yes_no "$D/state/undo")"
rm -rf "$T/keep"
# off and applied since the last good start: the record doesn't name the files the undo brings back
unit; mod_a; eng apply; boot 2; U proven; PROVEN=$(SYS); : > "$D/mods/a/.disabled"; eng apply
printf '#!/bin/sh\n[ "$1" != "%s" ] || exit 1\nexec /bin/mv "$@"\n' "$D/state/undo" > "$T/bin/mv"; chmod +x "$T/bin/mv"
U; rm "$T/bin/mv"
check "a mod turned off, its files brought back by an undo that isn't finished" "2 $PROVEN" "$rc $(SYS)"
eng restore
check "... a restore knows them: stock" "0 $BEFORE no" "$rc $(SYS) $(yes_no "$D/state/undo")"
# one that can't get to its end (no room for a file), on a unit that starts: that file never leaves /system for
# another try, the tries end, and stock can still be had
unit; mod_a; eng apply; boot 2; U proven; : > "$D/mods/a/.disabled"; eng apply
cat > "$T/bin/cp" <<'E'
#!/bin/sh
case $1 in */undo/files/*) [ "$(cat "$1")" != "library a" ] || { echo short > "$2"; exit 1; } ;; esac
exec /bin/cp "$@"
E
printf '#!/bin/sh\nfor f; do [ "$f" != "%s" ] || echo gone >> "%s"; done\nexec /bin/rm "$@"\n' "$R/system/lib/libtest.so" "$T/gone" > "$T/bin/rm"
chmod +x "$T/bin/cp" "$T/bin/rm"; U
check "no room for one file: by hand, that isn't finished" "2 library stock yes" "$rc $(cat "$R/system/lib/libtest.so") $(yes_no "$D/state/undo/by-owner")"
sed 's/step=30/step=1/' install/common/boot.sh > "$T/boot1.sh"   # (it looks every half a minute after its tries)
cp -Rp "$R" "$T/stuck"; GAVE='grep -qs "hasn.t worked yet" "$T/log.calls"'
up() { rm -f "$T/gone" "$T/log.calls"; starts 0; echo 1 > "$T/booted"; BOOT; }
cp "$T/boot1.sh" "$D/boot.sh"; boot 3; up; until_ "$GAVE"; sleep 1; n1=$(calls "remount rw"); sleep 7
check "... Android up: tried 3 times and once at the start, never with the file away, then left for the next start" "4 4 no yes" \
    "$n1 $(calls "remount rw") $(yes_no "$T/gone") $(yes_no "$D/state/undo/list")"
guard; until_ '[ -e "$T/gone" ]'
check "... the boot guard acting: it goes on with everything it has" yes "$(yes_no "$T/gone")"
quit; rm "$D/SAFE"; eng restore
check "... engine restore: stock" "0 $BEFORE no" "$rc $(SYS) $(yes_no "$D/state/undo")"
again() { quit; rm -rf "${R:?}"; cp -Rp "$T/stuck" "$R"; }
again; cp "$T/boot1.sh" "$D/boot.sh"; guard; boot 3; up; until_ "$GAVE"; rm "$D/SAFE"; sleep 5; n1=$(calls "remount rw"); sleep 9
check "... the guard's mark taken away after its tries: they end too" "$n1" "$(calls "remount rw")"
# the power went with that file away: its only copy is in the undo's folder
again; mv "$R/system/lib/libtest.so" "$D/state/undo/now.$(sed -n 's,^file .* \([0-9]*\) [^ ]* /system/lib/libtest.so$,\1,p' "$D/state/undo/list")"
echo half > "$R/system/lib/libtest.so.hmgapi-new"; eng restore
check "a file taken away to make room when the power went: a restore has it back" "0 $BEFORE no" "$rc $(SYS) $(yes_no "$D/state/undo")"
# ... or a moment later, its saved copy in its place but for the name
again; rm "$T/bin/cp"; printf '#!/bin/sh\n[ -e "$2" ] || [ ! -e "${2%%.hmgapi-new}" ] || case $1 in */undo/files/*) echo short > "$2"; exit 1 ;; esac\nexec /bin/cp "$@"\n' > "$T/bin/cp"
printf '#!/bin/sh\n[ -e "%s" ] || kill -9 $(cat "%s")\n' "$R/system/lib/libtest.so" "$R/dev/.hmgapi-undo/pid" > "$T/bin/sync"; chmod +x "$T/bin/cp" "$T/bin/sync"
U 2>/dev/null; rm "$T/bin/cp" "$T/bin/sync"
check "the power goes with a file away and its saved copy written beside it" "no yes" "$(yes_no "$R/system/lib/libtest.so") $(yes_no "$R/system/lib/libtest.so.hmgapi-new")"
eng restore; check "... a restore has it back all the same" "0 $BEFORE no" "$rc $(SYS) $(yes_no "$D/state/undo")"
# a mod's update half undone: neither stock nor what's on record is there. The app asks for a plan before it applies
unit; mod_a; eng apply; boot 2; U proven; mod_a a2; echo "tool a2" > "$D/mods/a/files/tool"; eng apply; AFTER=$(SYS)
cp "$D/state/undo/files/$(sed -n 's,^file .* \([0-9]*\) [^ ]* /system/bin/tool$,\1,p' "$D/state/undo/list")" "$R/system/bin/tool"
: > "$D/state/undo/by-owner"; REC=$(m5 "$D/state/files.json"); eng plan
check "a mod's update half undone: a plan goes through, and writes nothing" "0 $REC yes" "$rc $(m5 "$D/state/files.json") $(yes_no "$D/state/undo/by-owner")"
# (the stock backup of then was replaced since: the undo's folder has it)
mkdir -p "$D/state/undo/stock/system/bin"; mv "$D/stock/system/bin/tool" "$D/state/undo/stock/system/bin/tool"; echo other > "$D/stock/system/bin/tool"
: > "$D/mods/a/.disabled"; eng plan
has "... with the stock backup of then" "restore  /system/bin/tool (stock)" "$out"; hasnt "... not called damaged" WARNING "$out"
check "... which stays where it is" "other yes" "$(cat "$D/stock/system/bin/tool") $(yes_no "$D/state/undo/stock/system/bin/tool")"
rm "$D/mods/a/.disabled"; eng apply; check "... and the apply after it" "0 $AFTER no" "$rc $(SYS) $(yes_no "$D/state/undo/by-owner")"
: > "$D/mods/a/.disabled"; eng apply; check "... the mod off: stock" "0 $BEFORE" "$rc $(SYS)"
again; cat > "$T/bin/cp" <<'E'
#!/bin/sh
case $1 in */undo/files/*) [ "$(cat "$1")" != "library a" ] || { echo short > "$2"; exit 1; } ;; esac
exec /bin/cp "$@"
E
chmod +x "$T/bin/cp"
# an engine at work the whole time isn't a try
mkdir -p "$R/proc/77"; echo "hmgapi.engine.Engine apply" > "$R/proc/77/cmdline"; echo "apply 77" > "$D/state/engine.lock"
boot 3; up; sleep 17; check "an engine at work: no try, and none used up" "0 no" "$(calls "remount rw") $(yes_no "$T/log.calls")"
rm "$D/state/engine.lock" "$T/bin/cp"; undone_
check "... finished once that one is" "no $PROVEN" "$(yes_no "$D/state/undo") $(SYS)"
quit; rm "$T/bin/rm"
# an undo by hand that isn't finished, and an apply over it that doesn't last: the undo goes on, the mods off
unit; mod_a; mod_b; BEFORE=$(SYS); eng apply; : > "$T/no-remount"; U; rm "$T/no-remount"; cp -p "$D/state/undo/files/$(sed -n 's,^file .* \([0-9]*\) [^ ]* /system/etc/zz.xml$,\1,p' "$D/state/undo/list")" "$R/system/etc/zz.xml"
HALF=$(SYS); marks() { echo "$(yes_no "$D/state/undo/by-owner") $(tail -1 "$D/state/undo/changed" 2>/dev/null)"; }; M=$(marks)
check "an undo by hand, one file back" "yes mod a,b" "$(echo "$M" | sed 's/b,a/a,b/')"
rm -rf "$T/keep"; cp -Rp "$R" "$T/keep"
for i in trial put halt; do
    quit; rm -rf "${R:?}"; cp -Rp "$T/keep" "$R"
    case $i in
        trial) eng apply --trial; check "a trial over it: goes in, and the undo waits" "0 no" "$rc $(yes_no "$D/state/undo/by-owner")" ;;
        *) export HMGAPI_TEST_FAIL="$i:/system/etc/zz.xml"; eng apply; unset HMGAPI_TEST_FAIL ;;
    esac
    [ $i = put ] || { boot 2; eng recover; }
    check "... ($i) taken back: half undone again, and that's known" "$HALF $M" "$(SYS) $(marks)"
    U resume cut
    check "... ($i) then finished, both mods off" "0 $BEFORE yes yes" "$rc $(SYS) $(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled")"
done
quit; rm -rf "${R:?}"; cp -Rp "$T/keep" "$R"; eng apply --trial; eng keep; NOW=$(SYS)
check "... a trial that's kept ends it" "0 no" "$rc $(yes_no "$D/state/undo/changed")"
U resume cut; check "... and a try that was about to begin leaves it alone" "1 $NOW" "$rc $(SYS)"
rm -rf "$T/keep" "$T/stuck"
# /data full (nothing noted but that it began), and the power goes with the files back, the mods still on
unit; mod_a; mod_b; eng apply; mkdir "$D/state/undo/changed.new"
# (the last command before it's called done; not cat, which is mksh's own)
printf '#!/bin/sh\n[ "$2" != "%s" ] || kill -9 $(cat "%s")\nexec /bin/chmod "$@"\n' "$D/public/undone" "$R/dev/.hmgapi-undo/pid" > "$T/bin/chmod"
/bin/chmod +x "$T/bin/chmod"; U 2>/dev/null; rm "$T/bin/chmod" "$D/mods/a/.disabled" "$D/mods/b/.disabled"
check "/data full and the power goes with the files back: it had begun, and isn't done" "$BEFORE yes no" "$(SYS) $(yes_no "$D/state/undo/by-owner") $(yes_no "$D/state/undone")"
boot 2; U resume
check "... finished: every mod it's about is off" "0 yes yes yes" "$rc $(yes_no "$D/mods/a/.disabled") $(yes_no "$D/mods/b/.disabled") $(yes_no "$D/state/undone")"
# a restore that did everything but publish: no undo is left that could bring the mods' files back
unit; mod_a; eng apply; rm -rf "$D/public"; echo > "$D/public"; eng restore
check "a restore that fails after the files are stock: its undo is gone" "$BEFORE no no" "$(SYS) $(yes_no "$D/state/journal.json") $(yes_no "$D/state/undo")"
[ $rc != 0 ] || check "... (it did fail)" "not 0" $rc

# ---- an apply nothing watches: said, never refused
for i in "tripped the boot guard is reset" "disable they're on again" "starts the boot guard is reset" "enable you install HMG-API again with the USB stick"; do
    unit; mod_a
    case $i in enable*) rm "$D/hook/enable" "$D/hook/starts" ;; *) : > "$D/hook/${i%% *}" ;; esac
    eng apply
    check "an apply with the hooks off (hook/${i%% *}): goes in" "0 yes" "$rc $(yes_no "$D/state/undo/list")"
    has "... with a warning" "WARNING: HMG-API's hooks are off, so nothing counts failed starts: if Android doesn't start with this change, HMG-API can't undo it by itself until ${i#* }" "$out"
done

# ---- the watch lasts the whole start: an apply after the boot steps, and a second one
unit; BOOT; sleep 1; mod_a; eng apply; guard
until_ '[ -d "$D/state/undone" ]'
check "an apply after this start's boot steps, then a crash loop: undone in the same start" "$BEFORE" "$(SYS)"
unit; mod_a; eng apply; BOOT; starts 0; echo 1 > "$T/booted"; sleep 5
check "a good start in the apply's own boot: the undo stays" yes "$(yes_no "$D/state/undo/list")"
mod_b; eng apply; guard
until_ '[ -d "$D/state/undone" ]'
check "... and is still watched: a second apply, then a crash loop: undone" "$BEFORE" "$(SYS)"
until_ 'grep -q ^reboot "$T/hmgapid.calls"'; rm -f "$D/boot.sh" "$D/hook/enable"; until_ '! pgrep -f "$D/boot.sh" > /dev/null'
check "... it ends when HMG-API is uninstalled" "" "$(pgrep -f "$D/boot.sh" || :)"

# ---- a good start: the undo goes, only after a later kernel boot
unit; mod_a; eng apply; AFTER=$(SYS)
starts 0; echo 1 > "$T/booted"
U proven
check "a good start in the boot the apply ran in: kept (nothing started with its files yet)" "0 yes" "$rc $(yes_no "$D/state/undo/list")"
boot 2; BOOT; sleep 5
check "a start that hasn't booted: kept" yes "$(yes_no "$D/state/undo/list")"
echo 1 > "$T/booted"; sleep 5
check "... Android up, the wrapper still counting it as failed: kept" yes "$(yes_no "$D/state/undo/list")"
starts 0
until_ '[ ! -d "$D/state/undo" ]'
check "... booted: the undo and its copies gone" no "$(yes_no "$D/state/undo")"
guard; boot 3; BOOT; sleep 1
check "the guard acting later: nothing undone" "$AFTER 0" "$(SYS) $(calls reboot)"
rm "$D/SAFE"; mod_b; eng apply; boot 4; rm "$D/hook/enable"
echo crash > "$T/server"; BOOT; echo 1 > "$T/booted"; sleep 6
check "hooks off (nothing counts starts), system_server a new one each time: a crash loop, kept" yes "$(yes_no "$D/state/undo/list")"
: > "$T/server"; sleep 4
check "... no system_server: kept" yes "$(yes_no "$D/state/undo/list")"
check "... Android not asked while it isn't a good start" "" "$(cat "$T/pm.calls" 2>/dev/null)"
: > "$T/no-pm"; echo 812 > "$T/server"; sleep 6
check "... Android not answering: kept" yes "$(yes_no "$D/state/undo/list")"
rm "$T/no-pm"; until_ '[ ! -d "$D/state/undo" ]'
check "... the same one all along, and Android answers: a good start" no "$(yes_no "$D/state/undo")"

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
check "an engine at work: not now" "3 $AFTER no" "$rc $(SYS) $(yes_no "$R/dev/.hmgapi-undo")"
rm "$R/proc/77/cmdline"; : > "$T/no-remount"; U guard
check "/system won't remount: not now" "2 $AFTER" "$rc $(SYS)"
rm "$T/no-remount"; mkdir -p "$R/dev/.hmgapi-install"; echo 77 > "$R/dev/.hmgapi-install/pid"
echo "sh /data/hmgapi/uninstall.sh" > "$R/proc/77/cmdline"; : > "$T/hmgapid.calls"; U guard
check "an install or uninstall at work: not now, and /system isn't touched" "3 $AFTER 0" "$rc $(SYS) $(calls remount)"
export HMGAPI_UNDO_FOR=78; U guard; unset HMGAPI_UNDO_FOR
check "... nor for another uninstall than the one that asks" "3 $AFTER" "$rc $(SYS)"
cp -Rp "$R" "$T/keep"; export HMGAPI_UNDO_FOR=77; U; unset HMGAPI_UNDO_FOR
check "... but for the uninstall that asks for it itself" "0 $BEFORE" "$rc $(SYS)"
hasnt "... no word of a restart in the middle of it" "Restart the head unit" "$out"
rm -rf "${R:?}"; mv "$T/keep" "$R"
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
guard; U guard; rm "$T/bin/cp"
check "/system full: the changed file goes first" "0 $BEFORE" "$rc $(SYS)"
unit; mod_a; eng apply; AFTER=$(cat "$R/system/lib/libtest.so" "$R/system/bin/tool")
cat > "$T/bin/cp" <<'E'
#!/bin/sh
case $1 in */undo/files/*|*/stock/*) echo short > "$2"; exit 1 ;; esac
exec /bin/cp "$@"
E
chmod +x "$T/bin/cp"; cp "$T/bin/cp" "$T/full-cp"
guard; U guard; rm "$T/bin/cp"
check "no saved copy fits on /system at all: the files there stay, none missing" "2 $AFTER" "$rc $(cat "$R/system/lib/libtest.so" "$R/system/bin/tool")"
U guard; check "... tried again" "0 $BEFORE" "$rc $(SYS)"
unit; mod_a; eng apply; AFTER=$(cat "$R/system/lib/libtest.so" "$R/system/bin/tool"); cp "$T/full-cp" "$T/bin/cp"
cat > "$T/bin/rm" <<E
#!/bin/sh
/bin/rm "\$@"
[ "\$2" != "$R/system/lib/libtest.so" ] || kill -9 \$(/bin/cat "$R/dev/.hmgapi-undo/pid")
E
chmod +x "$T/bin/rm"; guard; U guard 2>/dev/null; rm "$T/bin/rm"
check "... the power goes while a file makes room for its saved copy" "no" "$(yes_no "$R/system/lib/libtest.so")"
rm -rf "$R/dev/.hmgapi-undo"; U guard; rm "$T/bin/cp"
check "... still no room in the next try: that file is there again" "2 $AFTER" "$rc $(cat "$R/system/lib/libtest.so" "$R/system/bin/tool")"
U guard; check "... and with room: undone" "0 $BEFORE" "$rc $(SYS)"
# /data full: the note of what was found changed can't be written
unit; mod_a; eng apply; mkdir "$D/state/undo/changed.new"; U guard
check "/data full: undone all the same, the mod off" "0 $BEFORE yes" "$rc $(SYS) $(yes_no "$D/mods/a/.disabled")"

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
        && [ -f "$D/state/open-once" ] && [ ! -d "$D/state/undo" ] && [ -d "$D/state/undone" ] || bad="$bad $i"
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

# ---- a file changed outside HMG-API, and built on again by an apply that is then undone: its stock backup comes back
CFG="$R/system/etc/cfg"
mod_c() { mod c '{"type": "lines", "path": "/system/etc/cfg", "add": ["mod c"], "stock": "any"}'; }
rebased() { echo "stock" > "$CFG"; chmod 644 "$CFG"; mod_c; eng apply; boot 2; U proven; }   # mod c proven
unit; rebased; check "a mod's line in a config file, proven" "stock|mod c|" "$(tr '\n' '|' < "$CFG")"
echo "other version" > "$CFG"; mod_a; eng apply
check "the file rewritten outside, then an apply: built on as found" "0 other version|mod c| other version" "$rc $(tr '\n' '|' < "$CFG") $(cat "$D/stock/system/etc/cfg")"
boot 3; U guard; eng recover
check "... undone: as it was found, and the stock backup the record names is back" "0 other version stock" "$rc $(cat "$CFG") $(cat "$D/stock/system/etc/cfg")"
eng restore --force
check "... so restore --force can take it back to stock" "0 stock" "$rc $(cat "$CFG")"
unit; rebased; : > "$D/mods/c/.disabled"; eng apply
check "the other way round: the mod off and applied" "0 stock" "$rc $(cat "$CFG")"
echo "other version" > "$CFG"; rm "$D/mods/c/.disabled"; eng apply; eng apply
check "... the file rewritten outside, the mod on and applied" "0 other version|mod c| other version" "$rc $(tr '\n' '|' < "$CFG") $(cat "$D/stock/system/etc/cfg")"
boot 3; U guard; eng restore
check "... undone, then a plain restore: stock" "0 stock no" "$rc $(cat "$CFG") $(yes_no "$D/state/undone")"

# ---- a restore cut off, then the undo of another mod's change: the restore's own files stay the journal's
unit; mod_b; eng apply; boot 2; U proven; AFTER=$(SYS); mod_a; eng apply
export HMGAPI_TEST_FAIL="halt:/system/lib/libtest.so"; eng restore; unset HMGAPI_TEST_FAIL
check "a restore cut off: the proven mod's file is stock already" "stock xml yes" "$(cat "$R/system/etc/zz.xml") $(yes_no "$D/state/journal.json")"
boot 3; U guard; eng recover
check "... undone, then recovered: it's the mod's again, as recorded" "0 $AFTER no" "$rc $(SYS) $(yes_no "$D/state/journal.json")"
eng status; check "... nothing changed by the record" 0 $rc
# ... an app: its apk stock, its odex not yet. Restored after that, neither may be taken for stock
unit; mkdir -p "$R/system/app" "$D/stock/system/app"
echo "stock apk" > "$D/stock/system/app/T.apk"; echo "stock odex" > "$D/stock/system/app/T.odex"
echo "mod apk" > "$R/system/app/T.apk"; echo "mod odex" > "$R/system/app/T.odex"; chmod 644 "$R"/system/app/T.*
python3 - "$D/state/files.json" "$D/stock/system/app/T.apk" "$D/stock/system/app/T.odex" "$R/system/app/T.apk" <<'E'
import hashlib, json, sys
m = [hashlib.md5(open(f, 'rb').read()).hexdigest() for f in sys.argv[2:]]
json.dump({"files": {"/system/app/T.apk": {"stock": m[0], "odex": m[1], "result": m[2], "mods": ["t"], "app": True}}, "settings": {}}, open(sys.argv[1], 'w'))
E
mkdir -p "$D/state/undo/files"; cp "$D/state/files.json" "$D/state/undo/files.json"; : > "$D/state/undo/binds.txt"
cp "$R/system/etc/zz.xml" "$D/state/undo/files/0"
echo "boot boot-1
firmware $FW
binds -
file $(m5 "$T/m/zz") 644 0 0 - 0 z /system/etc/zz.xml" > "$D/state/undo/list"; echo "xml z" > "$R/system/etc/zz.xml"
export HMGAPI_TEST_FAIL="halt:/system/app/T.apk"; eng restore; unset HMGAPI_TEST_FAIL
cp "$D/stock/system/app/T.apk" "$R/system/app/T.apk"   # cut between the two
check "an app's restore cut between apk and odex" "yes stock apk mod odex" "$(yes_no "$D/state/journal.json") $(cat "$R/system/app/T.apk") $(cat "$R/system/app/T.odex")"
boot 2; U guard; eng recover
check "... the undo, then recover: both the mod's again" "0 mod apk mod odex stock xml" "$rc $(cat "$R/system/app/T.apk") $(cat "$R/system/app/T.odex") $(cat "$R/system/etc/zz.xml")"
eng restore
check "... and the next restore gives both their stock" "0 stock apk stock odex" "$rc $(cat "$R/system/app/T.apk") $(cat "$R/system/app/T.odex")"

# ---- an app of which only one file went back in an undo that isn't finished: a restore still writes both.
# was/now: whether the mod changed it at the last good start, and since (its record then and now)
for i in "was apk" "was odex" "now apk" "now odex"; do
    unit; mkdir -p "$R/system/app" "$D/stock/system/app" "$D/state/undo/files"
    for f in apk odex; do echo "stock $f" > "$D/stock/system/app/T.$f"; echo "mod $f" > "$T/m/T.$f"; done
    printf '{"files": {"/system/app/T.apk": {"stock": "%s", "odex": "%s", "result": "%s", "mods": ["t"], "app": true}}, "settings": {}}\n' \
        "$(m5 "$D/stock/system/app/T.apk")" "$(m5 "$D/stock/system/app/T.odex")" "$(m5 "$T/m/T.apk")" > "$T/m/app.json"
    case $i in
        was*) old=$T/m/T new=$D/stock/system/app/T; cp "$T/m/app.json" "$D/state/undo/files.json"; echo '{"files": {}, "settings": {}}' > "$D/state/files.json" ;;
        now*) old=$D/stock/system/app/T new=$T/m/T; cp "$T/m/app.json" "$D/state/files.json"; echo '{"files": {}, "settings": {}}' > "$D/state/undo/files.json" ;;
    esac
    cp "$new.apk" "$new.odex" "$R/system/app/"; cp "$old.${i#* }" "$R/system/app/"
    cp "$old.apk" "$D/state/undo/files/0"; cp "$old.odex" "$D/state/undo/files/1"; chmod 644 "$R"/system/app/T.*
    : > "$D/state/undo/binds.txt"; : > "$D/state/undo/by-owner"
    printf 'boot boot-1\nfirmware %s\nbinds -\nfile %s 644 0 0 - 0 t /system/app/T.apk\nfile %s 644 0 0 - 1 t /system/app/T.odex\n' \
        "$FW" "$(m5 "$old.apk")" "$(m5 "$old.odex")" > "$D/state/undo/list"
    eng restore
    check "an app half undone (its mod on $i back): a restore gives both their stock" "0 stock apk stock odex no" \
        "$rc $(cat "$R/system/app/T.apk") $(cat "$R/system/app/T.odex") $(yes_no "$D/state/undo")"
done

# ---- a file whose copy of the last good start is damaged, changed twice since and the second apply cut off: the undo
# can't put it back, but that apply's journal can put back what was there before it
echo "library a3" > "$T/m/lib.a3"
unit; mod_a; eng apply; boot 2; U proven; mod_a a2; eng apply
mod_a a3; export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT
echo x >> "$D/state/undo/files/$(sed -n 's,^file .* \([0-9]*\) [^ ]* /system/lib/libtest.so$,\1,p' "$D/state/undo/list")"
boot 3; guard; U guard
check "a file's copy damaged, an apply cut off: the undo leaves that file" "0 library a3 library a" "$rc $(cat "$R/system/lib/libtest.so" "$R/system/lib/libnew.so" | tr '\n' ' ' | sed 's/ $//')"
eng recover
check "... and recover puts it back from the journal" "0 library a2 no" "$rc $(cat "$R/system/lib/libtest.so") $(yes_no "$D/state/journal.json")"
eng status; check "... as recorded" 0 $rc

# ---- the apply's journal damaged: recover goes by the undo's list
cut_apply() { export HMGAPI_TEST_FAIL="halt:/system/lib/libtest.so"; eng apply; unset HMGAPI_TEST_FAIL; }
damage() { echo '{"trial": fal' > "$D/state/journal.json"; }
unit; mod_a; cut_apply; damage; eng recover
check "an apply cut off, its journal damaged: every file back all the same" "0 $BEFORE no no" "$rc $(SYS) $(yes_no "$D/state/journal.json") $(yes_no "$D/state/journal.bad.json")"
has "... said, so that boot.sh restarts" "unfinished apply rolled back" "$out"
unit; mod_a; cut_apply; damage; AFTER=$(SYS)
sed 's/^firmware .*/firmware other/' "$D/state/undo/list" > "$T/list"; cp "$T/list" "$D/state/undo/list"; eng recover
check "... but not by one of another firmware" "0 $AFTER yes" "$rc $(SYS) $(yes_no "$D/state/journal.bad.json")"
has "... and where the copies are is said" "its saved copies in state/undo/files/" "$out"
unit; mod_b; eng apply; boot 2; U proven; mod_a; eng apply
export HMGAPI_TEST_FAIL="halt:/system/lib/libtest.so"; eng restore; unset HMGAPI_TEST_FAIL
damage; eng recover
check "... a restore's journal damaged: its files aren't in the list, so the journal is kept, set aside" "0 yes" "$rc $(yes_no "$D/state/journal.bad.json")"

# ---- an apply cut off that had put a staged update in: the version before it comes back, turned off
unit; mod_a; eng apply; boot 2; U proven; AFTER=$(SYS)
cp -R "$D/mods/a" "$T/a1"; mod_a a2; sed 's/1.0.0/2.0.0/' "$T/a1/mod.json" > "$D/mods/a/mod.json"; cut_apply
mkdir -p "$D/previous" "$D/pending"; mv "$T/a1" "$D/previous/a"   # as Catalog.stagedIn leaves it
python3 - "$D/state/journal.json" <<'E'
import json, sys
j = json.load(open(sys.argv[1])); j["staged"] = ["a"]; json.dump(j, open(sys.argv[1], "w"))
E
rm -rf "$T/keep"; cp -Rp "$R" "$T/keep"
boot 3; U guard; eng recover
check "a staged update in a cut-off apply, undone: the version before it, off as said" "0 $AFTER 1.0.0 yes 2.0.0" \
    "$rc $(SYS) $(rec "$D/mods/a/mod.json" 's["version"]') $(yes_no "$D/mods/a/.disabled") $(rec "$D/pending/a/mod.json" 's["version"]')"
quit; rm -rf "${R:?}"; mv "$T/keep" "$R"; damage; eng recover
check "... with its journal damaged: the version before it, on" "0 $AFTER 1.0.0 no" "$rc $(SYS) $(rec "$D/mods/a/mod.json" 's["version"]') $(yes_no "$D/mods/a/.disabled")"

# ---- a trial: the next start undoes it as before (engine recover), with the copy it shares with the undo
unit; mod_a; eng apply; boot 2; U proven; AFTER=$(SYS); mod_a a2; eng apply --trial
check "a trial apply: not proven either" "0 yes" "$rc $(yes_no "$D/state/undo/list")"
boot 3; BOOT; sleep 1
check "... undone at the next start, the mod left on" "$AFTER no" "$(SYS) $(yes_no "$D/mods/a/.disabled")"
check "... one restart" 1 "$(calls reboot)"
starts 0; echo 1 > "$T/booted"; sleep 6
check "... and that start isn't a good one of what went back: the undo waits for the next" yes "$(yes_no "$D/state/undo/list")"
exit $fail
