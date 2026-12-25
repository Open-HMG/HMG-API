#!/bin/sh
# EH: a printf format for the smallest ARM ELF32 binary in one piece (lib.sh is_runnable): the
# 52-byte header and one 84-byte loaded segment. The stand-ins' own text follows it.
EH='\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000\001\000\000\000\000\000\000\000\064\000\000\000\000\000\000\000\000\000\000\000\064\000\040\000\001\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\124\000\000\000\005\000\000\000\000\020\000\000'
# Off-car test of the USB-entry agent (install/usbentry/matagent), on a fake head unit with
# stand-ins for the unit's own commands. These are the guards that decide whether a bad
# stick, a damaged payload or a car out of P is survivable, so they are worth checking
# somewhere that is not a car.
#   install/usbentry/test.sh
# UNIT_SH: the shell to run the agent with (an ARM busybox ash is closest to the unit's mksh).
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
# The agent writes the trigger with `echo -n` (the unit's mksh has no printf). macOS's /bin/sh is
# bash with xpg_echo on, which prints "-n" instead: run the agent with bash there.
[ -z "${UNIT_SH:-}" ] && [ "$(uname)" = Darwin ] && SH=bash
AGENT=$PWD/install/usbentry/matagent
OLDPWD_LIB=$PWD/install/common/lib.sh
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] shouldn't be in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }

# A fake unit: the paths the agent uses, a staged payload, and stand-ins for the commands
# it calls. setup [install.sh exit code]
setup() {
    T=$(mktemp -d); export T
    R=$T/root; M=$R/data/local/tmp/MAT; S=$T/stick
    mkdir -p "$M" "$R/data/property" "$R/data/hmgapi/public" "$R/data/hmgapi/hook" "$R/dev" "$R/cache" "$T/bin" "$S" "$T/payload"
    # the hooks on, as an install and good starts leave them
    : > "$R/data/hmgapi/hook/enable"; echo 0 > "$R/data/hmgapi/hook/starts"
    # the payload the stick carries: a stub install.sh whose exit code the test picks
    echo "${1:-0}" > "$T/rc"
    cat > "$T/payload/install.sh" <<'EOF'
#!/bin/sh
echo "install.sh ran: source=$HMGAPI_SOURCE payload=$1 recovery=$HMGAPI_RECOVERY_ARMED" >> "$T/install.calls"
[ -e "$T/root/storage/upgrade/HMGAPI-usbentry.done" ] && echo "mark still there" >> "$T/install.calls"
cat "$T/log-extra" 2>/dev/null
exit $(cat "$T/rc")
EOF
    echo 1.1.0-test > "$T/payload/VERSION"
    echo "stub" > "$T/payload/MANIFEST"
    echo "stub hmgapid" > "$T/payload/hmgapid"
    # the real lib.sh (the agent asks its zygote_lost before saying "restart"), and a unit whose
    # next start runs a zygote: a stock app_process
    cp "$OLDPWD_LIB" "$T/payload/lib.sh"
    mkdir -p "$R/system/bin"; printf "$EH"'stock' > "$R/system/bin/app_process"
    (cd "$T/payload" && tar -cf - . | gzip -9 > "$M/payload.tgz")
    PMD5=$(md5sum < "$M/payload.tgz" | cut -c1-32)
    # the agent as tools/mkusbentry.py stamps it
    sed -e "s/@VERSION@/1.1.0-test/" -e "s/@PAYLOAD_MD5@/$PMD5/" -e "s/@MODE@/${MODE:-install}/" "$AGENT" > "$T/matagent"
    # stand-ins. getprop: boot_completed 1 (Android up) unless the test says otherwise;
    # the ADB-over-network switch from ADBTCP.
    cat > "$T/bin/getprop" <<'EOF'
#!/bin/sh
case "$1" in
    sys.boot_completed) echo "${BOOTED:-1}" ;;
    persist.service.adb.tcp.enable) echo "${ADBTCP:-0}" ;;
    *) echo "" ;;
esac
EOF
    # the unit's toolbox ifconfig: one argument reads (and exits 255 with no address, printing
    # "Cannot assign requested address"), two write
    cat > "$T/bin/ifconfig" <<'EOF'
#!/bin/sh
A=$T/eth0.addr
if [ $# = 1 ]; then
    [ -s "$A" ] || { echo "eth0: Cannot assign requested address"; exit 255; }
    echo "eth0: ip $(cat "$A") mask 255.255.255.0 flags [up broadcast running]"; exit 0
fi
echo "$@" >> "$T/ifconfig.calls"
case "$2" in 0.0.0.0) : > "$A" ;; *) echo "$2" > "$A" ;; esac
EOF
    printf '#!/bin/sh\necho "$@" >> "$T/am.calls"\n' > "$T/bin/am"
    cat > "$T/bin/pm" <<'EOF'
#!/bin/sh
case "$1" in
    path) [ -f "$T/entry" ] && echo "package:/data/app/$2-1.apk"; exit 0 ;;
    uninstall) [ -f "$T/pm-fail" ] && { echo Failure; exit 0; }; rm -f "$T/entry" ;;
esac
echo "$@" >> "$T/pm.calls"
echo Success
EOF
    cat > "$T/bin/md5" <<'MD5'
#!/bin/sh
# the unit's toolbox md5: any number of files, "<md5>  <path>" each (two spaces, toolbox/md5.c, as
# md5sum), an error on stderr and no line for one it can't read
exec md5sum "$@"
MD5
    printf '#!/bin/sh\necho "uid=0(root) gid=0(root)"\n' > "$T/bin/id"
    printf '#!/bin/sh\nexit 0\n' > "$T/bin/chown"
    printf '#!/bin/sh\necho stub-date\n' > "$T/bin/date"
    printf '#!/bin/sh\nexec tar "$@"\n' > "$T/bin/bsdtar"
    # the unit's gzip: no combined options ("-dc" is taken for a file name), as on a stock EV6
    cat > "$T/bin/gzip" <<'EOF'
#!/bin/sh
for a in "$@"; do case "$a" in -??*) echo "$a: No such file or directory" >&2; exit 1 ;; esac; done
exec /bin/gzip "$@"
EOF
    # dumpsys: the progress screen in the activity stack unless the test says the owner closed it
    cat > "$T/bin/dumpsys" <<'EOF'
#!/bin/sh
[ "$1 $2" = "activity activities" ] || exit 0
echo "  Running activities (most recent first):"
[ -e "$T/screen-closed" ] || echo "      Run #0: ActivityRecord{41c2b3e8 u0 hmgapi.app/.ProgressActivity t12}"
echo "      Run #1: ActivityRecord{41a07c10 u0 com.android.launcher3/.Launcher t1}"
EOF
    chmod +x "$T/bin"/* "$T/matagent"
    # HMGAPI_MISC: no BCB to read (recovery_armed). Waits and settles cut to nothing.
    RUN="env PATH=$T/bin:$PATH ROOT=$R HMGAPI_MISC=$T/no-misc HMGAPI_SETTLE=0 HMGAPI_WAIT=2 \
         HMGAPI_ETH0_WAIT=0 HMGAPI_LOG_WAIT=5 HMGAPI_USB_DIRS=$S"
    printf 'mat' > "$R/data/property/persist.sys.swverify"
    # a stick in the port is not empty: it carries the packages and the unit's marker
    echo "HMG-API: the head unit read this stick." > "$S/HMGAPI-usbentry-ready.txt"
}
run() { out=$($RUN $SH "$T/matagent" 2>&1); rc=$?; }
# a second start in the same boot keeps the lock; a new boot clears /dev (tmpfs)
newboot() { rm -rf "$R/dev/.hmgapi-usbentry"; printf 'mat' > "$R/data/property/persist.sys.swverify"; }
teardown() { rm -rf "$T"; }
staged() { [ -e "$M/matagent" ] || [ -e "$M/payload.tgz" ] && echo yes || echo no; }
calls() { grep -c "install.sh ran" "$T/install.calls" 2>/dev/null || echo 0; }

echo "a payload that installs"
setup 0
run
check "install.sh ran once" 1 "$(calls)"
has "... as the USB-entry route" "source=usbentry" "$(cat "$T/install.calls")"
check "the trigger is gone" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
check "the staged files are cleaned up" no "$(staged)"
has "the owner is told to restart once more" "head unit once more" "$(cat "$T/am.calls")"
has "the setup app is removed" "uninstall hmgapi.entry" "$(cat "$T/pm.calls")"
check "a log is kept where the app finds it" yes "$([ -s "$R/data/hmgapi/usbentry.log" ] && echo yes || echo no)"
teardown

echo "init starts the agent twice in one boot (the property loads twice)"
setup 0
run; run
check "install.sh still ran only once" 1 "$(calls)"
teardown

echo "a payload damaged on the way in"
setup 0
echo "rubbish" >> "$M/payload.tgz"
run
check "install.sh never ran" 0 "$(calls)"
has "... and says the files arrived damaged" "arrived damaged" "$(cat "$T/am.calls")"
check "... the trigger is still gone" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
check "... the staged files are cleaned up" no "$(staged)"
teardown

echo "the car isn't in P (install.sh exit 75)"
setup 75
run
check "the trigger is set again, so the next restart retries" mat "$(cat "$R/data/property/persist.sys.swverify" 2>/dev/null)"
check "... as a file init accepts (no trailing newline)" 3 "$(wc -c < "$R/data/property/persist.sys.swverify" | tr -d ' ')"
has "... and says to shift to P and restart" "isn't in P" "$(cat "$T/am.calls")"
teardown

echo "an install that fails for another reason"
setup 1
run
has "says it didn't finish" "didn't finish" "$(cat "$T/am.calls")"
check "the log is put on the stick for the owner to send" yes "$([ -s "$S/HMGAPI-usbentry.log" ] && echo yes || echo no)"
check "the trigger is NOT set again (it would fail the same way)" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
teardown

echo "an install that fails on a build HMG-API hasn't checked"
setup 1
echo "app_process md5 abc isn't a known stock build" > "$T/log-extra"
run
has "says so, rather than a plain failure" "hasn't checked your car's software build" "$(cat "$T/am.calls")"
teardown

echo "an install refused because NEMESIS is there"
setup 1
echo "HMG-API isn't installed alongside NEMESIS" > "$T/log-extra"
run
has "says to remove NEMESIS first" "Wipe NEMESIS" "$(cat "$T/am.calls")"
teardown

# each NEMESIS case's line (lib.sh nemesis_stop) has the plain one's words: its own toast, not that
echo "NEMESIS with an older HMG-API on it: 1.1.0 before the wipe (#397)"
setup 1
echo "Update HMG-API to 1.1.0 before you wipe NEMESIS: HMG-API 1.0.2 is on this unit, ... NEMESIS is installed on this unit, and HMG-API isn't installed alongside NEMESIS, so nothing was changed." > "$T/log-extra"
run
has "says to update to 1.1.0 before the wipe" "Update HMG-API to 1.1.0 before you wipe NEMESIS" "$(cat "$T/am.calls")"
hasnt "... not to uninstall NEMESIS first" "Uninstall NEMESIS first" "$(cat "$T/am.calls")"
teardown
setup 1
echo "... HMG-API from an earlier release is on this unit too, and the wipe uninstalls it: if it's older than 1.1.0, update it to 1.1.0 first (... HMG-API isn't installed alongside NEMESIS ...)" > "$T/log-extra"
run
has "an older HMG-API whose release can't be read: 1.1.0 before the wipe too" "Update HMG-API to 1.1.0 before you wipe NEMESIS" "$(cat "$T/am.calls")"
teardown

echo "NEMESIS's LivePatch script left"
setup 1
echo "NEMESIS's LivePatch script is still at /system/bin/app_process (left from an earlier NEMESIS removal), and HMG-API isn't installed alongside NEMESIS, so nothing was changed." > "$T/log-extra"
run
has "its own toast" "NEMESIS's LivePatch script is still on this unit" "$(cat "$T/am.calls")"
hasnt "... not to uninstall NEMESIS first" "Uninstall NEMESIS first" "$(cat "$T/am.calls")"
teardown

echo "what an unfinished NEMESIS removal left"
setup 1
echo "3 files in /system are links into /data, ..., and HMG-API isn't installed alongside NEMESIS or what its removal leaves, so nothing was changed." > "$T/log-extra"
run
has "the leftovers' toast" "something NEMESIS's removal leaves is still on this unit" "$(cat "$T/am.calls")"
hasnt "... not to uninstall NEMESIS first" "Uninstall NEMESIS first" "$(cat "$T/am.calls")"
teardown

echo "NEMESIS and #397's window (an older wrapper with no stock copy): never told to restart"
setup 1
mkdir -p "$R/system/xbin"; : > "$R/system/xbin/nemesis"
printf "$EH"'wrapper app_process.hmgapi-stock' > "$R/system/bin/app_process"
echo "Don't restart the head unit: HMG-API from an earlier release is on it ... HMG-API isn't installed alongside NEMESIS ..." > "$T/log-extra"
run
has "says don't restart, 1.1.0 now" "don't restart the head unit. Android may not start again: install HMG-API 1.1.0 now" "$(cat "$T/am.calls")"
hasnt "... not to wipe NEMESIS" "Wipe NEMESIS" "$(cat "$T/am.calls")"
check "... the trigger isn't set again" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
has "... logged" "not asking for a restart: /system/bin/app_process is HMG-API's wrapper" "$(cat "$R/data/local/tmp/hmgapi-usbentry-agent.log")"
teardown
setup 75
mkdir -p "$R/system/xbin"; : > "$R/system/xbin/nemesis"
printf "$EH"'wrapper app_process.hmgapi-stock' > "$R/system/bin/app_process"
run
check "... out of P (75): the trigger isn't set again for a restart" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
has "... says don't restart" "don't restart the head unit" "$(cat "$T/am.calls")"
hasnt "... not \"shift to P and restart\"" "Shift to P" "$(cat "$T/am.calls")"
teardown
setup 77
printf '' > "$R/system/bin/app_process"
run
check "an empty app_process, the lock held (77): the trigger isn't set again" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
has "... the generic don't-restart toast" "don't restart the head unit. Android may not start again as /system is now" "$(cat "$T/am.calls")"
teardown

echo "the eth0 address the factory slot sets"
setup 0
mkdir -p "$R/sys/class/net/eth0"; echo 192.168.0.123 > "$T/eth0.addr"
run
check "cleared" 1 "$(grep -c '^eth0 0.0.0.0$' "$T/ifconfig.calls")"
has "... and says it was the slot's doing" "set_adb_ip" "$(cat "$R/data/hmgapi/usbentry.log")"
check "... the address is really gone" clear "$([ -s "$T/eth0.addr" ] && echo set || echo clear)"
teardown

setup 0
mkdir -p "$R/sys/class/net/eth0"; echo 192.168.0.123 > "$T/eth0.addr"
# in the agent's environment, not this shell's: `VAR=x func` leaks the assignment into the
# calling shell in both bash and dash, which would carry ADBTCP into the cases below
RUN="$RUN ADBTCP=1"; run
check "left alone when the owner's ADB over network is on" untouched "$([ -e "$T/ifconfig.calls" ] && echo touched || echo untouched)"
check "... their address survives" 192.168.0.123 "$(cat "$T/eth0.addr")"
teardown

setup 0
run
has "no eth0 on the unit is not an error" "nothing to undo" "$(cat "$R/data/hmgapi/usbentry.log")"
check "... and the install still ran" 1 "$(calls)"
teardown

echo "a car left out of P restart after restart (the only path that re-arms)"
setup 75
i=0
while [ $i -lt 6 ]; do newboot; run; i=$((i + 1)); done
check "stopped after 5 starts" 5 "$(calls)"
check "... and stops re-arming the trigger" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
has "... and says why" "GIVING UP" "$(cat "$R/data/hmgapi/usbentry.log")"
teardown

echo "giving up still takes the factory slot's eth0 address away"
setup 75
mkdir -p "$R/sys/class/net/eth0"
i=0
while [ $i -lt 5 ]; do newboot; run; i=$((i + 1)); done
newboot; : > "$T/ifconfig.calls"; echo 192.168.0.123 > "$T/eth0.addr"; run
has "the sixth start gives up" "GIVING UP" "$(cat "$R/data/hmgapi/usbentry.log")"
check "... with eth0 cleared first" clear "$([ -s "$T/eth0.addr" ] && echo set || echo clear)"
teardown

echo "an attempt the owner makes again starts the count over"
setup 75
i=0
while [ $i -lt 5 ]; do newboot; run; i=$((i + 1)); done
# the stick staged again: the setup app is back and arms this start
newboot; : > "$T/entry"; run
check "the install runs again (6 calls), not GIVING UP" 6 "$(calls)"
has "... and says the count begins again" "start count begins again" "$(cat "$R/data/hmgapi/usbentry.log")"
teardown

echo "the setup app's armed-once mark"
setup 0
mkdir -p "$R/storage/upgrade"; echo 1 > "$R/storage/upgrade/HMGAPI-usbentry.done"
run
check "taken away when the run ends, so a stick staged again arms" no "$([ -e "$R/storage/upgrade/HMGAPI-usbentry.done" ] && echo yes || echo no)"
hasnt "... already gone while install.sh runs (a restart then skips the exit trap)" "mark still there" "$(cat "$T/install.calls")"
teardown

setup 0
mkdir -p "$R/storage/upgrade"; echo 1 > "$R/storage/upgrade/HMGAPI-usbentry.done"
touch "$T/pm-fail"
run
has "the setup app couldn't be removed: the mark stays while install.sh runs (the app could arm again)" "mark still there" "$(cat "$T/install.calls")"
check "... and is gone at the end" no "$([ -e "$R/storage/upgrade/HMGAPI-usbentry.done" ] && echo yes || echo no)"
teardown

setup 1
mkdir -p "$R/storage/upgrade"; echo 1 > "$R/storage/upgrade/HMGAPI-usbentry.done"
run
check "... after a failed install too" no "$([ -e "$R/storage/upgrade/HMGAPI-usbentry.done" ] && echo yes || echo no)"
teardown

# The setup app's side of the mark (Boot.java, through Mark): a mark an earlier boot left, with no
# trigger set, is a run the unit restarted out of before the agent removed the app. Plain JVM.
echo "the setup app re-arms a run cut off before the agent removed it (Mark)"
MT=$(mktemp -d)
if javac --release 8 -Xlint:-options -nowarn -d "$MT" install/usbentry/entry/java/hmgapi/entry/Mark.java \
        install/usbentry/entry/test/hmgapi/entry/MarkTest.java > "$MT/javac.log" 2>&1; then
    java -cp "$MT" hmgapi.entry.MarkTest | grep -v '^MarkTest:' > "$MT/out"
    cat "$MT/out"
    grep -q '^FAIL' "$MT/out" && fail=1
    grep -q '^ok' "$MT/out" || { echo "FAIL  MarkTest printed no checks"; fail=1; }
else
    echo "FAIL  MarkTest doesn't compile: $(cat "$MT/javac.log")"; fail=1
fi
rm -rf "$MT"

echo "another install or uninstall has the lock (install.sh exit 77)"
setup 77
run
check "the trigger is set again, so the next restart retries" mat "$(cat "$R/data/property/persist.sys.swverify" 2>/dev/null)"
has "... and says another install is running" "another install or uninstall is running" "$(cat "$T/am.calls")"
hasnt "... not that the install didn't finish" "didn't finish" "$(cat "$T/am.calls")"
check "... and waits for no stick" no "$([ -s "$S/HMGAPI-usbentry.log" ] && echo yes || echo no)"
teardown

echo "the same version is already installed (a stick put in again)"
setup 0
mkdir -p "$R/system/bin"; echo wrapper > "$R/system/bin/app_process"; echo daemon > "$R/system/bin/hmgapid"
printf 'version 1.1.0-test\nfile %s /system/bin/app_process\nfile %s /system/bin/hmgapid\n' \
    "$(md5sum < "$R/system/bin/app_process" | cut -c1-32)" "$(md5sum < "$R/system/bin/hmgapid" | cut -c1-32)" > "$R/data/hmgapi/installed.txt"
run
check "install.sh didn't run" 0 "$(calls)"
has "... and says it's already installed" "already installed" "$(cat "$T/am.calls")"
check "... the staged files are cleaned up" no "$(staged)"
teardown

# the same version with HMG-API's hooks off: with them went the tile, so this stick is the owner's
# way to turn them back on, and it must install, not stop at "already installed"
samever() {
    setup 0
    echo wrapper > "$R/system/bin/app_process"
    printf 'version 1.1.0-test\nfile %s /system/bin/app_process\n' "$(md5sum < "$R/system/bin/app_process" | cut -c1-32)" > "$R/data/hmgapi/installed.txt"
    HK=$R/data/hmgapi/hook
}
echo "the same version, with the hooks off"
samever; echo "boot 3 3" > "$HK/tripped"; echo "boot guard" > "$R/data/hmgapi/SAFE"
run
check "the boot guard tripped: install.sh runs" 1 "$(calls)"
hasnt "... with no 'already installed'" "already installed" "$(cat "$T/am.calls")"
has "... logged why" "its hooks are off (the boot guard turned them off (hook/tripped))" "$(cat "$R/data/hmgapi/usbentry.log")"
check "... safe mode left as it was" "boot guard" "$(cat "$R/data/hmgapi/SAFE")"
teardown
samever; : > "$HK/disable"
run
check "hook/disable there: install.sh runs" 1 "$(calls)"
teardown
samever; rm -f "$HK/enable"
run
check "hook/enable missing: install.sh runs" 1 "$(calls)"
teardown
samever; : > "$HK/starts"
run
check "an empty count of starts (the wrapper keeps the hooks off): install.sh runs" 1 "$(calls)"
teardown
samever; echo "boot 3 3" > "$HK/tripped"; md5sum < "$M/payload.tgz" | cut -c1-32 > "$R/data/hmgapi/usbentry.restaged"
run
check "tripped, with the recovery copy's mark still there (a build that never read the stick again): install.sh runs" 1 "$(calls)"
teardown
# on a build that did read it again, the run right after the install: a guard that tripped in this
# boot, after the files were staged, isn't what the owner put the stick in for
samever; echo "boot 3 3" > "$HK/tripped"; echo "this-boot 4" > "$HK/boot"; md5sum < "$M/payload.tgz" | cut -c1-32 > "$R/data/hmgapi/usbentry.restaged"
mkdir -p "$R/proc/sys/kernel/random"; echo this-boot > "$R/proc/sys/kernel/random/boot_id"
run
check "tripped in this boot, files staged again for the recovery copy: the guard isn't reset" 0 "$(calls)"
check "... the staged files are cleaned up" no "$(staged)"
newboot; mkdir -p "$M"; (cd "$T/payload" && tar -cf - . | gzip -9 > "$M/payload.tgz"); PMD5=$(md5sum < "$M/payload.tgz" | cut -c1-32)
sed -e "s/@VERSION@/1.1.0-test/" -e "s/@PAYLOAD_MD5@/$PMD5/" -e "s/@MODE@/install/" "$AGENT" > "$T/matagent"
echo next-boot > "$R/proc/sys/kernel/random/boot_id"
run
check "... the owner puts the stick in after it: install.sh runs" 1 "$(calls)"
teardown
samever; echo "owner" > "$R/data/hmgapi/SAFE"; echo 2 > "$HK/starts"
run
check "safe mode on, hooks on: nothing to do" 0 "$(calls)"
has "... already installed" "already installed" "$(cat "$T/am.calls")"
check "... safe mode left as the owner set it" "owner" "$(cat "$R/data/hmgapi/SAFE")"
teardown
samever; rm -f "$HK/starts"
run
check "no count of starts (the wrapper takes it for 0): nothing to do" 0 "$(calls)"
teardown

echo "the same version, but a firmware update put /system back (the record kept)"
setup 0
mkdir -p "$R/system/bin"; echo stock > "$R/system/bin/app_process"; echo daemon > "$R/system/bin/hmgapid"
printf 'version 1.1.0-test\nfile %s /system/bin/app_process\nfile %s /system/bin/hmgapid\n' \
    "0123456789abcdef0123456789abcdef" "$(md5sum < "$R/system/bin/hmgapid" | cut -c1-32)" > "$R/data/hmgapi/installed.txt"
run
check "install.sh runs (the repair)" 1 "$(calls)"
has "... and says why" "isn't as the install left it" "$(cat "$R/data/hmgapi/usbentry.log")"
teardown

setup 0
printf 'version 1.1.0-test\n' > "$R/data/hmgapi/installed.txt"
run
check "a record with no files (can't be checked): install.sh runs" 1 "$(calls)"
teardown

echo "an older version is installed (an update)"
setup 0
printf 'version 1.0.0\n' > "$R/data/hmgapi/installed.txt"
run
check "install.sh ran" 1 "$(calls)"
teardown

echo "a newer version is installed (the app updated it; an older stick left in): refused (AwsomeFox on #593)"
setup 0
printf 'version 1.1.0\n' > "$R/data/hmgapi/installed.txt"   # 1.1.0 > the stick's 1.1.0-test (a pre-release)
run
check "install.sh didn't run" 0 "$(calls)"
has "... says the unit's is newer, the way to repair it, and the way back" "HMG-API 1.1.0 is newer than this stick (1.1.0-test). Nothing was changed. To repair it, use the HMG-API 1.1.0 stick. To go back to 1.1.0-test, uninstall HMG-API first" "$(cat "$T/am.calls")"
has "... logged" "not installing an older release" "$(cat "$R/data/hmgapi/usbentry.log")"
check "... the staged files are cleaned up" no "$(staged)"
check "... and the trigger isn't set again" "" "$(cat "$R/data/property/persist.sys.swverify" 2>/dev/null)"
teardown
setup 0
printf 'version 1.1.0-test.2\n' > "$R/data/hmgapi/installed.txt"
run
check "a later pre-release of the same version installed: refused too" 0 "$(calls)"
teardown
setup 0
printf 'version 1.1.0-test+build.7\n' > "$R/data/hmgapi/installed.txt"
run
check "the same version with a build suffix: not newer, installs" 1 "$(calls)"
teardown
setup 0
printf 'version not-a-version\n' > "$R/data/hmgapi/installed.txt"
run
check "an installed version that can't be read: installs, as before" 1 "$(calls)"
teardown

echo "a recovery boot someone else armed"
setup 0
mkdir -p "$R/cache/recovery"; : > "$R/cache/recovery/command"
run
check "the install still ran" 1 "$(calls)"
has "... but the owner is warned before restarting" "recovery boot waiting" "$(cat "$T/am.calls")"
hasnt "... and isn't just told to restart" "head unit once more" "$(cat "$T/am.calls")"
teardown

# The recovery copy (#530) after an install: the unit's stock app_process onto the stick, once
# the stick is back in. stockunit [file]: a stock copy (or, with "backup", only the /data backup)
# whose md5 the payload's stock.txt lists, with the payload and agent built again to carry it.
stockunit() {
    mkdir -p "$R/system/bin" "$R/data/hmgapi/stock/system/bin"
    echo "stock app_process" > "$T/stock.bin"
    if [ "${1:-}" = backup ]; then
        echo "a damaged stock copy" > "$R/system/bin/app_process.hmgapi-stock"
        cp "$T/stock.bin" "$R/data/hmgapi/stock/system/bin/app_process"
    else
        cp "$T/stock.bin" "$R/system/bin/app_process.hmgapi-stock"
    fi
    SMD5=$(md5sum < "$T/stock.bin" | cut -c1-32)
    printf '# Stock app_process builds\n%s Gen5W stock (test)\n' "${2:-$SMD5}" > "$T/payload/stock.txt"
    (cd "$T/payload" && tar -cf - . | gzip -9 > "$M/payload.tgz")
    PMD5=$(md5sum < "$M/payload.tgz" | cut -c1-32)
    sed -e "s/@VERSION@/1.1.0-test/" -e "s/@PAYLOAD_MD5@/$PMD5/" -e "s/@MODE@/${MODE:-install}/" "$AGENT" > "$T/matagent"
    cp "$M/payload.tgz" "$T/payload.tgz.kept"
}
rescued() { [ -f "$S/HMGAPI-RESCUE/app_process" ] && md5sum < "$S/HMGAPI-RESCUE/app_process" | cut -c1-32 || echo none; }

echo "the recovery copy: an install asks for the stick back and puts the stock app_process on it"
setup 0
stockunit
run
check "install.sh ran" 1 "$(calls)"
has "the owner is asked to put the stick back in" "put the USB stick back in" "$(cat "$T/am.calls")"
check "the stick has the unit's stock app_process" "$SMD5" "$(rescued)"
check "... with no temp file left" no "$([ -e "$S/HMGAPI-RESCUE/app_process.new" ] && echo yes || echo no)"
has "... and says to keep the stick, then restart" "recovery copy is on the USB stick" "$(cat "$T/am.calls")"
hasnt "... with no progress screen up, none is opened" "ProgressActivity" "$(cat "$T/am.calls")"
check "the next run is told the stick went back in" "$PMD5" "$(cat "$R/data/hmgapi/usbentry.restaged" 2>/dev/null)"
has "the log names the copy" "is this unit's stock app_process" "$(cat "$R/data/hmgapi/usbentry.log")"

echo "... and the files that stick staged again (tar-family units read it again) go quietly"
echo wrapper > "$R/system/bin/app_process"
printf 'version 1.1.0-test\nfile %s /system/bin/app_process\n' "$(md5sum < "$R/system/bin/app_process" | cut -c1-32)" \
    > "$R/data/hmgapi/installed.txt"
mkdir -p "$M"; cp "$T/payload.tgz.kept" "$M/payload.tgz"; : > "$T/am.calls"
newboot; run
check "install.sh didn't run again" 1 "$(calls)"
hasnt "... with no 'already installed' message the owner didn't ask for" "already installed" "$(cat "$T/am.calls")"
check "... the staged files are cleaned up" no "$(staged)"
check "... and the mark is used up" no "$([ -e "$R/data/hmgapi/usbentry.restaged" ] && echo yes || echo no)"
mkdir -p "$M"; cp "$T/payload.tgz.kept" "$M/payload.tgz"
newboot; run
has "the same stick used again later still says it's already installed" "already installed" "$(cat "$T/am.calls")"
teardown

echo "installed, but the next start would run no zygote (#397's window): no popup says restart"
setup 0
printf "$EH"'wrapper app_process.hmgapi-stock' > "$R/system/bin/app_process"
run
check "install.sh ran" 1 "$(calls)"
has "... says don't restart" "don't restart the head unit. Android may not start again as /system is now" "$(cat "$T/am.calls")"
hasnt "... and never to restart" "Restart the head unit" "$(cat "$T/am.calls")"
has "... logged" "installed, but not asking for a restart: /system/bin/app_process is HMG-API's wrapper" "$(cat "$R/data/local/tmp/hmgapi-usbentry-agent.log")"
teardown

echo "installed and lost, with a recovery copy to offer and the progress screen up: the stick isn't asked for"
setup 0
stockunit
printf "$EH"'wrapper app_process.hmgapi-stock' > "$R/system/bin/app_process"
echo "shown=1" > "$R/data/hmgapi/public/progress"
RUN="$RUN HMGAPI_RESCUE_WAIT=5"; run
has "... says don't restart" "don't restart the head unit" "$(cat "$T/am.calls")"
hasnt "... not to put the stick back in" "put the USB stick back in" "$(cat "$T/am.calls")"
check "... no recovery copy asked for or made" "none|" "$(rescued)|$(grep -o 'rescue=[a-z0-9]*' "$R/data/hmgapi/public/progress")"
check "... and the screen isn't brought back" 0 "$(grep -c 'start -n hmgapi.app/.ProgressActivity' "$T/am.calls")"
teardown

echo "the recovery copy from the /data backup when the stock copy isn't a known build"
setup 0
stockunit backup
run
check "the backup's bytes are on the stick" "$SMD5" "$(rescued)"
teardown

echo "no recovery copy of a build stock.txt doesn't list"
setup 0
stockunit "" 0123456789abcdef0123456789abcdef
run
check "nothing on the stick" none "$(rescued)"
hasnt "... the stick isn't asked for" "put the USB stick back in" "$(cat "$T/am.calls")"
has "... just the restart" "head unit once more" "$(cat "$T/am.calls")"
check "... and no mark for the next run" no "$([ -e "$R/data/hmgapi/usbentry.restaged" ] && echo yes || echo no)"
teardown

echo "the stick never comes back"
setup 0
stockunit
RUN="$RUN HMGAPI_USB_DIRS=$T/no-stick HMGAPI_RESCUE_WAIT=5"; run
check "nothing written" none "$(rescued)"
has "the log says Settings can make one later" "Settings can make one later" "$(cat "$R/data/hmgapi/usbentry.log")"
has "... and the owner is told to restart" "head unit once more" "$(cat "$T/am.calls")"
check "... and no mark for the next run" no "$([ -e "$R/data/hmgapi/usbentry.restaged" ] && echo yes || echo no)"
teardown

echo "an empty stick counts once /proc/mounts lists it"
setup 0
stockunit
E=$T/empty-stick; mkdir -p "$E" "$R/proc"; echo "/dev/block/vold/8:1 $E vfat rw 0 0" > "$R/proc/mounts"
RUN="$RUN HMGAPI_USB_DIRS=$E"; run
check "the copy is on it" "$SMD5" "$(md5sum < "$E/HMGAPI-RESCUE/app_process" 2>/dev/null | cut -c1-32)"
teardown

echo "a failed install's log goes onto a blank stick too, once /proc/mounts lists it"
setup 1
E=$T/blank-stick; mkdir -p "$E" "$R/proc"; echo "/dev/block/vold/8:1 $E vfat rw 0 0" > "$R/proc/mounts"
RUN="$RUN HMGAPI_USB_DIRS=$E"; run
check "the log is on the blank stick" yes "$([ -s "$E/HMGAPI-usbentry.log" ] && echo yes || echo no)"
teardown

setup 1
E=$T/mount-point; mkdir -p "$E" "$R/proc"; : > "$R/proc/mounts"
RUN="$RUN HMGAPI_USB_DIRS=$E"; run
check "... but not into an empty mount point with no stick in it" no "$([ -e "$E/HMGAPI-usbentry.log" ] && echo yes || echo no)"
teardown

# the lib.sh the install leaves on /data, its in_park a reading from $T/gear (P unless it says other)
installed_lib() {
    printf 'in_park() { [ "$(cat "$T/gear" 2>/dev/null || echo P)" = P ]; }\n' > "$R/data/hmgapi/lib.sh"
}

echo "the progress screen is up: it asks for the stick, the agent still copies"
setup 0
stockunit
installed_lib
echo "shown=1" > "$R/data/hmgapi/public/progress"
mkdir -p "$R/storage/upgrade"; echo 1 > "$R/storage/upgrade/HMGAPI-usbentry.done"
# what the screen reads while the agent copies, and whether the setup app's mark is still there:
# kept by a cp stand-in at the moment of the copy
printf '#!/bin/sh\ncase "$2" in *app_process.new) cp_real=1 ;; esac\n[ -n "$cp_real" ] && /bin/cp "%s" "%s"\n[ -n "$cp_real" ] && { [ -e "%s" ] && echo yes || echo no; } > "%s"\nexec /bin/cp "$@"\n' \
    "$R/data/hmgapi/public/progress" "$T/progress-at-copy" "$R/storage/upgrade/HMGAPI-usbentry.done" "$T/mark-at-copy" > "$T/bin/cp"; chmod +x "$T/bin/cp"
run
check "the setup app's mark is gone before the wait for the stick (a restart then skips the exit trap)" no "$(cat "$T/mark-at-copy" 2>/dev/null)"
rm -f "$T/bin/cp"
hasnt "no toast over the screen asking for it" "put the USB stick back in" "$(cat "$T/am.calls")"
check "... while it waits, the screen is told so (rescue=1)" "shown=1|rescue=1" "$(tr '\n' '|' < "$T/progress-at-copy" 2>/dev/null | sed 's/|$//')"
check "... once the copy is on it, the screen stops asking (rescue=done, one rescue line)" "shown=1|rescue=done" \
    "$(tr '\n' '|' < "$R/data/hmgapi/public/progress" | sed 's/|$//')"
check "the copy is on the stick" "$SMD5" "$(rescued)"
# the screen says it: no popup over it (on a US Ioniq 5 the popup paused the screen, which came back
# as its bare frame), and the screen brought back in front once the copy is on the stick (the stick
# going back in can wake the car's own update program, whose screen covers it)
hasnt "... no popup over the screen saying the copy is on the stick" "recovery copy is on the USB stick" "$(cat "$T/am.calls")"
check "... and the screen opened again after the copy, once" 1 "$(grep -c 'start -n hmgapi.app/.ProgressActivity' "$T/am.calls")"
check "... after rescue=done was written" "rescue=done" "$(grep -o 'rescue=done' "$R/data/hmgapi/public/progress")"
teardown

echo "the progress screen is up and the stick never comes back: the screen stops asking"
setup 0
stockunit
installed_lib
echo "shown=1" > "$R/data/hmgapi/public/progress"
RUN="$RUN HMGAPI_USB_DIRS=$T/no-stick HMGAPI_RESCUE_WAIT=5"; run
check "rescue=none after the wait" "shown=1|rescue=none" "$(tr '\n' '|' < "$R/data/hmgapi/public/progress" | sed 's/|$//')"
check "nothing written" none "$(rescued)"
hasnt "... no popup over the screen" "Restart the head unit once more" "$(cat "$T/am.calls")"
check "... and the screen opened again" 1 "$(grep -c 'start -n hmgapi.app/.ProgressActivity' "$T/am.calls")"
teardown

echo "the progress screen is up, but the car left P during the wait: the popup, not the screen"
setup 0
stockunit
installed_lib
echo D > "$T/gear"
echo "shown=1" > "$R/data/hmgapi/public/progress"
run
check "the copy is on the stick" "$SMD5" "$(rescued)"
check "... the screen not brought back over a car out of P (lib.sh in_park)" 0 "$(grep -c 'start -n hmgapi.app/.ProgressActivity' "$T/am.calls")"
has "... the popup says the copy is on the stick" "recovery copy is on the USB stick" "$(cat "$T/am.calls")"
check "... rescue=done all the same" "rescue=done" "$(grep -o 'rescue=done' "$R/data/hmgapi/public/progress")"
teardown

echo "the progress screen was up, but the owner closed it (Later): the popup, not the screen again"
setup 0
stockunit
installed_lib
touch "$T/screen-closed"
echo "shown=1" > "$R/data/hmgapi/public/progress"
run
check "... the screen not opened again" 0 "$(grep -c 'start -n hmgapi.app/.ProgressActivity' "$T/am.calls")"
has "... the popup says the copy is on the stick" "recovery copy is on the USB stick" "$(cat "$T/am.calls")"
teardown

echo "the progress screen is up, but no lib.sh on /data to read the gear with: the popup"
setup 0
stockunit
echo "shown=1" > "$R/data/hmgapi/public/progress"
run
check "... the screen not opened again" 0 "$(grep -c 'start -n hmgapi.app/.ProgressActivity' "$T/am.calls")"
has "... the popup says the copy is on the stick" "recovery copy is on the USB stick" "$(cat "$T/am.calls")"
teardown

echo "the progress screen is up, no build stock.txt lists: the screen isn't told to ask for the stick"
setup 0
stockunit "" 0123456789abcdef0123456789abcdef
echo "shown=1" > "$R/data/hmgapi/public/progress"
run
check "no rescue=1 in the progress file" "shown=1" "$(cat "$R/data/hmgapi/public/progress")"
check "nothing on the stick" none "$(rescued)"
teardown

echo "the copy comes out short: the stick keeps no recovery copy, not even an earlier one"
setup 0
stockunit
mkdir -p "$S/HMGAPI-RESCUE"; echo "an earlier copy from another unit" > "$S/HMGAPI-RESCUE/app_process"
printf '#!/bin/sh\ncase "$2" in *app_process.new) echo short > "$2"; exit 0 ;; esac\nexec /bin/cp "$@"\n' > "$T/bin/cp"; chmod +x "$T/bin/cp"
run
check "neither the new copy nor the earlier one is left" "none no" "$(rescued) $([ -e "$S/HMGAPI-RESCUE/app_process.new" ] && echo yes || echo no)"
has "... and the owner is told the stick has none" "so the stick has none" "$(cat "$T/am.calls")"
rm -f "$T/bin/cp"
teardown

echo "a recovery boot someone else armed: only that warning, no recovery copy"
setup 0
stockunit
mkdir -p "$R/cache/recovery"; : > "$R/cache/recovery/command"
echo "shown=1" > "$R/data/hmgapi/public/progress"
run
check "nothing on the stick" none "$(rescued)"
hasnt "... the stick isn't asked for" "put the USB stick back in" "$(cat "$T/am.calls")"
has "... the owner is warned before restarting" "recovery boot waiting" "$(cat "$T/am.calls")"
has "... install.sh was told before it ran, so the screen has it from its first line" "recovery=1" "$(cat "$T/install.calls")"
check "... the progress screen is told (recovery=armed), and not to ask for the stick" "shown=1|recovery=armed" \
    "$(tr '\n' '|' < "$R/data/hmgapi/public/progress" | sed 's/|$//')"
teardown

echo "the agent never writes the BCB or a recovery command"
check "dd only ever reads (if=), never writes (of=)" "" "$(grep -n 'dd .*of=' install/usbentry/matagent)"
check "boot-recovery is only ever compared, never written" "" "$(grep -n 'boot-recovery' install/usbentry/matagent | grep -v 'case\|#')"
check "no write to /cache/recovery/command" "" "$(grep -n '> *"\?\$ROOT/cache/recovery' install/usbentry/matagent)"

# The uninstall stick (tools/mkusbentry.py --uninstall): the same agent with MODE=uninstall runs
# HMG-API's uninstaller instead of install.sh. unstick [unit uninstall.sh exit] [stick's exit]:
# a payload with its own uninstall.sh and stock.txt, and the agent stamped to uninstall; HMG-API
# 1.0.0 installed with its own uninstaller unless the test changes that.
unstick() {
    for w in unit stick; do
        if [ $w = unit ]; then d=$R/data/hmgapi; c=${1:-0}; else d=$T/payload; c=${2:-0}; fi
        mkdir -p "$d"
        printf '#!/bin/sh\necho "%s uninstall.sh ran: source=$HMGAPI_SOURCE args=$*" >> "$T/uninstall.calls"\ncat "$T/ulog-extra" 2>/dev/null\nexit %s\n' "$w" "$c" > "$d/uninstall.sh"
    done
    printf '# Stock app_process builds\nabc Gen5W stock (test)\n' > "$T/payload/stock.txt"
    echo 1.1.0 > "$T/payload/VERSION"   # a release version payload_uninstaller_ok can compare
    printf 'version 1.0.0\n' > "$R/data/hmgapi/installed.txt"
    (cd "$T/payload" && tar -cf - . | gzip -9 > "$M/payload.tgz")
    PMD5=$(md5sum < "$M/payload.tgz" | cut -c1-32)
    MODE=uninstall
    sed -e "s/@VERSION@/1.1.0-test/" -e "s/@PAYLOAD_MD5@/$PMD5/" -e "s/@MODE@/$MODE/" "$AGENT" > "$T/matagent"
    MODE=
}
ucalls() { cat "$T/uninstall.calls" 2>/dev/null; }

echo "the uninstall stick: an older HMG-API installed, so this stick's uninstaller"
setup 0
unstick
run
has "the stick's uninstall.sh ran" "stick uninstall.sh ran: source=usbentry args=" "$(ucalls)"
hasnt "... not the unit's (older)" "unit uninstall.sh" "$(ucalls)"
check "... and install.sh never" 0 "$(calls)"
check "... no --purge: HMG-API's data stays" "" "$(grep -o 'purge' "$T/uninstall.calls")"
has "says it's uninstalled, restart in P" "HMG-API is uninstalled. With the car in P, restart the head unit to finish." "$(cat "$T/am.calls")"
check "the trigger is gone, not set again" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
check "the staged files are cleaned up" no "$(staged)"
has "the setup app is removed" "uninstall hmgapi.entry" "$(cat "$T/pm.calls")"
has "logged as the uninstall stick" "=== HMG-API USB entry (uninstall)" "$(cat "$R/data/hmgapi/usbentry.log")"
teardown

echo "the uninstall stick: a newer HMG-API installed keeps its own uninstaller"
setup 0
unstick
printf 'version 9.0.0\n' > "$R/data/hmgapi/installed.txt"
run
has "the unit's uninstall.sh ran" "unit uninstall.sh ran: source=usbentry" "$(ucalls)"
hasnt "... not the stick's" "stick uninstall.sh" "$(ucalls)"
teardown

echo "the uninstall stick: HMG-API's files but no uninstaller on the unit (a failed install)"
setup 0
unstick
rm -f "$R/data/hmgapi/uninstall.sh" "$R/data/hmgapi/installed.txt"
: > "$R/system/bin/hmgapid"
run
has "the stick's uninstall.sh ran" "stick uninstall.sh ran" "$(ucalls)"
teardown

echo "the uninstall stick: NEMESIS installed since it was armed (#397)"
setup 0
unstick
printf 'version 1.1.0\n' > "$R/data/hmgapi/installed.txt"
mkdir -p "$R/system/xbin"; : > "$R/system/xbin/nemesis"
run
check "no uninstaller ran" "" "$(ucalls)"
check "... nor install.sh" 0 "$(calls)"
has "says to remove NEMESIS first, nothing changed" "HMG-API isn't installed alongside NEMESIS. Nothing was changed. Uninstall NEMESIS first (NEMESIS Manager: Wipe NEMESIS)" "$(cat "$T/am.calls")"
hasnt "... never that it's uninstalled" "is uninstalled" "$(cat "$T/am.calls")"
check "... the trigger isn't set again" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
has "... logged with lib.sh's reason" "not uninstalling: NEMESIS is installed on this unit" "$(cat "$R/data/hmgapi/usbentry.log")"
teardown
setup 0
unstick
mkdir -p "$R/system/xbin"; : > "$R/system/xbin/nemesis"
run
check "NEMESIS with HMG-API 1.0.0 on the unit: no uninstaller ran" "" "$(ucalls)"
has "... says to update to 1.1.0 before the wipe" "Update HMG-API to 1.1.0 before you wipe NEMESIS" "$(cat "$T/am.calls")"
hasnt "... not to uninstall NEMESIS first" "Uninstall NEMESIS first" "$(cat "$T/am.calls")"
teardown

echo "the uninstall stick: HMG-API isn't installed"
setup 0
unstick
rm -f "$R/data/hmgapi/uninstall.sh" "$R/data/hmgapi/installed.txt"
run
check "no uninstaller ran" "" "$(ucalls)"
check "... nor install.sh" 0 "$(calls)"
has "says so" "HMG-API isn't installed. Nothing was changed." "$(cat "$T/am.calls")"
check "the staged files are cleaned up" no "$(staged)"
teardown

echo "the uninstall stick: another install or uninstall has the lock (77)"
setup 0
unstick 77 77
run
check "the trigger is set again" mat "$(cat "$R/data/property/persist.sys.swverify" 2>/dev/null)"
has "... and says the uninstall runs at the next restart" "the uninstall runs again" "$(cat "$T/am.calls")"
teardown

echo "the uninstall stick: an uninstall that fails"
setup 0
unstick 1 1
echo "the app_process backup (md5 abc) isn't a known stock build, so nothing was changed" > "$T/ulog-extra"
run
has "says HMG-API is still installed, offers the log" "hasn't checked your car's software build yet, so HMG-API is still installed. To get the log" "$(cat "$T/am.calls")"
hasnt "... never says it's uninstalled" "is uninstalled" "$(cat "$T/am.calls")"
check "... the trigger isn't set again" no "$([ -e "$R/data/property/persist.sys.swverify" ] && echo yes || echo no)"
check "... the log on the stick" yes "$([ -s "$S/HMGAPI-usbentry.log" ] && echo yes || echo no)"
teardown

echo "the uninstall stick: after it, the next start would run no zygote"
setup 0
unstick 1 1
printf '' > "$R/system/bin/app_process"
run
has "says don't restart" "don't restart the head unit. Android may not start again as /system is now" "$(cat "$T/am.calls")"
hasnt "... not that nothing was changed" "Nothing was changed" "$(cat "$T/am.calls")"
hasnt "... nor to restart" "restart the head unit to finish" "$(cat "$T/am.calls")"
teardown
setup 0
unstick 0 0
printf '' > "$R/system/bin/app_process"
run
has "... even when uninstall.sh said it finished" "don't restart the head unit" "$(cat "$T/am.calls")"
hasnt "... and not \"uninstalled, restart\"" "is uninstalled" "$(cat "$T/am.calls")"
teardown

echo "the uninstall stick keeps its own start count"
setup 0
unstick 1 1   # a failed run keeps the count
echo "$PMD5 4" > "$R/data/local/tmp/hmgapi-usbentry.runs"
run
has "an install stick's starts don't count against it" "start 1 of at most" "$(cat "$R/data/hmgapi/usbentry.log")"
check "... counted under its own key" "uninstall-$PMD5 1" "$(cat "$R/data/local/tmp/hmgapi-usbentry.runs" 2>/dev/null)"
teardown

echo "an unknown version on the stick: the unit's uninstaller (it can't tell which is newer)"
setup 0
unstick
echo 1.1.0-test > "$T/payload/VERSION"
(cd "$T/payload" && tar -cf - . | gzip -9 > "$M/payload.tgz")
PMD5=$(md5sum < "$M/payload.tgz" | cut -c1-32)
sed -e "s/@VERSION@/1.1.0-test/" -e "s/@PAYLOAD_MD5@/$PMD5/" -e "s/@MODE@/uninstall/" "$AGENT" > "$T/matagent"
run
has "the unit's uninstall.sh ran" "unit uninstall.sh ran" "$(ucalls)"
teardown

# A UNECE head unit's scanner picks an update by NAME alone, and a G5W_SYSTEM_*.enc plus a
# G5W_MCU_*.enc pair sends it to the secure-flash popup instead of reading our tar -- an MCU
# name with an upper version is a MICOM update offer, the one thing this route must never be
# able to start. An owner can still leave such a file on the stick (the README warns about
# exactly that); the builder must never put one there itself.
echo "the builder cannot put a flashable or UNECE-scanned name on the stick"
check "it writes only new_system_package_*.tar and README.txt into --out" "" \
    "$(grep -n 'os\.path\.join(a\.out' tools/mkusbentry.py | grep -v 'new_system_package_\|"README.txt"')"
check "no G5W_ or enc_micom name anywhere in the builder" "" \
    "$(grep -n 'G5W_\|enc_micom' tools/mkusbentry.py)"
for f in enc_ micom modem ffu; do
    check "FLASHABLE refuses a member named $f" yes \
        "$(grep -q "\"$f" tools/mkusbentry.py && echo yes)"
done
check "the template clone keeps only update.info, update_info and usb_news" \
    'SCAFFOLD_KEEP = ("./update.info", "./update_info", "./usb_news")' \
    "$(grep -h 'SCAFFOLD_KEEP = ' tools/mkusbentry.py)"

# A release stick carries no manufacturer bytes: --template is for comparing against a real
# package in testing, and the default writes the scaffold here. Seen on an emulated head
# unit with a UNECE build: with no ./update_info the updater notes it missing and extracts
# ./usb_news/ with the escaping members anyway.
echo "the stick a release builds has nothing from a manufacturer package in it"
check "--template is optional" "" "$(grep -n '"--template", required=True' tools/mkusbentry.py)"
check "no --template means the scaffold is written here" yes \
    "$(grep -q 'scaffold(a.template) if a.template else scaffold_ours()' tools/mkusbentry.py && echo yes)"
check "scaffold_ours names only our own members" \
    './usb_news ./usb_news/ca ./usb_news/us ./update.info' \
    "$(sed -n '/^def scaffold_ours/,/^def scaffold(/p' tools/mkusbentry.py \
       | grep -oE '"\./[a-z_./]+"' | tr -d '"' | tr '\n' ' ' | sed 's/ $//')"

# The real thing, when there is a build here to do it with (no build in --fast).
if [ -f out/payload/MANIFEST ] && [ -f out/hmgapi-entry.apk ]; then
    BT=$(mktemp -d)
    if python3 tools/mkusbentry.py --only ECOHMCSE.USA.0000 --out "$BT" >"$BT/log" 2>&1; then
        TAR=$BT/new_system_package_ECOHMCSE.USA.0000.V099.999.999999.tar
        NAMES=$(tar -tf "$TAR" 2>/dev/null | sed 's#/$##')
        has "it says the scaffold is its own" "no manufacturer bytes" "$(cat "$BT/log")"
        check "the tar has no signed update_info" "" "$(echo "$NAMES" | grep -x '\./update_info')"
        hasnt "the tar has no cloned release notes" "whatsnews" "$NAMES"
        has "the descriptor is the one written here" "hmgapi_usbentry_absent.bin" \
            "$(tar -xOf "$TAR" ./update.info 2>/dev/null)"
        has "its SHA224 is all zeros, so verification cannot pass" \
            "00000000000000000000000000000000000000000000000000000000" \
            "$(tar -xOf "$TAR" ./update.info 2>/dev/null)"
        # every escaping member, resolved against the extractor's working directory
        check "the escaping members land only where they are meant to" \
            "/data/app/hmgapi-entry.apk /data/local/tmp/MAT /data/local/tmp/MAT/matagent /data/local/tmp/MAT/matagent.md5 /data/local/tmp/MAT/payload.tgz /storage/usb0/HMGAPI-usbentry-ready.txt /storage/usb1/HMGAPI-usbentry-ready.txt /storage/usb2/HMGAPI-usbentry-ready.txt" \
            "$(echo "$NAMES" | sed -n 's#^\./usb_news/\.\./\.\./\.\.##p' | sort | tr '\n' ' ' | sed 's/ $//')"
    else
        echo "FAIL  the builder runs with no --template: $(tail -2 "$BT/log")"; fail=1
    fi
    rm -rf "$BT"
    # the uninstall stick: the same members, its agent stamped MODE=uninstall, its own README.
    # member <tar> <name in MAT/>: its bytes (tar won't name a member with ".." in it)
    member() { python3 -c 'import sys,tarfile; t=tarfile.open(sys.argv[1]); sys.stdout.buffer.write(t.extractfile("./usb_news/../../../data/local/tmp/MAT/"+sys.argv[2]).read())' "$1" "$2"; }
    BT=$(mktemp -d)
    if python3 tools/mkusbentry.py --uninstall --only ECOHMCSE.USA.0000 --out "$BT" >"$BT/log" 2>&1; then
        TAR=$BT/new_system_package_ECOHMCSE.USA.0000.V099.999.999999.tar
        A=$(member "$TAR" matagent)
        has "--uninstall: the agent is stamped to uninstall" "MODE=uninstall " "$A"
        check "... and its md5 file matches it" "$(member "$TAR" matagent | md5sum | cut -c1-32)" \
            "$(member "$TAR" matagent.md5 | cut -c1-32)"
        has "... with the uninstall README" "uninstalling with a USB stick" "$(cat "$BT/README.txt")"
        check "... the same members as the install stick" \
            "/data/app/hmgapi-entry.apk /data/local/tmp/MAT /data/local/tmp/MAT/matagent /data/local/tmp/MAT/matagent.md5 /data/local/tmp/MAT/payload.tgz /storage/usb0/HMGAPI-usbentry-ready.txt /storage/usb1/HMGAPI-usbentry-ready.txt /storage/usb2/HMGAPI-usbentry-ready.txt" \
            "$(tar -tf "$TAR" | sed 's#/$##' | sed -n 's#^\./usb_news/\.\./\.\./\.\.##p' | sort | tr '\n' ' ' | sed 's/ $//')"
    else
        echo "FAIL  the builder runs with --uninstall: $(tail -2 "$BT/log")"; fail=1
    fi
    python3 tools/mkusbentry.py --only ECOHMCSE.USA.0000 --out "$BT/i" >/dev/null 2>&1
    has "an install build's agent is stamped install" "MODE=install " \
        "$(member "$BT/i/new_system_package_ECOHMCSE.USA.0000.V099.999.999999.tar" matagent)"
    rm -rf "$BT"
else
    echo "skip  building a real stick (no out/payload or out/hmgapi-entry.apk)"
fi

echo
[ $fail = 0 ] && echo "all checks passed" || echo "some checks FAILED"
exit $fail
