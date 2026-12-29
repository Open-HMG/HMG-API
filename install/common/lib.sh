# HMG-API installer: shared functions, sourced by install/uninstall on the head unit.
# mksh-safe: the unit has no sed, head, tail, wc or awk. ROOT prefixes paths in tests.
ROOT=${ROOT:-}
HOOK_BEGIN="# HMGAPI_HOOK begin"
HOOK_END="# HMGAPI_HOOK end"

# install.sh's and uninstall.sh's: a line to the screen and $LOG, a FAIL or warning also to HMG-API's
# log (the HMG-API logcat tag: the app's Logs tab, when the log keeper runs; by full path, as `log` is
# this function), its first line only. What a command printed goes through log_text, never there: the
# engine's output has setting values ("setting  <key> = <value>"), and the Car Report takes the tag's
# warnings. An md5; give up (putting /system back to read-only first when the script set REMOUNTED;
# each script has its own remount)
NL='
'
log() {
    echo "$1"; echo "$1" >> "$LOG" 2>/dev/null
    case $1 in FAIL*|WARNING*|warning*) "$ROOT/system/bin/log" -t HMG-API -p w "installer: ${1%%"$NL"*}" 2>/dev/null || : ;; esac
}
log_text() { echo "$1"; echo "$1" >> "$LOG" 2>/dev/null; }
sum() { set -- $(md5 "$1" 2>/dev/null); echo "$1"; }
# md5_check <dir> <list> [<prefix>]: each "<md5> <name>" line of <list> (MANIFEST, MAPS.md5) against
# <dir>/<name>, <prefix> taken off the name first. Nothing and 0 when every file matches; else the
# first name that doesn't (damaged or missing) and 1. A list that's missing, empty or cut off inside
# an md5 is named itself, and 1: it says nothing about the files (#624).
# 64 files per md5 call: Android 4.4's toolbox md5 takes many and writes "<md5>  <path>" for each,
# two spaces (toolbox/md5.c: "  %s\n"), as md5sum does. One call per file was most of an install's
# time, about 2,500 for the hook maps. A batch whose output isn't exactly that is checked again a
# file at a time, which finds the one to name, and passes if only md5's output differed: then the
# install log says so, once per list, since it's the old speed. Runs in $(...): nothing but the name
# goes to stdout, the log line straight to $LOG.
md5_check() {
    [ -r "$2" ] || { echo "${2##*/}"; return 1; }
    md5_listed "$@" < "$2"
}
# md5_listed <dir> <list's name> [<prefix>]: md5_check with the list itself on stdin, for a caller that
# goes on using the very one it checked
md5_listed() {
    local d=$1 list=$2 pre=${3:-} m f n=0 any= want= exp= bad= rc slow=
    set --
    while read -r m f || [ -n "$m" ]; do   # a last line with no newline (cut short) counts too
        [ -n "$m" ] || continue
        [ -n "$f" ] || { echo "${list##*/}"; return 1; }
        any=1
        set -- "$@" "$d/${f#"$pre"}"
        want="$want$m $f
"
        exp="$exp$m  $d/${f#"$pre"}
"
        n=$((n + 1))
        if [ $n -ge 64 ]; then
            bad=$(md5_batch "$d" "$pre" "$want" "$exp" "$@"); rc=$?
            [ $rc = 1 ] && { echo "$bad"; return 1; }
            [ $rc = 2 ] && [ -z "$slow" ] && { slow=1; md5_slow "$list"; }
            set --; want=; exp=; n=0
        fi
    done
    [ -n "$any" ] || { echo "${list##*/}"; return 1; }
    [ $n = 0 ] && return 0
    bad=$(md5_batch "$d" "$pre" "$want" "$exp" "$@"); rc=$?
    [ $rc = 1 ] && { echo "$bad"; return 1; }
    [ $rc = 2 ] && [ -z "$slow" ] && md5_slow "$list"
    return 0
}
# the install log's one line when md5's output didn't match its expected form and every file was
# checked a file at a time (all good): the old speed, worth knowing on a unit
md5_slow() { [ -n "$LOG" ] && echo "md5: its output isn't \"<md5>  <path>\" per file; ${1##*/} checked a file at a time" >> "$LOG" 2>/dev/null; return 0; }
# md5_batch <dir> <prefix> <list lines> <expected md5 output> <file>...: md5_check's one call: 0 the
# output is as expected, 1 and the name of the first file that doesn't match, 2 every file matched
# when checked a file at a time (md5's output differed). No here-documents: mksh writes those to a
# temporary file.
md5_batch() {
    local d=$1 pre=$2 want=$3 exp=$4 got bad
    shift 4
    got=$(md5 "$@" 2>/dev/null)   # as it is: reading it back a line at a time costs as much again
    [ "$got
" = "$exp" ] && return 0
    bad=$(echo "$want" | while read -r m f; do
        [ -n "$f" ] || continue
        [ "$(sum "$d/${f#"$pre"}")" = "$m" ] || { echo "$f"; break; }
    done)
    [ -z "$bad" ] && return 2
    echo "$bad"
    return 1
}

# One install or uninstall at a time. The USB stick can start one (Engineering Mode's DSP
# OTA) while NEMESIS offers the same package from it, and the app, adb and NEMESIS packages
# all call these scripts too. A folder on tmpfs (/dev): a run cut off by a power loss never
# blocks the next boot. Its pid file names the holder; one that's gone (that pid is no
# longer one of these scripts) is taken over. Given back when the script exits, however.
INSTALL_LOCK=$ROOT/dev/.hmgapi-install
LOCK_BUSY="FAIL: another HMG-API install or uninstall just started. Nothing was changed: wait for it to finish."
# the lock's holder, written whole (beside, then renamed): a reader never sees half a pid
lock_pid() {
    echo $$ > "$INSTALL_LOCK/pid.$$" && mv "$INSTALL_LOCK/pid.$$" "$INSTALL_LOCK/pid"
}
# a pid that's one of these scripts (install.sh or uninstall.sh; the USB stick runs install.sh
# as its own process). boot.sh has the same test for a progress file left running, and so have the
# engine's apply (InstallLock) and hmgapid's reboot (install_running), which stop while one runs, and
# the USB stick's restart (troubleShooter). Keep them alike
lock_live() {
    [ -n "$1" ] && [ "$1" != $$ ] && grep -q install.sh "/proc/$1/cmdline" 2>/dev/null
}
# install.sh's and uninstall.sh's exit code when another run has the lock (or may have it: a stuck
# one): the USB stick then stops without its restart, which would cut that run off (isaacwisdom on
# #478), and the app says so. Not 75 or 76: those are gear_gate's (not in P, no reading), which the
# stick and the app read too (AwsomeFox on #478)
LOCK_HELD=77
LOCK_STUCK="FAIL: another HMG-API install or uninstall has the lock, or one that was cut off left it. Nothing was changed: wait for it to finish, or restart the head unit."
# a run that stops while taking a stale lock over: removes its own marker and, only then, take/
# (never another run's take/: AwsomeFox on #478)
lock_untake() {
    rmdir "$INSTALL_LOCK/take/$$" 2>/dev/null && rmdir "$INSTALL_LOCK/take" 2>/dev/null
}
install_lock() {
    local p q m try=0
    [ -z "$ROOT" ] || mkdir -p "$ROOT/dev"
    while :; do
        try=$((try + 1))
        if mkdir "$INSTALL_LOCK" 2>/dev/null; then
            # its pid written, or this run doesn't go on (the folder went away under it)
            lock_pid || { log "FAIL: couldn't take the install lock ($INSTALL_LOCK). Nothing was changed."; exit 1; }
            break
        fi
        # gone again by now: its holder just finished, so one more try gets it. Still none
        # after that: /dev can't be written, not another install
        if [ ! -d "$INSTALL_LOCK" ]; then
            [ $try -lt 2 ] && continue
            log "FAIL: couldn't take the install lock ($INSTALL_LOCK). Nothing was changed."; exit 1
        fi
        p=$(cat "$INSTALL_LOCK/pid" 2>/dev/null)
        # no pid yet: its holder may be between its mkdir and writing the pid; read it again
        [ -n "$p" ] || { sleep 1; p=$(cat "$INSTALL_LOCK/pid" 2>/dev/null); }
        if [ -z "$p" ]; then
            # released in the meantime: try again
            [ -d "$INSTALL_LOCK" ] || { [ $try -lt 2 ] && continue; }
            # still none: a holder that's slow to write it, or one cut off right after its
            # mkdir. They can't be told apart, so it's never taken over (a restart clears /dev)
            log "$LOCK_STUCK"; exit $LOCK_HELD
        fi
        if lock_live "$p"; then
            log "FAIL: another HMG-API install or uninstall is running (pid $p). Nothing was changed: wait for it to finish."
            exit $LOCK_HELD
        fi
        # A stale lock is taken over where it is: the folder stays, so there's never a moment
        # with no lock for a third run to take. Only one run may take it over: the one whose
        # mkdir of its take/ folder succeeds; inside, its own marker (its pid) says whose take/
        # it is. A holder that's alive never has a take/ (it got the lock by its own mkdir).
        # Under take/, the pid is read again: if it isn't the stale one found above, someone
        # took the lock in the meantime, and this run stops.
        if ! mkdir "$INSTALL_LOCK/take" 2>/dev/null; then
            [ -d "$INSTALL_LOCK" ] || { [ $try -lt 2 ] && continue; }   # released meanwhile: try again
            # another run's takeover: going on (wait), or cut off midway (stays until a restart)
            for m in "$INSTALL_LOCK"/take/*; do
                lock_live "${m##*/}" && { log "$LOCK_BUSY"; exit $LOCK_HELD; }
            done
            log "$LOCK_STUCK"; exit $LOCK_HELD
        fi
        # no marker: its take/ went with the lock (a holder's trap). The take/ there now may be
        # another run's, before its marker: left alone (AwsomeFox on #478)
        mkdir "$INSTALL_LOCK/take/$$" 2>/dev/null || { log "$LOCK_BUSY"; exit $LOCK_HELD; }
        q=$(cat "$INSTALL_LOCK/pid" 2>/dev/null)
        if [ "$q" != "$p" ] || lock_live "$q"; then
            lock_untake; log "$LOCK_BUSY"; exit $LOCK_HELD
        fi
        lock_pid || { lock_untake; log "$LOCK_BUSY"; exit $LOCK_HELD; }
        lock_untake
        break
    done
    trap 'rm -rf "$INSTALL_LOCK"' EXIT
    undo_wait
}
# boot.sh putting back a change Android didn't start with (its undo) ends with /system read-only: not in
# the middle of this run. It takes seconds. One that starts from now on sees this lock and gives up, so
# the two never wait for each other
undo_wait() {
    local n=0 p
    while [ -d "$ROOT/dev/.hmgapi-undo" ]; do
        p=$(cat "$ROOT/dev/.hmgapi-undo/pid" 2>/dev/null)
        [ -n "$p" ] && grep -q boot.sh "$ROOT/proc/$p/cmdline" 2>/dev/null || return 0
        [ $n != 0 ] || log "waiting: HMG-API is putting back files that kept Android from starting"
        if [ $n -ge ${HMGAPI_UNDO_WAIT:-120} ]; then
            log "FAIL: HMG-API is still putting back files that kept Android from starting. Nothing was changed: run this again in a few minutes."
            exit $LOCK_HELD
        fi
        sleep 1; n=$((n + 1))
    done
}
# The gear from the car's own system service, with no map, hook or patched file (and no
# HMG-API vehicle service): com.hkmc.micom.system's getGearPStatus, transaction 36. The number
# comes from the build (ISystemService.Stub's TRANSACTION_getGearPStatus), so it's asked only on
# a build checked from its stock files: GEAR_BUILDS, the md5s of /system/framework/automotive.odex
# where it is 36: the builds in maps/ made from stock files (25). Any other
# build gets no reading, which every caller treats as not in P: on an unknown build 36 could be
# another method. hmgapi.vehicle.Hub.gearP reads the number from the framework itself.
# Prints 1 in P, 0 not in P, nothing when there's no reading (an unchecked build, Android not up,
# the service not answering). Toolbox's `service`; the reply is
# `Result: Parcel(00000000 00000001 '........')`.
if [ -z "${GEAR_BUILDS:-}" ]; then
    GEAR_BUILDS="$GEAR_BUILDS 031c413cad00994e47abf7b0cb0a1b91 05a63aacb68fddd4f31f3ab737638c77 0991b7af01146bf54f3fcc8e1b73ca68"
    GEAR_BUILDS="$GEAR_BUILDS 154d71db3bf9e7560758e323af6482a4 1eda44002b70be8bd693cbe9cb2d6742 2c432b9b9187b5e79937dbaa88ce0618"
    GEAR_BUILDS="$GEAR_BUILDS 2e86536759f7f00c16ad111c69f6b41e 3062920642cde523a17b500740d109cb 3f6c3bf1258723cfa2a6dc75280f19fb"
    GEAR_BUILDS="$GEAR_BUILDS 6547c9802fefc0b217bb83829f0ad2ad 6835278a0bf38a81aaf54c6b4387c9f8 6a8b149291a76de52a00656728f4017e"
    GEAR_BUILDS="$GEAR_BUILDS 6ce5b26455a52f72de69ee0a7e82e861 7c99638e39c369c45fab9c485b103cf0 7e24fd9ed2b763e4437b387606f7ecc8"
    GEAR_BUILDS="$GEAR_BUILDS 85f94dc6b9f7b331b8edcb0ec2183261 8be85094a396c2a62380e32974befd7f a0de8ed6a423c24af19565b184fd112e"
    GEAR_BUILDS="$GEAR_BUILDS c08ee753b357b2b88c27972ddef895e1 c76b8209ef171739b177eb14e8df61dd da5c4d37f1b5509cc74af65245292a32"
    GEAR_BUILDS="$GEAR_BUILDS e4228caf0c7296955647cfd161c31d31 efbfceed274a0b58d092e89aeaa8c66e fbde8503ded1f0575b9be2d866af9b29"
    GEAR_BUILDS="$GEAR_BUILDS fd4b72063da9bbd799b4cbe14319468b"
fi
stock_gear_park() {
    local m r
    m=$(sum "$ROOT/system/framework/automotive.odex")
    [ -n "$m" ] || return 0
    case "$GEAR_BUILDS" in *"$m"*) ;; *) return 0 ;; esac
    r=$(service call com.hkmc.micom.system 36 2>/dev/null) || return 0
    case "$r" in
        *"Parcel(00000000 00000001"*) echo 1 ;;
        *"Parcel(00000000 00000000"*) echo 0 ;;
    esac
}
# HMG-API isn't installed alongside NEMESIS (2.0): the two take different approaches to the same
# core files (app_process, install-recovery.sh), and keeping both has been behind the worst failures
# (#397). Any of NEMESIS's own files on /system says it's installed: its binary, its app, or its
# LivePatch script at app_process. Not the factory `nemesis` service slot (init.daudio.rc), which is
# stock. Every install stops there, an update of an HMG-API that's already on the unit too: the
# owner removes NEMESIS (Wipe NEMESIS, which uninstalls HMG-API 1.x with it), restarts, and
# installs HMG-API on a unit with nothing of NEMESIS's left. HMGAPI_WITH_NEMESIS=1: install anyway,
# for maintainers and the off-car tests only (no stick file sets it, no message names it), as
# HMGAPI_FORCE is.
# What a finished Wipe NEMESIS leaves (its cmd_wipe): no LivePatch farm, no /data/nemesis, and
# app_process.real moved back to app_process when LivePatch's script was at app_process (when it
# wasn't, .real stays). The farm still there is a removal that didn't finish (nemesis_leftover),
# and the install stops on it too; .real and /data/nemesis left alone are only warnings
# (nemesis_real_left, nemesis_folder_left): nothing runs either without NEMESIS.
# what the stop says: NEMESIS itself, its LivePatch script left at app_process (that script would
# run whatever is in .real), or another leftover ($1 when the caller has it: nemesis_leftover reads
# all of /system). Each keeps the words "HMG-API isn't installed alongside NEMESIS": the USB
# stick's toast looks for them, and for the first words of the other cases below.
nemesis_stop() {
    local w v
    if [ -e "$ROOT/system/xbin/nemesis" ] || [ -e "$ROOT/system/app/NEMESIS.apk" ]; then
        w="NEMESIS is installed on this unit, and HMG-API isn't installed alongside NEMESIS, so nothing was changed."
        # the wipe runs each package's uninstall, HMG-API 1.x's too: before 1.1.0 that uninstall
        # could leave a unit that doesn't start under NEMESIS 1.17 (#397), and 1.1.0's install
        # repairs one an older uninstall already left so (its wrapper with no stock copy): there a
        # restart is what loses the unit, so that comes first
        if hmgapi_stock_lost; then
            echo "Don't restart the head unit: HMG-API from an earlier release is on it without its copy of the stock app_process, so Android may not start again after a restart (https://github.com/Open-HMG/HMG-API/issues/397). Install HMG-API 1.1.0 now, before any restart: it repairs this (https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0). Then uninstall NEMESIS with NEMESIS Manager (Wipe NEMESIS), restart, and install this release. $w"
            return
        fi
        w="$w To move to HMG-API, uninstall NEMESIS first with NEMESIS Manager (Wipe NEMESIS), restart the head unit, then install HMG-API."
        if hmgapi_on_unit; then
            v=$(hmgapi_version_on_unit)
            before_110 "$v"
            case $? in
                0) w="Update HMG-API to 1.1.0 before you wipe NEMESIS: HMG-API $v is on this unit, the wipe uninstalls it, and before 1.1.0 that uninstall can leave a unit that doesn't start (https://github.com/Open-HMG/HMG-API/issues/397, https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0). $w" ;;
                1) w="$w HMG-API $v is on this unit too, and the wipe uninstalls it: afterwards, get any mod that's missing again from Get mods." ;;
                *) w="$w HMG-API from an earlier release is on this unit too, and the wipe uninstalls it: if it's older than 1.1.0, update it to 1.1.0 first (https://github.com/Open-HMG/HMG-API/issues/397)." ;;
            esac
        fi
        echo "$w"
    elif nemesis_livepatch; then
        echo "NEMESIS's LivePatch script is still at /system/bin/app_process (left from an earlier NEMESIS removal), and HMG-API isn't installed alongside NEMESIS, so nothing was changed. Ask for help: https://github.com/Open-HMG/HMG-API/issues/new/choose"
    else
        echo "${1:-$(nemesis_leftover)}, and HMG-API isn't installed alongside NEMESIS or what its removal leaves, so nothing was changed. Ask for help, with this line: https://github.com/Open-HMG/HMG-API/issues/new/choose"
    fi
}
nemesis_installed() {
    [ -e "$ROOT/system/xbin/nemesis" ] || [ -e "$ROOT/system/app/NEMESIS.apk" ] || nemesis_livepatch
}
# nemesis_leftover: what an unfinished NEMESIS removal left that changes how the unit starts, as
# one line, or 1 when there's none. Wipe NEMESIS takes LivePatch's farms down before it deletes
# /data/nemesis: the farms are links in /system into /data/nemesis/livepatch, mounted, not on the
# disk, so a restart takes them down too (one still there: NEMESIS went without a restart since).
# Stock /system has links too (toolbox's, mksh, libGLESv2.so), all relative: none into /data in
# any stock build we've checked
nemesis_leftover() {
    local l
    if l=$(system_links_into_data) && [ -n "$l" ]; then
        echo "${l%% *} files in /system are links into /data, as NEMESIS LivePatch makes them (the first: ${l#* })"
    else
        return 1
    fi
}
# nemesis_real_left: app_process.real with NEMESIS gone (no binary, no app, no LivePatch script):
# one line, or 1. Only a warning: a Wipe NEMESIS leaves it when LivePatch's script wasn't at
# app_process, and nothing runs it without NEMESIS (after-nemesis.sh notes it the same way). It's
# still in zygote_files, so the install checks it like app_process (refused when it isn't a stock
# build HMG-API knows or HMG-API's wrapper), writes the wrapper there too, and the uninstall puts
# the stock bytes back: if NEMESIS comes back, its watchdog runs .real, and finds HMG-API's
nemesis_real_left() {
    [ -e "$ROOT/system/bin/app_process.real" ] && ! nemesis_installed || return 1
    echo "/system/bin/app_process.real is still there (NEMESIS LivePatch's; a Wipe NEMESIS leaves it when LivePatch's script wasn't at app_process). Nothing runs it without NEMESIS: HMG-API checks it like app_process and goes on."
}
# nemesis_folder_left: /data/nemesis, NEMESIS's own folder, still there with nothing else of
# NEMESIS's left: one line, or 1. Only a warning: without its binary nothing runs or reads it
# (its boot lines and LivePatch's farms check for the binary first), and the stops above (the
# binary, LivePatch's script, .real, links into /data) come before it. A finished Wipe NEMESIS
# deletes it; a wipe cut off while deleting it leaves it part-way
nemesis_folder_left() {
    [ -e "$ROOT/data/nemesis" ] || return 1
    echo "/data/nemesis, NEMESIS's own folder, is still there (a finished Wipe NEMESIS deletes it). Nothing runs it without NEMESIS, so HMG-API goes on."
}
# "<count> <first path>" of the links in /system that point into /data; nothing when there are none.
# One ls -lR (toolbox's, on the unit: no find): its "<dir>:" lines say where the next names are
system_links_into_data() {
    ls -lR "$ROOT/system" 2>/dev/null | {
        _d=/system _n=0 _first=
        while IFS= read -r _l; do
            case "$_l" in
                *" -> /data/"*)
                    _n=$((_n + 1))
                    if [ -z "$_first" ]; then _l=${_l%%" -> /data/"*}; _first=$_d/${_l##* }; fi ;;
                "$ROOT/system"*:) _d=${_l%:}; _d=${_d#$ROOT} ;;
            esac
        done
        [ $_n = 0 ] || echo "$_n $_first"
    }
}
# hmgapi_half_install: HMG-API's files on /system with no install record (an install that stopped
# part-way, or /data wiped since): the first one found, or 1. Only a warning: the install writes
# each of them again (put), and an HMG-API wrapper with no record is updated or repaired as ever
hmgapi_half_install() {
    local f
    [ -f "$ROOT/data/hmgapi/installed.txt" ] && return 1
    for f in /system/bin/hmgapid /system/bin/lpatch /system/lib/libhmgapi_hook.so /system/framework/hmgapi-hook.jar /system/bin/app_process.hmgapi-stock; do
        [ -e "$ROOT$f" ] && { echo "$f"; return 0; }
    done
    return 1
}
# hmgapi_record_lost: HMG-API's wrapper is on /system (its stock copy is there), but /data was wiped
# since (a factory reset): no install record, no stock backup, no record of the files the engine
# changed. An install that stopped part-way has the backup, which goes down first. Kept as
# state/record-lost (install.sh, uninstall.sh), for the engine and later runs, until HMG-API is off
# /system.
hmgapi_record_lost() {
    local d=$ROOT/data/hmgapi
    [ -f "$d/state/record-lost" ] && return 0
    [ -f "$ROOT/system/bin/app_process.hmgapi-stock" ] || return 1
    [ ! -f "$d/installed.txt" ] && [ ! -f "$d/state/files.json" ] && [ ! -f "$d/stock/system/bin/app_process" ]
}
# half_uninstalled MD5: MD5, the live app_process's, is the stock backup's and HMG-API's own files are
# still on /system: an uninstall that stopped or was cut off, not a firmware update (which takes those
# files away too), so its records and stock copies are still good
half_uninstalled() {
    [ -n "$1" ] && [ -f "$ROOT/system/bin/hmgapid" ] && [ -f "$ROOT/system/framework/hmgapi-hook.jar" ] \
        && [ "$(sum "$ROOT/data/hmgapi/stock/system/bin/app_process")" = "$1" ]
}
RECORD_LOST="/data was wiped (a factory reset?) while HMG-API was on /system, and with it the stock copies and the record of the /system files HMG-API and mods changed. HMG-API can't tell those files from stock ones, so they stay as they are, except HMG-API's own Wi-Fi feature files"
FIRMWARE_BACK="Installing the head unit's own firmware again (the same version, by USB) puts every /system file back."
# hmgapi_own_features: the base state's two Wi-Fi feature files, when they have exactly the bytes
# HMG-API writes (the engine's featureXml, ownFeature), one path per line. They count as HMG-API's
# only when hmgapi_record_lost says it was here before. Never another feature's file: stock builds
# ship some with these very bytes (com.hkmc.hardware.ev), and those must stay
hmgapi_own_features() {
    local f n
    for n in com.hkmc.software.wifihotspot android.hardware.wifi; do
        f=/system/etc/permissions/$n.xml
        # the "." keeps the last newline, which $(...) would drop
        [ "$(cat "$ROOT$f" 2>/dev/null; echo .)" = "<permissions>
    <feature name=\"$n\" />
</permissions>
." ] && echo "$f"
    done
    return 0
}
# hmgapi_commented_features: this car's featurexml.cfg when feature lines in it are commented out, or
# 1. HMG-API and mods comment them out just like that, but the firmware may have had some that way,
# so it's only named, never edited
hmgapi_commented_features() {
    local o f
    o=$(getprop ro.mobis.onebindir 2>/dev/null)
    f=/system/onebin/$o/featurexml.cfg
    [ -n "$o" ] && grep -q '^#-/system/etc/permissions/' "$ROOT$f" 2>/dev/null && echo "$f"
}
# The boot scripts: what's in them besides the stock lines and HMG-API's block, as one line, or 1.
# Only a warning: another tool's boot steps still run at every start, next to HMG-API's.
# install-recovery.sh: no stock build has one (NEMESIS made it, HMG-API makes it when it's
# missing, and a finished Wipe NEMESIS deletes it), so any line HMG-API didn't write is another's.
# qb_runtime.sh: every build has one; QB_STOCK holds the md5s of the stock versions (two, the same
# in every 2026 build checked). With HMG-API's block out it must be one of them, or (an update
# from a release that wrote the lines back with echo, which can change their bytes) the same as
# the copy HMG-API kept at its first install, when that copy is a stock version.
QB_STOCK="228bd1f75d659d33d1929c999e8d6cba 31f72c62ab53a1994c29a85788656c52"
qb_stock() {   # <file>: one of the stock qb_runtime.sh versions (QB_STOCK)
    local s m
    s=$(sum "$1")
    [ -n "$s" ] || return 1
    for m in $QB_STOCK; do [ "$m" = "$s" ] && return 0; done
    return 1
}
# hook_echoed <md5> <stock copy>: <md5> is the stock copy as an older release wrote it back. Before
# #436, hook_strip and hook_add wrote each line again with a plain echo, which on the unit's mksh
# expands backslashes: qb_runtime.sh's "\x1b[1;31m" became an ESC byte, so no stock md5 and no
# backup matches it with only HMG-API's block taken out. The same loop in the same shell gives the
# same bytes; each install of such a release did it once more, so a few rounds, until it stays.
hook_echoed() {
    local want=$1 in=$2 t=$2.echoed.$$ n=0 was
    cp "$in" "$t" || return 1
    while [ $n -lt 4 ]; do
        was=$(sum "$t")
        while IFS= read -r _l || [ -n "$_l" ]; do echo "$_l"; done < "$t" > "$t.next" || break
        mv "$t.next" "$t" || break
        [ "$(sum "$t")" = "$want" ] && { rm -f "$t"; return 0; }
        [ "$(sum "$t")" = "$was" ] && break
        n=$((n + 1))
    done
    rm -f "$t" "$t.next"
    return 1
}
boot_script_foreign() {   # <path>
    local f=$ROOT$1 n=0 l s b m in=0 t
    [ -f "$f" ] || return 1
    case "$1" in
        */install-recovery.sh)
            while IFS= read -r l || [ -n "$l" ]; do
                case "$l" in
                    "$HOOK_BEGIN"*) in=1; continue ;;
                    "$HOOK_END"*) in=0; continue ;;
                esac
                [ $in = 1 ] && continue
                case "$l" in ''|'#!/system/bin/sh'|'# HMGAPI_CREATED'|'exit 0') ;; *) n=$((n + 1)) ;; esac
            done < "$f"
            [ $n = 0 ] && return 1
            grep -q -i -e 'nemesis watchdog' -e 'xbin/nemesis' "$f" && t=" (NEMESIS's start, which does nothing without it)"
            echo "$1 has $n lines that aren't HMG-API's, and stock firmware has no such file: another tool's boot steps$t"
            ;;
        */qb_runtime.sh)
            t=$ROOT/data/hmgapi/.qb-check.$$
            mkdir -p "${t%/*}" 2>/dev/null
            hook_settle "$f" "$t" || { rm -f "$t"; return 1; }
            s=$(sum "$t")
            for m in $QB_STOCK; do [ "$m" = "$s" ] && { rm -f "$t"; return 1; }; done
            b=$ROOT/data/hmgapi/stock$1
            if [ -s "$b" ] && [ ! -f "$b.absent" ] && qb_stock "$b"; then
                hook_settle "$b" "$t.then" && [ "$(sum "$t")" = "$(sum "$t.then")" ] && { rm -f "$t" "$t.then"; return 1; }
                hook_echoed "$(sum "$t")" "$b" && { rm -f "$t" "$t.then"; return 1; }
            fi
            rm -f "$t" "$t.then"
            grep -q NEMESIS_QB_HOOK "$f" && t=" (NEMESIS's boot hook is in it, which does nothing without NEMESIS)" || t=
            echo "$1 isn't a stock version HMG-API knows with HMG-API's block taken out: other lines in it run at every start$t"
            ;;
        *) return 1 ;;
    esac
}
# HMG-API already on the unit: its wrapper anywhere in the zygote chain, its stock copy, or its
# install record. Not a way past the gate any more (2.0): it tells the stop to say that the wipe
# takes HMG-API 1.x with it, and which release to be on first.
hmgapi_on_unit() {
    local f
    [ -e "$ROOT/system/bin/app_process.hmgapi-stock" ] || [ -f "$ROOT/data/hmgapi/installed.txt" ] && return 0
    for f in $(zygote_files); do is_wrapper "$ROOT$f" && return 0; done
    return 1
}
# hmgapi_stock_lost: HMG-API's wrapper in the zygote chain with no stock binary behind it
# (app_process.hmgapi-stock): what an uninstall before 1.1.0 left under NEMESIS 1.17's script
# (#397). The zygote running now started before that, so it goes on; the next start runs the
# wrapper, which has nothing to run (1.x's wrapper has no fallback). zygote_lost's rule, so this
# and whatever decides on a restart (the USB sticks) never disagree
hmgapi_stock_lost() {
    local w
    w=$(zygote_lost) || return 1
    case "$w" in *"HMG-API's wrapper"*) return 0 ;; esac
    return 1
}
# zygote_lost: the next start runs no zygote, so Android doesn't come up: one line why, or 1
# when it does. Init runs app_process; NEMESIS LivePatch's script there runs app_process.real,
# and with NEMESIS installed its watchdog can put that script back over app_process at the next
# start (#396), so .real counts then too. A binary that isn't HMG-API's wrapper runs as it is. A
# wrapper runs app_process.hmgapi-stock, which has to be a binary and not a wrapper itself. Only
# 2.0's wrapper (the only one that names the /data backup; 1.0.x's and 1.1.0's don't) falls back
# to that backup when the copy can't run: 1.x's have no fallback, and their stock copy gone is
# #397. Whatever restarts the unit for an install or uninstall asks this first. The DSP stick's
# troubleShooter has its own copy (it goes alone into the DSP tar, and must answer with no payload
# on the stick): install/usb/test.sh runs both on the same trees.
zygote_lost() {
    local a=$ROOT/system/bin/app_process r=$ROOT/system/bin/app_process.real z f
    if is_livepatch_script "$a"; then z=$r
    elif { [ -e "$ROOT/system/xbin/nemesis" ] || [ -e "$ROOT/system/app/NEMESIS.apk" ]; } && [ -e "$r" ]; then z="$a $r"
    else z=$a
    fi
    for f in $z; do
        if ! is_runnable "$f"; then echo "${f#$ROOT} isn't a binary, so nothing would start Android"; return 0; fi
        grep -q app_process.hmgapi-stock "$f" 2>/dev/null || continue
        zygote_stock "$ROOT/system/bin/app_process.hmgapi-stock" && continue
        grep -q /data/hmgapi/stock/system/bin/app_process "$f" 2>/dev/null \
            && zygote_stock "$ROOT/data/hmgapi/stock/system/bin/app_process" && continue
        echo "${f#$ROOT} is HMG-API's wrapper with no stock app_process it can run (https://github.com/Open-HMG/HMG-API/issues/397)"
        return 0
    done
    return 1
}
# zygote_stock FILE: a binary that isn't HMG-API's wrapper (what a wrapper can run)
zygote_stock() { is_runnable "$1" && ! grep -q app_process.hmgapi-stock "$1" 2>/dev/null; }
# is_runnable FILE: an ARM ELF32 binary in one piece, what zygote_lost counts as one that runs:
# its header (32-bit, little-endian, ARM, executable or shared), its program headers inside the
# file, at least one loaded segment, and every loaded segment's bytes inside the file. "?ELF" first
# isn't enough: a write cut off part-way leaves that (Isaac on #602). hmgapid's is_runnable is the
# same rule (core/hmgapid/test.sh runs both). Nothing 16 MiB or larger counts (no app_process is),
# which keeps the shell's arithmetic small (mksh's is 32-bit).
is_runnable() {
    local f=$1 n o e
    set -- $(elf_bytes "$f" 0 52)
    [ $# = 52 ] && [ "$1$2$3$4$5$6$7" = 7f454c46010101 ] || return 1
    case "${17}${18}" in 0200|0300) ;; *) return 1 ;; esac      # e_type: executable or shared
    [ "${19}${20}" = 2800 ] && [ "${43}${44}" = 2000 ] || return 1  # e_machine ARM, e_phentsize 32
    [ "${32}" = 00 ] && [ "${46}" = 00 ] || return 1
    o=$(hex_value "${31}${30}${29}") && n=$(hex_value "${45}") || return 1   # e_phoff, e_phnum
    [ "$n" -ge 1 ] && [ "$n" -le 64 ] || return 1
    set -- $(elf_bytes "$f" "$o" $((n * 32)))
    [ $# = $((n * 32)) ] || return 1
    e=1
    while [ $# -ge 32 ]; do
        if [ "$1$2$3$4" = 01000000 ]; then                          # PT_LOAD
            e=0
            [ "$8" = 00 ] && [ "${20}" = 00 ] || return 1
            o=$(hex_value "$7$6$5") && n=$(hex_value "${19}${18}${17}") || return 1   # p_offset, p_filesz
            [ "$n" = 0 ] || [ -n "$(elf_bytes "$f" $((o + n - 1)) 1)" ] || return 1
        fi
        shift 32
    done
    return $e
}
# elf_bytes FILE OFFSET COUNT: those bytes as two-digit hex words (fewer at the end of the file):
# od where there is one (the test hosts), else toolbox hd (the units have no od). hd prints
# "<offset>: " then up to 16 "%02x " and " s <sum>", and "sum <sum>" at the end.
# HMGAPI_TEST_HD=1: hd even with od there (the tests' stand-in for the unit's).
elf_bytes() {
    local l w
    if [ "${HMGAPI_TEST_HD:-}" != 1 ] && command -v od > /dev/null 2>&1; then
        command od -An -tx1 -v -j "$2" -N "$3" "$1" 2> /dev/null   # only where there is one
        return 0
    fi
    hd -b "$2" -c "$3" "$1" 2> /dev/null | while read -r l; do
        set -- $l
        case "$1" in *:) shift ;; *) continue ;; esac
        for w in "$@"; do
            case "$w" in [0-9a-f][0-9a-f]) echo "$w" ;; *) break ;; esac
        done
    done
}
# hex_value HEX: its value (no 16# in dash, nor 0x everywhere): fails on anything but hex digits
hex_value() {
    local r=$1 v=0 d
    [ -n "$r" ] || return 1
    while [ -n "$r" ]; do
        d=${r%"${r#?}"}; r=${r#?}
        case "$d" in
            [0-9]) ;; a) d=10 ;; b) d=11 ;; c) d=12 ;; d) d=13 ;; e) d=14 ;; f) d=15 ;;
            *) return 1 ;;
        esac
        v=$((v * 16 + d))
    done
    echo "$v"
}
# hmgapi_version_on_unit: the release HMG-API's install record names (every release writes
# "version <v>" into installed.txt), or nothing
hmgapi_version_on_unit() {
    local k v r
    [ -f "$ROOT/data/hmgapi/installed.txt" ] || return 0
    while read -r k v r; do
        [ "$k" = version ] && { echo "$v"; return 0; }
    done < "$ROOT/data/hmgapi/installed.txt"
}
# version_cmp A B: prints <, = or > (A against B) in the engine's order (Version.java: semver, up
# to three numbers with missing ones 0, a "-tag" below its release and compared one dot-separated
# identifier at a time, numbers below words, fewer identifiers first; "+build" and a leading "v"
# ignored). Nothing, and 1, when either isn't a version. Shell only (no awk, sed, cut or expr on
# the unit), and no arithmetic on the numbers (mksh's is 32-bit): they compare as digit strings.
version_cmp() {
    local a=${1#v} b=${2#v} ta= tb= x y i c
    a=${a%%+*}; b=${b%%+*}
    case "$a" in *-*) ta=${a#*-}; a=${a%%-*} ;; esac
    case "$b" in *-*) tb=${b#*-}; b=${b%%-*} ;; esac
    [ -n "$a" ] && [ -n "$b" ] || return 1
    case "$a$b" in ''|*[!0-9.]*) return 1 ;; esac
    for i in 1 2 3; do
        x=${a%%.*}; y=${b%%.*}
        case "$a" in *.*) a=${a#*.} ;; *) a= ;; esac
        case "$b" in *.*) b=${b#*.} ;; *) b= ;; esac
        c=$(_vc_num "${x:-0}" "${y:-0}")
        [ "$c" = = ] || { echo "$c"; return 0; }
    done
    if [ "$ta" = "$tb" ]; then echo =; return 0; fi
    [ -z "$ta" ] && { echo ">"; return 0; }   # 2.0.0 > 2.0.0-beta
    [ -z "$tb" ] && { echo "<"; return 0; }
    while :; do
        x=${ta%%.*}; y=${tb%%.*}
        if _vc_isnum "$x" && _vc_isnum "$y"; then c=$(_vc_num "$x" "$y")
        elif _vc_isnum "$x"; then c="<"   # rc.1 < rc.a
        elif _vc_isnum "$y"; then c=">"
        else c=$(_vc_str "$x" "$y")
        fi
        [ "$c" = = ] || { echo "$c"; return 0; }
        case "$ta" in *.*) ta=${ta#*.} ;; *) ta= ;; esac
        case "$tb" in *.*) tb=${tb#*.} ;; *) tb= ;; esac
        if [ -z "$ta" ] && [ -z "$tb" ]; then echo =; return 0; fi
        [ -z "$ta" ] && { echo "<"; return 0; }   # rc < rc.1
        [ -z "$tb" ] && { echo ">"; return 0; }
    done
}
# a semver numeric identifier: digits only, no leading zero
_vc_isnum() { case "$1" in ''|*[!0-9]*|0?*) return 1 ;; esac; return 0; }
# two digit strings as numbers: leading zeros off, then the longer is bigger, then digit by digit
_vc_num() {
    local x=$1 y=$2
    while case "$x" in 0?*) true ;; *) false ;; esac; do x=${x#0}; done
    while case "$y" in 0?*) true ;; *) false ;; esac; do y=${y#0}; done
    if [ ${#x} -ne ${#y} ]; then [ ${#x} -lt ${#y} ] && echo "<" || echo ">"; return 0; fi
    _vc_str "$x" "$y"
}
# two strings in ASCII order, for what versions hold ([-.0-9A-Za-z]; anything else sorts last)
_VC_ASCII='-.0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz'
_vc_str() {
    local a=$1 b=$2 x y
    while [ -n "$a" ] && [ -n "$b" ]; do
        x=${a%"${a#?}"}; y=${b%"${b#?}"}
        if [ "$x" != "$y" ]; then
            x=${_VC_ASCII%%"$x"*}; y=${_VC_ASCII%%"$y"*}
            [ ${#x} -lt ${#y} ] && echo "<" || echo ">"
            return 0
        fi
        a=${a#?}; b=${b#?}
    done
    if [ -z "$a" ] && [ -z "$b" ]; then echo =; elif [ -z "$a" ]; then echo "<"; else echo ">"; fi
}
# before_110 <version>: 0 when it's older than 1.1.0 (1.1.0's pre-releases too: rc.10 is 1.1.0's
# code, and updating it to 1.1.0 costs nothing), 1 when it's 1.1.0 or newer, 2 when it can't be read
# (none, or not x.y.z). Shell only: no awk, sed or cut on the unit
before_110() {
    local v=$1 pre= a b c
    case "$v" in *-*) pre=1; v=${v%%-*} ;; esac
    case "$v" in *.*.*) ;; *) return 2 ;; esac
    a=${v%%.*}; v=${v#*.}; b=${v%%.*}; c=${v#*.}
    case "$a.$b.$c" in *[!0-9.]*|.*|*..*|*.) return 2 ;; esac
    case "$c" in *.*) return 2 ;; esac
    [ "$a" -lt 1 ] && return 0; [ "$a" -gt 1 ] && return 1
    [ "$b" -lt 1 ] && return 0; [ "$b" -gt 1 ] && return 1
    [ "$c" -gt 0 ] && return 1
    [ -n "$pre" ] && return 0
    return 1
}

# NEMESIS 1.17's LivePatch puts its own shell script at /system/bin/app_process (its watchdog
# writes it again on every boot, LivePatch package or not) and runs app_process.real, which
# holds whatever binary it found there first: stock, or HMG-API's wrapper. Under that script
# HMG-API's wrapper goes into app_process.real and the uninstall gives the stock binary back
# there; app_process itself stays NEMESIS's. Writing app_process instead lasts one boot, and
# an uninstall that did would leave .real running a wrapper whose stock copy is gone: no zygote.
nemesis_livepatch() { is_livepatch_script "$ROOT/system/bin/app_process"; }
# a file that is NEMESIS 1.17's LivePatch script (its first two lines; native/livepatch.c
# is_wrapper), wherever it is: never a stock binary
is_livepatch_script() {
    local a= b=
    { read -r a; read -r b; } 2>/dev/null < "$1"   # 2> first: a file that isn't there says nothing
    [ "$a" = "#!/system/bin/sh" ] || return 1
    case "$b" in "# NEMESIS LivePatch"*) return 0 ;; esac
    return 1
}
# is_binary FILE: an ELF binary by its first four bytes: not empty, not a script, not missing. A
# stock app_process is one. A copy that was cut short still starts like one, so a copy is also
# checked by md5 against what it was made from.
is_binary() {
    [ -s "$1" ] || return 1
    case "$(dd if="$1" bs=4 count=1 2>/dev/null)" in ?ELF) return 0 ;; esac
    return 1
}
# is_wrapper FILE: an HMG-API zygote wrapper, never stock: every version's names the stock copy it
# runs. $WRAP, when set: the md5 of the one this release installs (install.sh) or the one that is
# installed (uninstall.sh, from installed.txt).
is_wrapper() { { [ -n "$WRAP" ] && [ "$(sum "$1")" = "$WRAP" ]; } || grep -q app_process.hmgapi-stock "$1" 2>/dev/null; }
# not_stock FILE: can't be a stock app_process: an HMG-API wrapper, NEMESIS 1.17's LivePatch
# script, or anything else that isn't a binary (another tool's script, an empty file, no file).
# install.sh and uninstall.sh both ask this, so neither keeps nor puts back what the other refuses.
not_stock() { is_wrapper "$1" || is_livepatch_script "$1" || ! is_binary "$1"; }
# the zygote binaries HMG-API wraps and gives back (/system paths, space-separated): app_process
# unless it's NEMESIS's script, and app_process.real whenever it's there. NEMESIS's watchdog runs
# .real from its next boot whatever app_process holds now: an older HMG-API's update or uninstall
# wrote over NEMESIS's script and left the wrapper before it in .real (#396). Empty: NEMESIS's
# script with no .real.
zygote_files() {
    local z=
    nemesis_livepatch || z=/system/bin/app_process
    [ -f "$ROOT/system/bin/app_process.real" ] && z="${z:+$z }/system/bin/app_process.real"
    echo "$z"
}
# what a refusal for an app_process build HMG-API hasn't checked asks of the owner (install.sh,
# uninstall.sh; the USB installer's toast says the same in short)
ASK_BUILD="HMG-API only takes app_process builds it has checked, and this one isn't checked yet. Please open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose with this line, your car and its head unit software version (e.g. 260507)"
REMOUNTED=
fail() {
    log "FAIL: $1"
    progress_end failed "$1"
    [ -n "$REMOUNTED" ] && remount ro >/dev/null 2>&1
    exit 1
}

# gear_gate <what> [warn]: an install only starts in P (the engine's ParkGate, hmgapid reboot):
# shifting into reverse while one runs can cut it off half done (2026-11-27: a NEMESIS install,
# no HMG-API, cut off that way left a unit that didn't start). Read through a running hmgapid
# (`vehicle gear.park`, HMG-API's vehicle service); with no answer there (no hmgapid yet, as on
# a first install, or its vehicle service isn't up), the car's own system service, read
# straight (stock_gear_park, #489). Not
# in P: exit 75, nothing changed, no override. warn (the uninstall, the way back to stock): not
# in P is a warning, and on, so a car whose map reads P wrong is never kept from stock. No
# reading from either: a warning to keep the car in P, and on: these routes (USB stick,
# NEMESIS, adb) have no one to ask, and the owner who started it is the override. HMGAPI_HMGAPID: a stand-in, for off-car
# tests (with ROOT and none, no check).
# GEAR_OK: its go-ahead for the engine's own check (ParkGate), which reads the gear only through
# hmgapid: --gear-unknown-ok once it read P, or warned with no reading and went on; else empty.
# Not with Android down either (adb on a unit that doesn't start, say): an apply there reads
# Android's settings wrong and would record that as stock. It waits for Apply changes.
# The engine still refuses when hmgapid reads "not in P".
gear_gate() {
    local what=$1 mode=${2:-} h=${HMGAPI_HMGAPID:-} g=
    GEAR_OK=
    if [ -z "$h" ]; then
        [ -n "$ROOT" ] && return 0
        h=/system/bin/hmgapid
    fi
    [ -x "$h" ] && set -- $("$h" vehicle gear.park 2>/dev/null) && [ "$1" = gear.park ] && g=$2
    case "$g" in 0|1) ;; *) if type stock_gear_park >/dev/null 2>&1; then g=$(stock_gear_park); fi ;; esac
    case "$g" in
        1) log "in P: keep the car in P until $what is done"; GEAR_OK=--gear-unknown-ok ;;
        0) if [ "$mode" = warn ]; then
               log "warning: the car doesn't read as in P; going on, since $what goes back to stock (a wrong reading mustn't keep a car from stock). Shift to P and keep it there until $what is done."
               return 0
           fi
           log "FAIL: the car isn't in P, and $what only starts in P (shifting into reverse while it runs can cut it off half done). Shift to P, stay there, and start again. Nothing was changed."
           progress_end failed "The car isn't in P: shift to P and start again. Nothing was changed."
           exit 75 ;;
        *) log "warning: the gear can't be read, so HMG-API can't check that the car is in P: keep it in P until $what is done"
           if [ "$(getprop sys.boot_completed 2>/dev/null)" = 1 ]; then GEAR_OK=--gear-unknown-ok; fi ;;
    esac
}
# gear_still <what>: before a later step that takes GEAR_OK (minutes after gear_gate): the car's
# own system service reading "not in P" by now takes the go-ahead back
gear_still() {
    [ -n "$GEAR_OK" ] && [ "$(stock_gear_park)" = 0 ] || return 0
    GEAR_OK=
    log "warning: the car doesn't read as in P any more: shift to P and keep it there until $1 is done"
}

# ---- Progress: what the HMG-API app's progress screen (ProgressActivity) shows, for
# install.sh and uninstall.sh on every route. One file, /data/hmgapi/public/progress, replaced
# whole at each step (written beside it, then renamed), readable by the app:
#   op install|update|uninstall, version, step N of steps, text (the step), state
#   running|done|failed, result (one line), restart no|owner|auto (the USB stick restarts by
#   itself), source (HMGAPI_SOURCE: usb, usbentry, app, adb), pid (this script: the screen tells a run
#   that stopped halfway), shown 1 once the screen was started.
# The screen is started only with Android up, the app installed and the car in P by an explicit
# reading (the stock gear reading, else HMG-API's): never over the reverse camera. Without it,
# the routes' own messages (the USB stick's toasts, adb's output) are all there is.
PROGRESS=
progress_begin() {   # <op> <steps>
    PROGRESS=$D/public/progress P_OP=$1 P_M=$2 P_N=0 P_TEXT= P_STATE=running P_RESULT= P_RESTART=no P_SHOWN=
    mkdir -p "$D/public" 2>/dev/null && chmod 711 "$D" && chmod 755 "$D/public" || { PROGRESS=; return 0; }
    progress_write
    progress_show
}
# the pids of home Wi-Fi's keepers (hmgapid's service "hmgapi wifi": wifi.sh with only its hash after it; down, back and the
# other calls aren't). From /proc: services.status no longer names one that was switched off and is still ending
wifi_keepers() {
    local d c
    for d in "$ROOT"/proc/[0-9]*; do
        c=; { read -r c < "$d/comm"; } 2>/dev/null; [ "$c" = sh ] || continue   # first: reading the arguments of a stuck app hangs
        c=; { read -r c < "$d/cmdline"; } 2>/dev/null   # its arguments, run together (the NULs dropped)
        case $c in */state/wifi.sh*) c=${c##*/state/wifi.sh} ;; *) continue ;; esac
        case $c in ""|*[!0-9a-f]*) ;; *) echo "${d##*/}" ;; esac
    done
}
# the uninstall: waits until none is left, <seconds> at most; then they're killed, with what they started, and 1
wifi_keeper_end() {   # <seconds>
    local n=0 p l="$ROOT/data/hmgapi/state/services.txt"
    [ -n "$(wifi_keepers)" ] || return 0
    log "waiting: home Wi-Fi is ending (up to $1 s). Keep the car in P"
    # hmgapid tells it to end. Not again: the signal would also reach what it's in the middle of. No hmgapid: from here
    "$ROOT/system/bin/hmgapid" ping >/dev/null 2>&1 || for p in $(wifi_keepers); do kill "$p" 2>/dev/null; done
    while p=$(wifi_keepers); [ -n "$p" ]; do
        if [ $n -ge "$1" ]; then
            for p in $p; do kill -9 "-$p" 2>/dev/null; kill -9 "$p" 2>/dev/null; done
            return 1
        fi
        [ ! -s "$l" ] || : > "$l"   # a setting or driver profile changed meanwhile: the engine wrote the list again
        n=$((n + 1)); sleep 1
    done
    [ ! -s "$l" ] || : > "$l"
    return 0
}
progress() {   # <step> <text>
    [ -n "$PROGRESS" ] || return 0
    P_N=$1 P_TEXT=$2
    log "[$1/$P_M] $2"
    progress_write
}
# A restart is never offered when the next start would run no zygote (zygote_lost: #397's
# window, or anything else that left the chain without a stock app_process): the screen says not
# to restart instead, with no restart button, and P_LOST says why for the caller's last line.
# With a zygote to start again (a repair), the app's don't-restart notice (public/restart-lost,
# boot.sh) goes, and its "Restart needed" (public/restart-needed) is back.
progress_end() {   # done|failed <result> [no|owner|auto]
    P_LOST=
    if [ "${3:-no}" != no ] && P_LOST=$(zygote_lost); then
        log "don't restart the head unit: $P_LOST"
    else
        P_LOST=
        # boot.sh's don't-restart notice (hmgapid refused the restart, 78) is out of date once
        # this run left a zygote to start: the app would keep saying not to restart
        # boot.sh took "Restart needed" away when it wrote the notice, and that restart is still
        # owed (the owner may pick Later): it comes back, until the next start clears both
        if [ -f "$ROOT/data/hmgapi/public/restart-lost" ] && ! zygote_lost > /dev/null; then
            rm -f "$ROOT/data/hmgapi/public/restart-lost"
            : > "$ROOT/data/hmgapi/public/restart-needed" && chmod 644 "$ROOT/data/hmgapi/public/restart-needed"
            log "the next start runs a zygote again: the don't-restart notice is gone, Restart needed is back"
        fi
    fi
    [ -n "$PROGRESS" ] || return 0
    P_STATE=$1 P_RESULT=$2 P_RESTART=${3:-no}
    [ -n "$P_LOST" ] && P_RESTART=no
    [ "$1" = done ] && P_N=$P_M
    progress_write
}
progress_write() {
    { echo "op=$P_OP"; echo "version=$VERSION"; echo "step=$P_N"; echo "steps=$P_M"; echo "text=$P_TEXT"
      echo "state=$P_STATE"; echo "result=$P_RESULT"; echo "restart=$P_RESTART"; echo "source=${HMGAPI_SOURCE:-}"
      echo "pid=$$"; echo "shown=$P_SHOWN"
      # the USB-entry agent found a recovery boot someone else set (install/usbentry/matagent)
      if [ "$HMGAPI_RECOVERY_ARMED" = 1 ]; then echo "recovery=armed"; fi
      # the next start would run no zygote (progress_end): the screen says don't restart
      if [ -n "${P_LOST:-}" ]; then echo "lost=$P_LOST"; fi; } > "$PROGRESS.new" 2>/dev/null \
        && chmod 644 "$PROGRESS.new" && mv "$PROGRESS.new" "$PROGRESS" 2>/dev/null
}
# start the screen once it can be shown: again after the app was installed (an update replaces
# the app under it, which closes it). ROOT (off-car tests): only with HMGAPI_TEST_SHOW=1, through
# the test's own getprop, service and am.
progress_show() {
    [ -n "$PROGRESS" ] || return 0
    [ -z "$ROOT" ] || [ "$HMGAPI_TEST_SHOW" = 1 ] || return 0
    [ "$(getprop sys.boot_completed 2>/dev/null)" = 1 ] || return 0
    [ -d "$ROOT/data/data/hmgapi.app" ] || return 0
    in_park || { log "progress screen: not shown (the car isn't in P by a reading)"; return 0; }
    am start -n hmgapi.app/.ProgressActivity >/dev/null 2>&1 || return 0
    P_SHOWN=1; progress_write
}
# in P by an explicit reading: the car's own system service, else HMG-API's vehicle service
in_park() {
    local g
    g=$(stock_gear_park)
    if [ -z "$g" ] && [ -x "$ROOT/system/bin/hmgapid" ]; then
        case "$("$ROOT/system/bin/hmgapid" vehicle gear.park 2>/dev/null)" in *"gear.park 1"*) g=1 ;; esac
    fi
    [ "$g" = 1 ]
}
# Installer versions: the release forms emitted by HMG-API (x.y.z and
# x.y.z-alpha.N/-beta.N/-rc.N). Unknown forms keep the on-unit uninstaller.
# Build metadata does not change precedence. Bounded decimal fields also avoid
# octal interpretation and overflow in the head unit's shell arithmetic/tests.
uninstall_version_key() {
    local v=${1%%+*} core pre stage=3 n=0 part key= oldifs=$IFS
    core=${v%%-*}
    case "$core" in ''|*[!0-9.]*|.*|*.|*..*) return 1 ;; esac
    IFS=.; set -- $core; IFS=$oldifs
    [ $# = 3 ] || return 1
    for part in "$@"; do
        [ ${#part} -le 9 ] || return 1
        while [ "${part#0}" != "$part" ]; do part=${part#0}; done
        key="$key${part:-0} "
    done
    case "$v" in
        *-*)
            pre=${v#*-}
            case "$pre" in
                alpha.*) stage=0; n=${pre#alpha.} ;;
                beta.*) stage=1; n=${pre#beta.} ;;
                rc.*) stage=2; n=${pre#rc.} ;;
                *) return 1 ;;
            esac
            case "$n" in ''|*[!0-9]*|0?*) return 1 ;; esac
            [ ${#n} -le 9 ] || return 1 ;;
    esac
    echo "$key$stage $n"
}
# payload_uninstaller_ok <payload dir> <installed.txt> <on-unit uninstall.sh>:
# a missing on-unit script needs recovery regardless of the recorded version.
# Otherwise only use a payload whose version is known to be at least as new.
payload_uninstaller_ok() {
    local k v rest pv a b x y
    [ -f "$3" ] || return 0
    [ -f "$2" ] || return 1
    while read -r k v rest; do [ "$k" = version ] && break; done < "$2"
    [ "$k" = version ] && [ -n "$v" ] || return 1
    pv=$(cat "$1/VERSION" 2>/dev/null)
    a=$(uninstall_version_key "$pv") || return 1
    b=$(uninstall_version_key "$v") || return 1
    while :; do
        x=${a%% *}; y=${b%% *}
        [ "$x" -gt "$y" ] && return 0
        [ "$x" -lt "$y" ] && return 1
        [ "$a" != "${a#* }" ] || return 0
        a=${a#* }; b=${b#* }
    done
}

# The boot hook: `hmgapid boot`, which returns at once (the boot script goes straight on
# to NEMESIS's start) and, detached, starts hmgapid and runs /data/hmgapi/boot.sh
# (HMG-API's boot steps) once per boot.
hook_block() {
    echo "$HOOK_BEGIN (HMG-API: starts hmgapid. HMG-API's uninstall removes this block.)"
    echo 'if [ -x /system/bin/hmgapid ]; then /system/bin/hmgapid boot; fi'
    echo "$HOOK_END"
}

# hook_line <line>: the line and a newline, byte for byte. Never echo: the unit's mksh and dash
# (the off-car tests) both expand backslashes in echo's arguments, so "\\" became "\" and a
# "\c" ended the output there, cutting the line short and joining the next one to it (a stock
# line like V="x\cY" left an unclosed quote, and the boot script no longer ran). On the unit:
# mksh's `print -r`. A shell without it (dash in the off-car tests; the unit has no printf):
# echo with every backslash doubled, which an expanding echo turns back into one. Either is
# checked here on a line with backslashes; with neither exact, nothing is written (hook_add
# fails, the file stays as it is). A leading "-" goes as \0055, so echo never takes a line
# like "-n" for an option; hook_add's check catches anything else.
hook_echo() {
    _r=$1; _o=
    while :; do
        case "$_r" in
            *\\*) _o="$_o${_r%%\\*}\\\\"; _r=${_r#*\\} ;;
            *) break ;;
        esac
    done
    _o=$_o$_r
    case "$_o" in -*) _o="\\0055${_o#-}" ;; esac
    echo "$_o"
}
# hook_cat: a here-document, exact in any shell (an expanded parameter's backslashes aren't read
# again), for a shell with neither (bash, whose echo leaves backslashes as they are): one cat per
# line, so only where the two above don't fit
hook_cat() {
    cat <<HMGAPI_LINE
$1
HMGAPI_LINE
}
if [ "$(print -r -- 'a\\c\n' 2>/dev/null)" = 'a\\c\n' ]; then
    hook_line() { print -r -- "$1"; }
elif [ "$(hook_echo 'a\\c\n\x41')" = 'a\\c\n\x41' ] && [ "$(hook_echo '-n')" = '-n' ] && [ "$(hook_echo '-e \\')" = '-e \\' ]; then
    hook_line() { hook_echo "$1"; }
elif [ "$(hook_cat 'a\\c\n\x41')" = 'a\\c\n\x41' ] && [ "$(hook_cat '-n')" = '-n' ] && [ "$(hook_cat '-e \\')" = '-e \\' ]; then
    hook_line() { hook_cat "$1"; }
else
    hook_line() { return 1; }
fi

# copy <file> without the HMG-API block to stdout: every other line as it is (a last line
# with no newline gets one)
hook_strip() {
    _in=0
    while IFS= read -r _l || [ -n "$_l" ]; do
        case "$_l" in
            "$HOOK_BEGIN"*) _in=1; continue ;;
            "$HOOK_END"*) _in=0; continue ;;
        esac
        [ $_in = 1 ] || hook_line "$_l" || return 1
    done < "$1"
}

# hook_same <a> <b>: the same bytes (by md5; never two empty answers taken for the same)
hook_same() {
    _sa=$(sum "$1"); _sb=$(sum "$2")
    [ -n "$_sa" ] && [ "$_sa" = "$_sb" ]
}

# hook_add <file> top|end: put the block after the first line (top: the file may
# end with "exit 0", as NEMESIS's install-recovery.sh does) or at the end. A
# missing file is created (and marked, so hook_remove deletes it again).
# The new file is checked before it goes in: without the block it is the file as it was (a file
# with no block yet: its own bytes, plus a newline when its last line had none). Otherwise 1,
# and the file is left as it is.
hook_add() {
    _f=$ROOT$1
    _t=$_f.hmgapi-new
    if [ ! -f "$_f" ]; then
        { echo "#!/system/bin/sh"; echo "# HMGAPI_CREATED"; hook_block; echo "exit 0"; } > "$_t" || return 1
        chmod 755 "$_t"
    else
        rm -f "$_t" "$_t.body" "$_t.nl" "$_t.check"
        hook_strip "$_f" > "$_t.body" || { rm -f "$_t.body"; return 1; }
        if ! grep -q "^$HOOK_BEGIN" "$_f"; then
            { cat "$_f"; echo; } > "$_t.nl"
            hook_same "$_t.body" "$_f" || hook_same "$_t.body" "$_t.nl" || { rm -f "$_t.body" "$_t.nl"; return 1; }
            rm -f "$_t.nl"
        fi
        if [ "$2" = top ]; then
            _first=1; _bad=
            while IFS= read -r _l || [ -n "$_l" ]; do
                hook_line "$_l" || { _bad=1; break; }
                if [ $_first = 1 ]; then hook_block; _first=0; fi
            done < "$_t.body" > "$_t"
            [ -z "$_bad" ] || { rm -f "$_t" "$_t.body"; return 1; }
        else
            { cat "$_t.body"; hook_block; } > "$_t" || { rm -f "$_t" "$_t.body"; return 1; }
        fi
        hook_strip "$_t" > "$_t.check" && hook_same "$_t.check" "$_t.body" && grep -q "^$HOOK_BEGIN" "$_t" \
            || { rm -f "$_t" "$_t.body" "$_t.check"; return 1; }
        rm -f "$_t.body" "$_t.check"
        chmod 755 "$_t"
        [ -x "$_f" ] || chmod 644 "$_t"
    fi
    sync   # whole on disk before it replaces the boot script
    mv "$_t" "$_f"
}

# hook_restore <file> <backup>: the backup's own bytes back, when the file is still that
# backup plus HMG-API's block and nothing else. hook_strip writes each line again through
# the shell, which can change bytes (a last line with no newline gets one, and releases
# before hook_line wrote lines with a plain echo, which expanded backslashes: a file they
# hooked still has that), so a stripped file is only close to stock; the backup
# taken at install is stock exactly. To see that nothing else changed the file since,
# both are stripped until another pass changes nothing, then compared: the file has been
# through the shell more often than the backup (once per install or update, and again
# here), and a pass isn't always the same as two (an echo that expands "\\\\" leaves
# "\\", and the next one "\"). 1: not the same (something else rewrote it, e.g. a NEMESIS
# install; no backup; no block), and nothing was changed: hook_remove then.
hook_settle() {   # <in> <out>: <in> stripped until it stays as it is
    cp "$1" "$2" || return 1
    _n=0
    while [ $_n -lt 8 ]; do
        hook_strip "$2" > "$2.next" || { rm -f "$2.next"; return 1; }
        if [ "$(sum "$2.next")" = "$(sum "$2")" ]; then rm -f "$2.next"; return 0; fi
        mv "$2.next" "$2" || return 1
        _n=$((_n + 1))
    done
    rm -f "$2.next"
    return 1
}
hook_restore() {
    _f=$ROOT$1
    _b=$2
    [ -f "$_f" ] && [ -s "$_b" ] && [ ! -f "$_b.absent" ] || return 1
    grep -q "^$HOOK_BEGIN" "$_f" || return 1
    grep -q "^$HOOK_BEGIN" "$_b" && return 1
    hook_settle "$_f" "$_b.now" && hook_settle "$_b" "$_b.then" || { rm -f "$_b.now" "$_b.then"; return 1; }
    _now=$(sum "$_b.now")
    _then=$(sum "$_b.then")
    rm -f "$_b.now" "$_b.then"
    [ -n "$_now" ] || return 1
    # nothing changed it since but HMG-API: the same as the backup once the block is out, or (a
    # stock qb_runtime.sh) the backup as an older release wrote it back (hook_echoed)
    if [ "$_now" != "$_then" ]; then qb_stock "$_b" && hook_echoed "$_now" "$_b" || return 1; fi
    cp "$_b" "$_f.hmgapi-new" || return 1
    chmod 755 "$_f.hmgapi-new"
    [ -x "$_f" ] || chmod 644 "$_f.hmgapi-new"
    [ "$(sum "$_f.hmgapi-new")" = "$(sum "$_b")" ] || { rm -f "$_f.hmgapi-new"; return 1; }
    sync
    mv "$_f.hmgapi-new" "$_f"
}

# boot_backup_stale <file>: 0 when the kept backup of this boot script is from another time (#511): an
# uninstall keeps the backups, and a firmware update after it can change the boot scripts and leave
# app_process the same, so nothing else tells. Without HMG-API's block in it, the file is what the
# unit has now, and what the next uninstall has to give back: a backup of anything else is stale,
# whatever build or release it came from. With the block in (an update, an install that was cut off)
# the backup may be the only exact copy: never stale. Nor when the file is the backup plus a last
# newline, as an uninstall that only took the block out leaves it: the backup is the exact one then,
# unless the file is a stock version. When the two can't be compared, the backup stays (an uninstall
# compares again, and never writes another version).
boot_backup_stale() {
    local f=$ROOT$1 b=$ROOT/data/hmgapi/stock$1 m a r=0
    [ -f "$b" ] || return 1
    if [ ! -f "$f" ]; then [ ! -f "$b.absent" ]; return; fi
    grep -q -e "^$HOOK_BEGIN" -e "^# HMGAPI_CREATED" "$f" && return 1
    [ -f "$b.absent" ] || grep -q "^$HOOK_BEGIN" "$b" && return 0   # hook_restore puts neither back
    a=$(sum "$f")
    [ -n "$a" ] && [ -n "$(sum "$b")" ] || return 1
    hook_same "$f" "$b" && return 1
    for m in $QB_STOCK; do [ "$m" = "$a" ] && return 0; done
    if ! hook_strip "$b" > "$b.now" || hook_same "$f" "$b.now"; then r=1; fi
    rm -f "$b.now"
    return $r
}

# hook_remove <file>: take the block out; delete the file if HMG-API created it
hook_remove() {
    _f=$ROOT$1
    [ -f "$_f" ] || return 0
    if grep -q "^# HMGAPI_CREATED" "$_f"; then
        rm -f "$_f"
        return
    fi
    grep -q "^$HOOK_BEGIN" "$_f" || return 0
    hook_strip "$_f" > "$_f.hmgapi-new" || return 1
    chmod 755 "$_f.hmgapi-new"
    [ -x "$_f" ] || chmod 644 "$_f.hmgapi-new"
    sync
    mv "$_f.hmgapi-new" "$_f"
}
