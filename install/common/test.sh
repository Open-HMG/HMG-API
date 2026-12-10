#!/bin/sh
# Off-car test of install/common/lib.sh (the boot hook) against a fake root.
# UNIT_SH: the shell to run it with (an ARM busybox ash is closest to the unit's mksh).
set -e
cd "$(dirname "$0")"
SH=${UNIT_SH:-sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
mkdir -p "$T/system/etc" "$T/bin" "$T/bak"
printf '#!/bin/sh\n[ -f "$1" ] || exit 1\nset -- $(md5sum "$1"); echo "$1 $2"\n' > "$T/bin/md5"; chmod +x "$T/bin/md5"   # the unit's md5
L() { env PATH="$T/bin:$PATH" ROOT="$T" $SH -c ". $PWD/lib.sh; $*"; }
LM() { L "$@"; }
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"; chmod 755 "$T/system/etc/install-recovery.sh"
printf 'echo qb stock\n# NEMESIS_QB_HOOK\nnemesis watchdog\n' > "$T/system/etc/qb_runtime.sh"
IR=$(md5sum < "$T/system/etc/install-recovery.sh"); QB=$(md5sum < "$T/system/etc/qb_runtime.sh")

L hook_add /system/etc/install-recovery.sh top
check "block after the first line" "# HMGAPI_HOOK begin (HMG-API: starts hmgapid. HMG-API's uninstall removes this block.)" "$(sed -n 2p "$T/system/etc/install-recovery.sh")"
check "still ends with exit 0" "exit 0" "$(tail -1 "$T/system/etc/install-recovery.sh")"
check "NEMESIS lines kept" "1" "$(grep -c 'nemesis watchdog' "$T/system/etc/install-recovery.sh")"
check "stays executable" "yes" "$([ -x "$T/system/etc/install-recovery.sh" ] && echo yes)"
L hook_add /system/etc/install-recovery.sh top
check "adding twice keeps one block" "1" "$(grep -c 'HMGAPI_HOOK begin' "$T/system/etc/install-recovery.sh")"
L hook_add /system/etc/qb_runtime.sh end
check "qb block at the end" "# HMGAPI_HOOK end" "$(tail -1 "$T/system/etc/qb_runtime.sh")"
check "qb not made executable" "no" "$([ -x "$T/system/etc/qb_runtime.sh" ] && echo yes || echo no)"
sh -n "$T/system/etc/install-recovery.sh" && echo "ok    hooked script parses" || { echo "FAIL  hooked script syntax"; fail=1; }

L hook_remove /system/etc/install-recovery.sh
L hook_remove /system/etc/qb_runtime.sh
check "install-recovery.sh back byte for byte" "$IR" "$(md5sum < "$T/system/etc/install-recovery.sh")"
check "qb_runtime.sh back byte for byte" "$QB" "$(md5sum < "$T/system/etc/qb_runtime.sh")"

rm "$T/system/etc/install-recovery.sh"
L hook_add /system/etc/install-recovery.sh top
check "created when missing" "yes" "$([ -x "$T/system/etc/install-recovery.sh" ] && grep -q HMGAPI_CREATED "$T/system/etc/install-recovery.sh" && echo yes)"
L hook_remove /system/etc/install-recovery.sh
check "created file removed again" "no" "$([ -e "$T/system/etc/install-recovery.sh" ] && echo yes || echo no)"

# every line written back as it is: echo expanded backslashes in both mksh (the unit) and dash,
# and "\c" ended the output (the line cut short, the next joined to it: an unclosed quote)
# (in $SH, and in mksh when it's installed: its print -r is what the unit uses)
bs_checks() {
    B=$T/system/etc/bs.sh
    printf '#!/system/bin/sh\nV="x\\cY"; echo ok\nP="a\\\\b"\nE="\\x1b[1;31m\\n\\t\\0101"\n  indented\\\n-n\n-e\nexit 0\n' > "$B"; chmod 755 "$B"
    BS=$(md5sum < "$B")
    L hook_add /system/etc/bs.sh top
    check "[$SH] backslashes: block in once" "1" "$(grep -c 'HMGAPI_HOOK begin' "$B")"
    check "[$SH] ... the file minus the block is the file as it was" "$BS" "$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    check "[$SH] ... the line with backslash-c whole" 'V="x\cY"; echo ok' "$(grep -F 'V="x' "$B")"
    sh -n "$B" && echo "ok    ... still parses" || { echo "FAIL  ... backslash script syntax"; fail=1; }
    L hook_add /system/etc/bs.sh top
    check "[$SH] ... adding again: one block, nothing else changed" "1|$BS" "$(grep -c 'HMGAPI_HOOK begin' "$B")|$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    L hook_remove /system/etc/bs.sh
    check "[$SH] ... hook_remove: back byte for byte" "$BS" "$(md5sum < "$B")"
    L hook_add /system/etc/bs.sh end
    check "[$SH] ... at the end too" "$BS" "$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    L hook_remove /system/etc/bs.sh
    check "[$SH] ... and back" "$BS" "$(md5sum < "$B")"
    printf 'A="\\\\"\nB="\\c"' > "$B"   # no newline at the end: the block goes after one
    L hook_add /system/etc/bs.sh end
    check "[$SH] no last newline: one added, nothing else changed" "$(printf 'A="\\\\"\nB="\\c"\n' | md5sum)" "$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    rm -f "$B"
    # nothing to write lines with that keeps them as they are: the file is left as it is
    printf 'echo qb stock\n' > "$B"; BS=$(md5sum < "$B")
    env PATH="$T/bin:$PATH" ROOT="$T" $SH -c ". $PWD/lib.sh; hook_line() { return 1; }; hook_add /system/etc/bs.sh end" && r=0 || r=$?
    check "[$SH] no faithful copy: hook_add fails, file untouched, no work files" "1|$BS|bs.sh" "$r|$(md5sum < "$B")|$(ls "$T/system/etc" | grep bs)"
    # a copy that changes a line (a shell's echo): caught before the file is replaced
    env PATH="$T/bin:$PATH" ROOT="$T" $SH -c ". $PWD/lib.sh; hook_line() { echo \"\$1x\"; }; hook_add /system/etc/bs.sh end" && r=0 || r=$?
    check "[$SH] a copy that changes lines: hook_add fails, file untouched" "1|$BS|bs.sh" "$r|$(md5sum < "$B")|$(ls "$T/system/etc" | grep bs)"
    rm -f "$B"
}
bs_checks
if [ "${SH##*/}" != mksh ] && command -v mksh >/dev/null 2>&1; then
    SH0=$SH; SH=mksh; bs_checks; SH=$SH0
else
    echo "skip  backslashes in mksh (no mksh here)"
fi
# bash as sh (Fedora and others): its echo leaves backslashes as they are, so hook_line
# needs its third way there
if [ "${SH##*/}" != bash ] && command -v bash >/dev/null 2>&1; then
    SH0=$SH; SH=bash; bs_checks; SH=$SH0
else
    echo "skip  backslashes in bash (no bash here, or it already ran as sh)"
fi

# hook_restore (the uninstall): the install's backup byte for byte, for a stock file the
# shell can't write back exactly (backslashes, as the EV6's qb_runtime.sh has; no newline
# at the end), as long as nothing else changed the file since
Q=$T/system/etc/qb_runtime.sh
printf 'RED="\\x1b[1;31m"\necho "a\\nb\\\\c"\nnemesis watchdog' > "$Q"
cp "$Q" "$T/bak/qb"; QS=$(md5sum < "$Q")
L hook_add /system/etc/qb_runtime.sh end
check "hook_restore: the block is in" "1" "$(grep -c 'HMGAPI_HOOK begin' "$Q")"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/qb" && r=0 || r=$?
check "hook_restore: backslashes and no last newline: the backup's bytes back" "0|$QS" "$r|$(md5sum < "$Q")"
check "... no work files left" "qb" "$(ls "$T/bak" | tr '\n' ' ' | sed 's/ $//')"
check "... mode kept (not executable)" "no" "$([ -x "$Q" ] && echo yes || echo no)"
L hook_add /system/etc/qb_runtime.sh end
echo "something else's line" >> "$Q"; QC=$(md5sum < "$Q")
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/qb" && r=0 || r=$?
check "hook_restore: changed by something else since: left alone (hook_remove's)" "1|$QC" "$r|$(md5sum < "$Q")"
L hook_remove /system/etc/qb_runtime.sh
check "... hook_remove takes the block out, the other line kept" "0|1" "$(grep -c HMGAPI_HOOK "$Q" || true)|$(grep -c "something else's line" "$Q")"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/qb" && r=0 || r=$?
check "hook_restore: no block in the file: nothing to do" "1" "$r"
cp "$T/bak/qb" "$Q"; L hook_add /system/etc/qb_runtime.sh end
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/none" && r=0 || r=$?
check "hook_restore: no backup: not restored" "1" "$r"
cp "$Q" "$T/bak/hooked"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/hooked" && r=0 || r=$?
check "hook_restore: a backup that has the block itself is never put back" "1" "$r"
: > "$T/bak/absent"; : > "$T/bak/absent.absent"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/absent" && r=0 || r=$?
check "hook_restore: the file wasn't there at install: not restored (hook_remove deletes it)" "1" "$r"
printf 'echo qb stock\n# NEMESIS_QB_HOOK\nnemesis watchdog\n' > "$Q"

# hook-check.sh at boot: a NEMESIS install or update rewrites install-recovery.sh as a whole
D=$T/data/hmgapi
mkdir -p "$D"; cp lib.sh "$D/"; echo "version 1.0.0" > "$D/installed.txt"
HC() { env PATH="$T/bin:$PATH" ROOT="$T" $SH "$PWD/hook-check.sh" 2>&1; }
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"; chmod 755 "$T/system/etc/install-recovery.sh"
L hook_add /system/etc/install-recovery.sh top
L hook_add /system/etc/qb_runtime.sh end
IRH=$(md5sum < "$T/system/etc/install-recovery.sh"); QBH=$(md5sum < "$T/system/etc/qb_runtime.sh")
o=$(HC)
check "hook-check: both hooks there: nothing changed, nothing said" "|$IRH|$QBH" "$o|$(md5sum < "$T/system/etc/install-recovery.sh")|$(md5sum < "$T/system/etc/qb_runtime.sh")"
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"   # what a NEMESIS update writes
o=$(HC)
check "hook-check: install-recovery.sh rewritten: the block put back after the first line" "# HMGAPI_HOOK begin (HMG-API: starts hmgapid. HMG-API's uninstall removes this block.)" "$(sed -n 2p "$T/system/etc/install-recovery.sh")"
check "... as HMG-API's install puts it (same bytes)" "$IRH" "$(md5sum < "$T/system/etc/install-recovery.sh")"
check "... qb_runtime.sh left alone" "$QBH" "$(md5sum < "$T/system/etc/qb_runtime.sh")"
check "... said in install.log" "1" "$(grep -c 'boot hook put back in /system/etc/install-recovery.sh' "$D/install.log")"
check "... no lock left" "no" "$([ -e "$D/state/hook-check.pid" ] && echo yes || echo no)"
L hook_remove /system/etc/qb_runtime.sh
HC > /dev/null
check "hook-check: qb_runtime.sh lost it: put back at the end" "$QBH" "$(md5sum < "$T/system/etc/qb_runtime.sh")"
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"
rm "$D/installed.txt"
HC > /dev/null
check "hook-check: HMG-API not installed: nothing put back" "0" "$(grep -c HMGAPI_HOOK "$T/system/etc/install-recovery.sh")"
echo "version 1.0.0" > "$D/installed.txt"
if [ -f /proc/self/cmdline ]; then   # hook-check tells one is running from /proc/<pid>/cmdline, as on the unit
    cp "$(command -v sleep)" "$T/hook-check"; "$T/hook-check" 30 & sp=$!   # stands in for one already running
    echo $sp > "$D/state/hook-check.pid"
    HC > /dev/null
    check "hook-check: another one running: this one does nothing" "0" "$(grep -c HMGAPI_HOOK "$T/system/etc/install-recovery.sh")"
    kill $sp 2>/dev/null; wait $sp 2>/dev/null || true
else
    echo "skip  hook-check: another one running (no /proc here)"
fi
echo 999999 > "$D/state/hook-check.pid"
HC > /dev/null
check "hook-check: a stale lock (after a restart) doesn't stop it" "1" "$(grep -c 'HMGAPI_HOOK begin' "$T/system/etc/install-recovery.sh")"

# install_lock (lib.sh): one install or uninstall at a time
L="$T/dev/.hmgapi-install"
IL() { env ROOT="$T" LOG="$T/lock.log" $SH -c ". $PWD/lib.sh; install_lock; $1"; }
rm -rf "$L"
IL "echo held \$(cat $L/pid)" > "$T/lock.out" && r=0 || r=$?
check "install_lock: free: taken" "0 yes" "$r $(grep -q '^held [0-9]' "$T/lock.out" && echo yes)"
check "... and given back when the script exits" "no" "$([ -d "$L" ] && echo yes || echo no)"
printf 'sleep 5\n' > "$T/install.sh"
$SH "$T/install.sh" & hp=$!
sleep 0.3
if grep -q install.sh /proc/$hp/cmdline 2>/dev/null; then
    mkdir -p "$L"; echo $hp > "$L/pid"
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "install_lock: another install running: refused" "75" "$r"
    check "... saying so, and nothing ran" "yes no" "$(grep -q 'another HMG-API install or uninstall is running' "$T/lock.out" && echo yes) $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    check "... its lock left alone" "$hp" "$(cat "$L/pid")"
else
    echo "skip  install_lock: another install running (no /proc here)"
fi
kill $hp 2>/dev/null || true; wait $hp 2>/dev/null || true
mkdir -p "$L"; echo 999999 > "$L/pid"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: a holder that's gone (a run cut off): taken over" "0 yes" "$r $(grep -q 'got in' "$T/lock.out" && echo yes)"
if [ -d /proc/self ]; then
    # just taken by another run that hasn't written its pid yet: read again, then refused
    printf 'sleep 5\n' > "$T/install.sh"; $SH "$T/install.sh" & hp=$!
    rm -rf "$L"; mkdir -p "$L"; (sleep 0.3; echo $hp > "$L/pid") &
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "install_lock: taken a moment ago, no pid yet: read again, refused" "75 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    kill $hp 2>/dev/null || true; wait 2>/dev/null || true
else
    echo "skip  install_lock: taken a moment ago (no /proc here)"
fi
# taking a stale lock over (#478, isaacwisdom): run A finds it stale; before A's takeover,
# run B (alive) has taken it over. A must stop, B keeps it, and the lock is never gone in
# between, so a third run C can't get in either. A mkdir that hands the lock to B first.
if [ -d /proc/self ]; then
    printf 'sleep 5\n' > "$T/install.sh"; $SH "$T/install.sh" & hp=$!
    mkdir -p "$T/mkbin"; printf '#!/bin/sh\ncase "$1" in */take) [ -e "%s/mk.done" ] || { echo %s > "%s/pid"; : > "%s/mk.done"; } ;; esac\nexec %s "$@"\n' \
        "$T" "$hp" "$L" "$T" "$(command -v mkdir)" > "$T/mkbin/mkdir"; chmod 755 "$T/mkbin/mkdir"
    rm -rf "$L" "$T/mk.done"; mkdir -p "$L"; echo 999999 > "$L/pid"
    env PATH="$T/mkbin:$PATH" ROOT="$T" LOG="$T/lock.log" $SH -c ". $PWD/lib.sh; install_lock; echo got in" > "$T/lock.out" 2>&1 && r=0 || r=$?
    check "install_lock: a stale lock another run took over meanwhile: refused" "75 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    check "... the other run keeps it, never moved or removed" "$hp yes" "$(cat "$L/pid" 2>/dev/null) $([ -d "$L" ] && echo yes)"
    check "... no take/ left behind" "no" "$([ -d "$L/take" ] && echo yes || echo no)"
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "... and a third run is refused too" "75 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    kill $hp 2>/dev/null || true; wait $hp 2>/dev/null || true
    rm -rf "$L" "$T/mk.done" "$T/mkbin"
else
    echo "skip  install_lock: a stale lock taken over meanwhile (no /proc here)"
fi
# another run is taking a stale lock over right now (its take/ is there, its marker its pid): refused, left alone
if [ -d /proc/self ]; then
    printf 'sleep 5\n' > "$T/install.sh"; $SH "$T/install.sh" & hp=$!
    rm -rf "$L"; mkdir -p "$L/take/$hp"; echo 999999 > "$L/pid"
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "install_lock: a takeover in progress: refused" "75 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    check "... told to wait" "yes" "$(grep -q 'just started' "$T/lock.out" && echo yes)"
    check "... the lock and its take/ left alone" "999999 yes" "$(cat "$L/pid") $([ -d "$L/take/$hp" ] && echo yes)"
    kill $hp 2>/dev/null || true; wait $hp 2>/dev/null || true
else
    echo "skip  install_lock: a takeover in progress (no /proc here)"
fi
# a take/ left by a run cut off midway (its marker's pid gone): waiting won't help, a restart does
rm -rf "$L"; mkdir -p "$L/take/999998"; echo 999999 > "$L/pid"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: a take/ left by a run that was cut off: refused" "75 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
check "... saying a restart clears it" "yes" "$(grep -q 'restart the head unit' "$T/lock.out" && echo yes)"
check "... left as it is" "999999 yes" "$(cat "$L/pid") $([ -d "$L/take/999998" ] && echo yes)"
# a run that stops removes only its own take/: another run's marker in it keeps it there
rm -rf "$L"; mkdir -p "$L/take/999998"
env ROOT="$T" $SH -c ". $PWD/lib.sh; lock_untake" && r=0 || r=$?
check "lock_untake: another run's take/ (its marker) stays" "1 yes" "$r $([ -d "$L/take/999998" ] && echo yes)"
mkdir "$L/take/self"; env ROOT="$T" $SH -c ". $PWD/lib.sh; mv \"\$INSTALL_LOCK/take/self\" \"\$INSTALL_LOCK/take/\$\$\"; rmdir \"\$INSTALL_LOCK/take/999998\"; lock_untake" && r=0 || r=$?
check "lock_untake: its own (only its marker in it): removed" "0 no" "$r $([ -d "$L/take" ] && echo yes || echo no)"
# the lock given back while this run reads it (no pid, then no folder): one more try gets it
rm -rf "$L"; mkdir -p "$L"; (sleep 0.3; rm -rf "$L") &
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
wait 2>/dev/null || true
check "install_lock: a lock given back while read: taken on the next try" "0 yes" "$r $(grep -q 'got in' "$T/lock.out" && echo yes)"
# a lock with no pid even after reading again: never taken over (a restart clears /dev)
rm -rf "$L"; mkdir -p "$L"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: a lock with no pid: refused" "75 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
check "... saying a restart clears it" "yes" "$(grep -q 'restart the head unit' "$T/lock.out" && echo yes)"
check "... left as it is" "yes no" "$([ -d "$L" ] && echo yes) $([ -e "$L/pid" ] && echo yes || echo no)"
rm -rf "$L"
# /dev can't be written: says the lock couldn't be taken (not "another install")
mkdir -p "$T/ro"; : > "$T/ro/dev"
env ROOT="$T/ro" LOG="$T/lock.log" $SH -c ". $PWD/lib.sh; install_lock; echo got in" > "$T/lock.out" 2>&1 && r=0 || r=$?
check "install_lock: no lock folder possible: refused" "1 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
check "... saying the lock couldn't be taken" "yes" "$(grep -q "couldn't take the install lock" "$T/lock.out" && echo yes)"
rm -rf "$T/ro"
mkdir -p "$L"; echo $$ > "$L/pid"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: its pid now another process (not an installer): taken over" "0" "$r"
rm -rf "$L"
# stock_gear_park (lib.sh): the gear from the car's system service, no map needed, only on a
# build whose automotive.odex is on GEAR_BUILDS (transaction 36 checked from its stock files)
mkdir -p "$T/gb" "$T/system/framework"
echo "a checked build's framework" > "$T/system/framework/automotive.odex"
GOOD=$(md5sum < "$T/system/framework/automotive.odex" | cut -c1-32)
GP() { rm -f "$T/gb/args"; printf '#!/bin/sh\necho "$*" > %s/gb/args\n%s\n' "$T" "$1" > "$T/gb/service"; chmod +x "$T/gb/service"
    env ROOT="$T" GEAR_BUILDS="${2-x $GOOD y}" PATH="$T/gb:$T/bin:$PATH" $SH -c ". $PWD/lib.sh; stock_gear_park"; }
check "stock_gear_park: in P" "1" "$(GP "echo \"Result: Parcel(00000000 00000001   '........')\"")"
check "... asks com.hkmc.micom.system for transaction 36" "call com.hkmc.micom.system 36" "$(cat "$T/gb/args")"
check "stock_gear_park: not in P" "0" "$(GP "echo \"Result: Parcel(00000000 00000000   '........')\"")"
check "stock_gear_park: the service not there: no reading" "" "$(GP "echo \"Result: Parcel(fffffffe ffffffb6 '........')\"")"
check "stock_gear_park: service fails: no reading" "" "$(GP "exit 1")"
check "stock_gear_park: a build not checked: no reading" "" "$(GP "echo \"Result: Parcel(00000000 00000001   '........')\"" "0123456789abcdef0123456789abcdef")"
check "... and the service isn't called at all (36 could be another method there)" "no" "$([ -f "$T/gb/args" ] && echo yes || echo no)"
rm "$T/system/framework/automotive.odex"
check "stock_gear_park: no framework file: no reading, no call" "|no" "$(GP "echo \"Result: Parcel(00000000 00000001   '........')\"")|$([ -f "$T/gb/args" ] && echo yes || echo no)"
check "the shipped list holds the US EV6 260903 build (from its map)" "1" "$(. ./lib.sh; echo "$GEAR_BUILDS" | grep -c fd4b72063da9bbd799b4cbe14319468b)"
rm -rf "$T/gb"
# nemesis_installed / hmgapi_on_unit (lib.sh): the 2.0 install gate's two questions
NI() { env ROOT="$T/ni" $SH -c ". $PWD/lib.sh; $1 && echo yes || echo no"; }
rm -rf "$T/ni"; mkdir -p "$T/ni/system/bin" "$T/ni/system/xbin" "$T/ni/system/app" "$T/ni/data/hmgapi"
printf '\177ELFstock' > "$T/ni/system/bin/app_process"
check "gate: a stock unit: no NEMESIS, no HMG-API" "no no" "$(NI nemesis_installed) $(NI hmgapi_on_unit)"
: > "$T/ni/system/xbin/nemesis"
check "gate: NEMESIS's binary: installed" "yes" "$(NI nemesis_installed)"
check "... the stop says to uninstall NEMESIS with its Manager first" "yes" "$(NI nemesis_stop | grep -q 'uninstall NEMESIS first with NEMESIS Manager (Wipe NEMESIS)' && echo yes)"
rm "$T/ni/system/xbin/nemesis"; : > "$T/ni/system/app/NEMESIS.apk"
check "gate: NEMESIS's app: installed" "yes" "$(NI nemesis_installed)"
rm "$T/ni/system/app/NEMESIS.apk"
mv "$T/ni/system/bin/app_process" "$T/ni/system/bin/app_process.real"
printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec /system/bin/app_process.real "$@"\n' > "$T/ni/system/bin/app_process"
check "gate: NEMESIS's LivePatch script at app_process: installed" "yes" "$(NI nemesis_installed)"
check "... the stop names the leftover script, not NEMESIS" "yes no" "$(NI nemesis_stop | grep -q 'LivePatch script is still at /system/bin/app_process' && echo yes) $(NI nemesis_stop | grep -q 'NEMESIS is installed' && echo yes || echo no)"
check "... HMG-API not on it (stock .real)" "no" "$(NI hmgapi_on_unit)"
printf '\177ELFwrapper app_process.hmgapi-stock' > "$T/ni/system/bin/app_process.real"
check "gate: HMG-API's wrapper in .real, its stock copy gone (#397, before the restart): HMG-API on the unit" "yes" "$(NI hmgapi_on_unit)"
printf '\177ELFstock' > "$T/ni/system/bin/app_process.real"; : > "$T/ni/data/hmgapi/installed.txt"
check "gate: HMG-API's install record: on the unit" "yes" "$(NI hmgapi_on_unit)"
mkdir -p "$T/ni/data/local/tmp/nemesis"; : > "$T/ni/data/local/tmp/nemesis/nemesis"
rm -f "$T/ni/system/bin/app_process" "$T/ni/data/hmgapi/installed.txt"; mv "$T/ni/system/bin/app_process.real" "$T/ni/system/bin/app_process"
check "gate: only the factory slot's file (/data/local/tmp/nemesis): not NEMESIS" "no" "$(NI nemesis_installed)"

# boot.sh: an apply that was cut off (or a trial) is rolled back, then one restart. A
# recover that fails part-way keeps its journal, so restarting on it would loop.
mkdir -p "$T/system/bin"
cat > "$T/system/bin/hmgapid" <<EOF
#!/bin/sh
echo "\$*" >> "$T/hmgapid.calls"
[ "\$1 \$2" = "engine recover" ] || exit 0
cat "$T/recover.out"
exit \$(cat "$T/recover.rc")
EOF
chmod +x "$T/system/bin/hmgapid"
BOOT() { rm -f "$T/hmgapid.calls"; : > "$D/state/journal.json"; printf '%s\n' "$1" > "$T/recover.out"; echo "$2" > "$T/recover.rc"; env ROOT="$T" $SH "$PWD/boot.sh" > "$T/boot.out" 2>&1; wait; }
calls() { [ ! -f "$T/hmgapid.calls" ] || tr '\n' '|' < "$T/hmgapid.calls"; }
BOOT "rolled back /system/app/A.apk
unfinished apply rolled back" 0
check "boot: an unfinished apply rolled back: one restart" "engine recover|reboot|" "$(calls)"
BOOT "trial undone" 0
check "boot: a waiting trial undone: one restart" "engine recover|reboot|" "$(calls)"
BOOT "nothing to recover" 0
check "boot: nothing rolled back: no restart" "engine recover|" "$(calls)"
BOOT "rolled back /system/app/A.apk
engine error: java.io.IOException: No space left on device" 1
check "boot: recover failed part-way (journal kept): no restart, or it would restart at every start" "engine recover|" "$(calls)"
check "... and boot.log says so" "1" "$(grep -c "recover didn't finish" "$T/boot.out")"
rm -f "$D/state/journal.json"; rm -f "$T/hmgapid.calls"
env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1; wait
check "boot: no journal: recover isn't run" "" "$(calls)"
# apps an apply stopped and never started again (a power cut mid-apply): once Android is up, release-held
mkdir -p "$T/fakebin"; printf '#!/bin/sh\necho 1\n' > "$T/fakebin/getprop"; chmod +x "$T/fakebin/getprop"
echo com.example.gpm > "$D/state/held.txt"; rm -f "$T/hmgapid.calls"
env ROOT="$T" PATH="$T/fakebin:$PATH" $SH "$PWD/boot.sh" > /dev/null 2>&1
n=0; until grep -q release-held "$T/hmgapid.calls" 2>/dev/null || [ $n -ge 50 ]; do sleep 0.1; n=$((n + 1)); done
check "boot: apps left held: engine release-held once Android is up (no recover without a journal)" "engine release-held|" "$(calls)"
rm -f "$D/state/held.txt"
# Recovery media may replace the on-unit uninstaller only at equal/newer
# precedence. An unknown recorded or payload version keeps the on-unit script.
mkdir -p "$T/payload"
: > "$T/on-unit-uninstall.sh"
while read pv iv expected; do
    echo "$pv" > "$T/payload/VERSION"
    echo "version $iv" > "$T/installed.txt"
    got=no
    if L payload_uninstaller_ok "$T/payload" "$T/installed.txt" "$T/on-unit-uninstall.sh"; then got=yes; fi
    check "payload $pv vs installed $iv: use payload" "$expected" "$got"
done <<'VERSIONS'
1.1.0 1.1.0 yes
1.1.0 1.1.1 no
1.1.1 1.1.0 yes
1.1.0 2.0.0 no
2.0.0 1.9.9 yes
1.10.0 1.9.0 yes
1.1.10 1.1.9 yes
1.1.0 1.1.0-rc.10 yes
1.1.0-rc.10 1.1.0 no
1.1.0-rc.9 1.1.0-rc.10 no
1.1.0-rc.10 1.1.0-rc.9 yes
1.1.0-beta.2 1.1.0-alpha.99 yes
1.1.0-beta.2 1.1.0-rc.1 no
1.1.0+build.1 1.1.0+build.2 yes
1.1.0-test.1 1.1.0 no
1.1.0 1.1.0-test.1 no
1.1.0-rc.01 1.1.0-rc.1 no
9999999999.0.0 1.1.0 no
1.1 1.1.0 no
VERSIONS
rm "$T/payload/VERSION"
got=no
if L payload_uninstaller_ok "$T/payload" "$T/installed.txt" "$T/on-unit-uninstall.sh"; then got=yes; fi
check "missing payload version: keep on-unit uninstaller" no "$got"
rm "$T/on-unit-uninstall.sh"
got=no
if L payload_uninstaller_ok "$T/payload" "$T/installed.txt" "$T/on-unit-uninstall.sh"; then got=yes; fi
check "missing on-unit uninstaller: allow recovery without version comparison" yes "$got"
exit $fail
