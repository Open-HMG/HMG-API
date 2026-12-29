#!/system/bin/sh
# HMG-API: uninstall from the head unit, as full root:
#   sh /data/hmgapi/uninstall.sh [--purge [--keep-nothing]]
# First every file and setting mods changed goes back to stock (engine restore),
# then HMG-API's own files: app_process and the boot scripts get their stock
# bytes back (md5 checked), HMG-API's files in /system are removed, and the app
# is uninstalled. /data/hmgapi (mods, settings, stock backups) stays unless
# --purge (and with it too while something in there is still needed: a file or an app that isn't
# back yet). --keep-nothing: with --purge, delete it also when a damaged record is all that keeps it
# (state/journal.bad.json): nothing here clears that. Takes full effect at the next restart.
# After a factory reset (/data wiped, HMG-API still on /system) it runs from a payload: the stock
# app_process comes from /system's copy, and what can't be put back is said (#625).
# HMGAPI_FORCE=1: restore a backup whose md5 isn't a known stock build (own risk). For maintainers
# only, over adb, for now: no USB stick file sets it and no message names it.
# ROOT prefixes every path, for off-car tests only.
umask 077
# a cut-off uninstall can leave /system half changed: a dropped reader of its output (adb, the
# NEMESIS Manager or Engineering Mode screen closed, say by the reverse camera taking over) or a
# hang-up doesn't end it. Each file still goes back whole (copied beside, synced, renamed), for a
# reset or a SIGKILL.
trap '' HUP PIPE INT TERM
H=${0%/*}
ROOT=${ROOT:-}
. "$H/lib.sh"
D=$ROOT/data/hmgapi
LOG=$D/install.log
# hmgapid's remount is a socket call to a running daemon, not a system call (install.sh
# says the same). One is up whenever the hooks are on, but not with them off (the boot
# guard, or an install that never got its restart), so start one when nothing answers.
DAEMON_TRIED=
remount() {
    [ -n "$ROOT" ] && [ "$HMGAPI_TEST_REMOUNT" != 1 ] && return 0
    # Like install.sh, bypass NEMESIS 1.17.1+ read-only LivePatch farms while
    # writing; ordinary remount ro restores them. Older NEMESIS falls back.
    if [ -x "$ROOT/system/xbin/nemesis" ]; then
        if [ "$1" = rw ]; then
            "$ROOT/system/xbin/nemesis" remount rw --bypass-livepatch >/dev/null 2>&1 && return 0
        fi
        "$ROOT/system/xbin/nemesis" remount "$1" >/dev/null 2>&1 && return 0
    fi
    [ -n "$ROOT" ] && return 1
    # the unit's hmgapid, or (a firmware update took it) the stick's: HMGAPI_STICK_HMGAPID, which the
    # USB-entry uninstall stick passes when it runs the unit's own (newer) uninstall.sh from /data,
    # where there's none beside it; else the one beside this script (a payload's, as that stick runs
    # its own). Toolbox's remount is refused there even as root.
    HM=$ROOT/system/bin/hmgapid
    [ -x "$HM" ] || HM=${HMGAPI_STICK_HMGAPID:-}
    [ -n "$HM" ] && [ -x "$HM" ] || HM=$H/hmgapid
    if [ -z "$DAEMON_TRIED" ] && ! "$HM" ping >/dev/null 2>&1; then
        DAEMON_TRIED=1
        "$HM" daemon >/dev/null 2>&1 && log "started hmgapid (nothing was listening)"
    fi
    "$HM" remount "$1" >/dev/null 2>&1 && return 0
    mount -o remount,"$1" /system >/dev/null 2>&1   # works in the DSP OTA's process (USB uninstall)
}
capcheck() {
    [ "${CAPCHECK:-1}" = 1 ] || return 0
    local k v
    while read k v; do [ "$k" = "CapEff:" ] && break; done < /proc/self/status
    v=${v#????????}
    [ $((0x$v & 0x200003)) = $((0x200003)) ] && return 0
    echo "FAIL: not full root (CapEff ${v}). Use install/adb/hmgapi-adb.sh uninstall, or hmgapid sh."
    exit 1
}
capcheck
# after a factory reset there's no /data/hmgapi: the log and the hooks-off mark (step 3) need it
mkdir -p "$D/hook" 2>/dev/null
install_lock
log "HMG-API uninstall $(date)"
# the progress screen (lib.sh, progress_begin): 4 steps; at the last the app itself goes, and
# its screen with it (the USB stick's toast and adb's output say how it ended)
VERSION=
[ -f "$D/installed.txt" ] && while read k v; do [ "$k" = version ] && { VERSION=$v; break; }; done < "$D/installed.txt"
progress_begin uninstall 4
gear_gate "the uninstall" warn   # back to stock: out of P a warning, and on (lib.sh)

# the zygote binaries the install wrapped: app_process unless it's NEMESIS 1.17's LivePatch script,
# and app_process.real whenever it's there (lib.sh, zygote_files). The stock bytes go back into each,
# and NEMESIS's script stays: its watchdog writes it again on every boot, and then runs .real.
# Z, B: the last of them (.real when there is one), for the checks below
ZS=$(zygote_files)
[ -n "$ZS" ] || fail "app_process is NEMESIS LivePatch's script but app_process.real, the binary it runs, is missing, so nothing was changed. Please send this line to the HMG-API maintainers."
nemesis_livepatch && log "app_process: NEMESIS LivePatch's script, which runs app_process.real: the stock binary goes back there"
for z in $ZS; do Z=$z; done
B=$ROOT$Z
KEEP=$ROOT/system/bin/app_process.hmgapi-stock
BAK=$D/stock/system/bin/app_process
# a firmware update since the install put /system back to stock: HMG-API's wrapper and its stock
# copy are gone (and hmgapid and the engine with them). app_process is the new firmware's own then,
# and the backups hold the old firmware's bytes: they never go back. Mods' file changes went with
# the update; what's left is /data, settings and the NEMESIS listings.
WRAPPED=
[ -f "$D/installed.txt" ] && while read k m f; do [ "$k $f" = "file /system/bin/app_process" ] && WRAPPED=$m; done < "$D/installed.txt"
RESET=
LIVE=$(sum "$B")
if [ ! -f "$KEEP" ] && [ -n "$WRAPPED" ] && [ "$LIVE" != "$WRAPPED" ] && ! half_uninstalled "$LIVE"; then
    RESET=1
    log "a firmware update replaced /system since HMG-API was installed: app_process is the new firmware's ($LIVE) and stays, and the old firmware's backups aren't put back"
else
    if [ ! -f "$BAK" ] && [ ! -f "$KEEP" ]; then
        w="no stock app_process backup in $D/stock, and no app_process.hmgapi-stock, so nothing was changed"
        # an install or uninstall cut off before the wrapper went in or after it came out, then a
        # factory reset: app_process is a stock binary, HMG-API's other files are left. An install
        # takes both copies again. Not said over a wrapper: install.sh refuses that too
        f=$(hmgapi_half_install) && ! not_stock "$B" \
            && w="$w. app_process isn't HMG-API's, but other files of it are still on /system ($f, maybe more; they do nothing). To remove them, install HMG-API again, then uninstall it."
        fail "$w"
    fi
    # What goes back is a stock binary, whatever HMGAPI_FORCE says: never an HMG-API wrapper,
    # NEMESIS 1.17's LivePatch script (what an older release installed with FORCE over it kept as
    # stock, #397) or something that isn't a binary (lib.sh, not_stock): each of those in
    # app_process.real starts no zygote. Nor a backup that isn't the bytes of the stock copy the
    # wrapper runs, unless it's a known stock build: a copy that was cut off is a short file.
    # Then the stock bytes come from that stock copy, or from a zygote file that is a stock binary.
    # A backup that is a known stock build goes back even when it differs from the stock copy, as
    # install.sh keeps it: its md5 says it is a whole stock app_process (a copy that was cut off has
    # no build's md5), and a known build going back is the rule the owner already knows. No order
    # of events is known to leave the two different.
    WRAP=$WRAPPED
    SRC=$BAK; why=
    if [ ! -f "$BAK" ]; then
        why="the app_process backup is gone (/data wiped since the install?)"
    elif not_stock "$BAK"; then
        why="the app_process backup is NEMESIS LivePatch's script, an HMG-API wrapper or not a binary"
    elif [ -f "$KEEP" ] && ! not_stock "$KEEP" && [ "$(sum "$BAK")" != "$(sum "$KEEP")" ]; then
        s=$(sum "$BAK"); bk=
        while read m label; do [ "$m" = "$s" ] && bk=$label; done < "$H/stock.txt"
        [ -n "$bk" ] || why="the app_process backup isn't the bytes of app_process.hmgapi-stock (a copy that was cut off?)"
    fi
    if [ -n "$why" ]; then
        SRC=
        for c in "$KEEP" $(for z in $ZS; do echo "$ROOT$z"; done); do
            not_stock "$c" || { SRC=$c; break; }
        done
        # no stock binary anywhere: what 1.1.0-rc.9's update over an older release installed with
        # FORCE left (its wrapper in app_process.real, NEMESIS's script as the stock copy and the
        # backup). Installing again can't help either (install.sh refuses the same unit), so this
        # doesn't send the owner there
        [ -n "$SRC" ] || fail "$why, and no other stock app_process is left on this unit: app_process.hmgapi-stock and ${ZS#/system/bin/} aren't one either. That's what 1.1.0-rc.9's update over an older release installed with FORCE leaves (#397), and Android doesn't start on it. Installing HMG-API again can't bring the stock file back. It needs the stock app_process of this exact firmware build copied to ${Z}, or the firmware installed again: see https://github.com/Open-HMG/HMG-API/issues/397. Nothing was changed."
        log "$why: the stock bytes come from ${SRC#$ROOT} instead"
    fi
    ORIG=$(sum "$SRC")
    known=
    while read m label; do [ "$m" = "$ORIG" ] && known=$label; done < "$H/stock.txt"
    if [ -z "$known" ] && [ "$HMGAPI_FORCE" != 1 ]; then
        fail "the app_process backup (md5 $ORIG) isn't a known stock build, so nothing was changed and HMG-API is still installed. $ASK_BUILD, and we'll help you finish the uninstall."
    fi
fi

# /data wiped while HMG-API was on /system: what mods changed before that can't be put back or named.
# Kept, with a stock backup, before /system changes: the stock copy goes below, and an uninstall cut
# off after that can then be run again
LOST=
if [ -z "$RESET" ] && hmgapi_record_lost; then
    LOST=1
    mkdir -p "$D/state" "${BAK%/*}" && echo "found $(date)" > "$D/state/record-lost" || log "note: couldn't write $D/state/record-lost"
    if [ ! -f "$BAK" ]; then
        { cp "$SRC" "$BAK.hmgapi-new" && [ "$(sum "$BAK.hmgapi-new")" = "$ORIG" ] && mv "$BAK.hmgapi-new" "$BAK"; } \
            || { rm -f "$BAK.hmgapi-new"; log "note: couldn't back up app_process to $D/stock"; }
    fi
fi

# What the engine still has to put back, by its own records in state/:
S=$D/state
files_left() { grep -q '^ *"/system/[^"]*": {' "$S/files.json" 2>/dev/null; }   # a changed file (Json.write: one per line)
apply_left() { [ -f "$S/journal.json" ] || [ -f "$S/staged-swap.json" ]; }      # an apply cut off, or a trial waiting
bad_journal() { local f; for f in "$S"/journal.bad*.json; do [ -f "$f" ] && return 0; done; return 1; }
held_apps() {   # stock apps an apply stopped (pm disable) and nothing started again
    local p r l=
    [ -f "$S/held.txt" ] && while read -r p r || [ -n "$p" ]; do [ -n "$p" ] && l="$l${l:+ }$p"; done < "$S/held.txt"
    echo "$l"
}
start_held() {   # those apps, with no engine left to do it
    left=
    for a in $(held_apps); do
        case "$(pm enable "$a" 2>/dev/null)" in *"new state"*) log "$a: started again (an apply had stopped it)" ;; *) left="$left$a
" ;; esac
    done
    if [ -n "$left" ]; then echo "$left" > "$S/held.txt"; else rm -f "$S/held.txt"; fi
}
settings_left() { grep -q '^ *"settings": {$' "$S/files.json" 2>/dev/null; }   # none: "settings": {}
# HMG-API already uninstalled, its data kept: no engine to ask, and nothing of the mods' left for it
# to put back (an uninstall stops before it removes hmgapid otherwise)
engine_gone() { [ ! -e "$ROOT/system/bin/hmgapid" ] && ! files_left && ! settings_left && ! apply_left; }
bad_said() {
    log "warning: an apply was cut off and its record or saved copies were damaged (state/journal.bad.json), so a /system file it changed may still be changed. $FIRMWARE_BACK"
}
# the property alone isn't enough: it stays 1 when Android dies after it was up once (a crash loop)
android_up() {
    [ "$(getprop sys.boot_completed 2>/dev/null)" = 1 ] || return 1
    case "$(pm path android 2>/dev/null)" in package:*) return 0 ;; esac
    return 1
}
# put_stock <file>: the stock app_process ($SRC, md5 $ORIG) there, unless it's there already
put_stock() {
    [ "$(sum "$1")" = "$ORIG" ] && return 0
    cp "$SRC" "$1.hmgapi-new" || { rm -f "$1.hmgapi-new"; fail "copy the stock app_process"; }
    chmod 755 "$1.hmgapi-new"; chown root:shell "$1.hmgapi-new" 2>/dev/null
    [ "$(sum "$1.hmgapi-new")" = "$ORIG" ] || { rm -f "$1.hmgapi-new"; fail "app_process md5 mismatch after copy"; }
    sync   # on disk before the rename: a reset right after it never leaves an empty file (no zygote)
    mv "$1.hmgapi-new" "$1" || { rm -f "$1.hmgapi-new"; fail "rename onto ${1##*/}"; }
}
stock_zygote() {   # ... in each zygote file
    for z in $ZS; do
        put_stock "$ROOT$z"
        log "${z#/system/bin/}: stock again ($ORIG)"
    done
}
# stop_installed <why> <what to do, Android up> <what to do, Android down>: the uninstall stops with
# HMG-API still installed. With Android up nothing of it is removed. With Android down this may be
# the owner's only way back, so what starts Android goes back to stock all the same: app_process, and
# the hooks off. The rest stays, as the way to finish: hmgapid (root over adb), the boot steps (they
# roll an apply back and start the held apps at the next start), the stock copies, and
# app_process.hmgapi-stock, by which the next install or uninstall knows this wasn't a firmware update.
stop_installed() {
    android_up && fail "$1, so HMG-API stays installed and nothing of it was removed. $2"
    echo > "$D/hook/disable" 2>/dev/null
    REMOUNTED=1
    remount rw || fail "$1, and /system can't be made writable to put the stock app_process back. HMG-API stays installed, with its hooks off from the next start."
    # the stock copy first, so a power cut never leaves app_process stock without it, but a failure
    # there (no room) mustn't stop what starts Android
    if [ "$(sum "$KEEP")" != "$ORIG" ]; then
        cp "$SRC" "$KEEP.hmgapi-new" && chmod 755 "$KEEP.hmgapi-new" && [ "$(sum "$KEEP.hmgapi-new")" = "$ORIG" ] && sync \
            && mv "$KEEP.hmgapi-new" "$KEEP" || { rm -f "$KEEP.hmgapi-new"; log "warning: couldn't write ${KEEP##*/}"; }
    fi
    stock_zygote
    sync
    fail "$1, so HMG-API stays installed. Android isn't up, so its hooks are off from the next start and app_process is stock again. $3"
}

progress 1 "Putting back the files and settings your mods changed"
# 1. mods: every changed file and setting back to stock, while the engine is still here
if [ -n "$RESET" ]; then
    # the next install drops the old firmware's records and backups (install.sh, engine firmware-reset)
    : > "$D/firmware-reset"
    [ -f "$D/state/files.json" ] && log "mods' file changes went with the firmware update. Settings mods changed stay as they are: to put them back too, install HMG-API again, then uninstall it"
    # apps an apply left stopped: an update keeps them off, and the engine that would start them went with it
    start_held
elif engine_gone; then
    start_held
    bad_journal && bad_said
elif { [ -z "$ROOT" ] || [ -n "$HMGAPI_TEST_ENGINE" ]; } \
    && { [ -f "$S/files.json" ] || apply_left || bad_journal || [ -n "$(held_apps)" ]; }; then   # a first apply writes files.json last (#630)
    engine() { if [ -n "$ROOT" ]; then $HMGAPI_TEST_ENGINE "$@"; else /system/bin/hmgapid engine "$@"; fi; }
    [ -n "$ROOT" ] || /system/bin/hmgapid ping >/dev/null 2>&1 || /system/bin/hmgapid daemon >/dev/null 2>&1   # the engine runs through it
    # what an uninstall that stops with Android down ends with (one line: the progress file takes it)
    byhand() {
        local m="put the stock copies back by hand: https://github.com/Open-HMG/HMG-API/wiki/Uninstalling"
        if [ -s "$S/undo/list" ]; then
            echo "If Android still doesn't start, first undo the last change: hmgapid sh 'sh /data/hmgapi/boot.sh undo', restart, and uninstall again. If that doesn't help, $m"
        else echo "If Android still doesn't start, $m"; fi
    }
    # another engine run had the lock (15 minutes), or boot.sh's undo is at work: with Android down it's
    # stuck, and mustn't keep app_process from going back. Nothing was removed then, so a full-apply mark
    # this run wrote goes again
    OWED_NEW=
    busy() {
        case "$1" in *"busy: another engine run"*|*"busy: HMG-API is putting back"*)
            android_up && { [ -z "$OWED_NEW" ] || rm -f "$S/full-apply-owed"; fail "HMG-API is busy with another change, so nothing was removed. Run the uninstall again when it has finished."; } ;;
        esac
    }
    # The engine couldn't do it and Android is down: a file a mod changed may keep both from running.
    # boot.sh puts back what changed since the last good start without either, once: from here on the hooks
    # are off, so it would never do that by itself again. 0: something went back, so the engine may work now
    UNDID=
    undo_change() {
        local r u
        [ -z "$UNDID" ] && [ -s "$S/undo/list" ] && ! android_up && grep -q HMGAPI_UNDO_FOR "$D/boot.sh" 2>/dev/null || return 1
        UNDID=1
        log "Android isn't up, so what changed since the last good start goes back without it first (boot.sh undo)"
        u=0; r=$(HMGAPI_UNDO_FOR=$$ sh "$D/boot.sh" undo 2>&1) || u=$?
        log_text "$r"
        return $u
    }
    # an unfinished apply rolled back, and apps an apply left stopped started again
    recover() {
        rc=0; r=$(engine recover 2>&1) || rc=$?
        log_text "$r"
        busy "$r"
        [ $rc = 0 ] && ! apply_left
    }
    if apply_left || [ -n "$(held_apps)" ]; then
        recover || { undo_change && recover; } \
            || stop_installed "a change that was cut off couldn't be rolled back (engine recover, exit $rc; see the lines above)" \
                "Restart the head unit (HMG-API tries again at every start), then uninstall again. If it fails again, install HMG-API again first." \
                "Restart the head unit (HMG-API tries again at every start), then uninstall again. $(byhand)"
    fi
    # a full apply owed from here (install.sh's mark): an uninstall that stops after the restore
    # leaves HMG-API in with the mods' changes gone, and the install after it must put them back,
    # not take it for an update from 2.x (HMG-API's own changes only)
    [ -f "$S/full-apply-owed" ] || OWED_NEW=1
    true 2>/dev/null > "$S/full-apply-owed" || log "note: couldn't mark the full apply as owed"
    # --gear-unknown-ok: gear_gate above warned when it couldn't read the gear (the restore, back
    # to stock, warns out of P and goes on, like gear_gate)
    restore() {
        r=$(engine restore --gear-unknown-ok 2>&1) && ! files_left && return 0
        log_text "$r"   # in install.log too: the FAIL below points at these lines
        busy "$r"
        return 1
    }
    restore || { undo_change && restore; } \
        || stop_installed "engine restore didn't put every file back to stock (mods' files must go back first)" "See the lines above." "See the lines above. Restart the head unit, then uninstall again. $(byhand)"
    # files the engine found already changed go back as found: it names them (Engine.NOT_VOUCHED)
    case "$r" in
        *"maybe not stock"*) log_text "$r"; log "mods' changes undone, but the files named above may not be stock" ;;
        *) [ -n "$LOST" ] || bad_journal || log "mods' changes back to stock" ;;
    esac
    # a folder the engine opened for a mod's file and couldn't close again (Engine.setFolder): it goes on, this too
    case "$r" in *"couldn't set all of the folder"*)
        case "$r" in *"maybe not stock"*) ;; *) log_text "$r" ;; esac
        log "warning: a folder named above is empty, but doesn't have the mode, owner and label it was found with" ;;
    esac
    # a cut-off apply's record that was damaged, or a file of it with no good copy left (the engine
    # drops the record once every file in it is stock): nothing more can be done from here
    if bad_journal; then
        case "$r" in *WARNING:*) log_text "$r" ;; esac
        bad_said
    fi
    # Only Android can start them again. Down, the boot steps do it at the next start, so they stay
    left=$(held_apps)
    if [ -n "$left" ] && ! android_up; then
        x="The files mods changed are stock again. Restart the head unit: HMG-API starts these apps once Android is up. Then uninstall again."
        stop_installed "HMG-API had stopped these apps while their files changed, and only Android can start them again: $left" "$x" "$x"
    fi
fi
left=$(held_apps)
[ -z "$left" ] || log "warning: still turned off, from an apply that was cut off: $left. Installing HMG-API again starts them (or, as root over adb with Android up: pm enable <app>)"
# --purge deletes the only stock copies and records: not while something still needs them. The rest of
# the uninstall goes on, without it. After a firmware update the old firmware's files aren't needed
PURGE= NOTHING=
for a in "$@"; do case "$a" in --purge) PURGE=1 ;; --keep-nothing) NOTHING=1 ;; esac; done
ASKED=$PURGE
still_needed() {
    if [ -n "$(held_apps)" ]; then echo "apps are still turned off"
    elif [ -n "$RESET" ]; then return 1
    elif apply_left; then echo "a change that was cut off isn't rolled back"
    elif files_left; then echo "files are still changed"
    elif bad_journal && [ -z "$NOTHING" ]; then echo "a file may still be changed"
    else return 1; fi
}
no_purge() {
    PURGE=
    log "warning: /data/hmgapi isn't deleted (--purge), because $1: it has the stock copies and the records to put that right"
    # the other reasons go away with a restart or another uninstall; a damaged record doesn't
    case "$1" in "a file may"*) log "To delete it all the same, uninstall with --purge --keep-nothing: https://github.com/Open-HMG/HMG-API/wiki/Uninstalling" ;; esac
}
[ -n "$PURGE" ] && why=$(still_needed) && no_purge "$why"

progress 2 "Putting back the star keys and update settings"
# 2. star keys and OTA updates back to the owner's stock settings (needs Android up)
if [ -z "$ROOT" ] && [ "$(getprop sys.boot_completed)" = 1 ]; then
    case "$(getprop persist.sys.key.swrccustom)" in
        hmgapi.star.*) setprop persist.sys.key.swrccustom com.mobis.intent.action.SWRC_CUSTOM_SHORTCUT; log "wheel star key: set to None" ;;
    esac
    case "$(getprop persist.sys.key.custom)" in
        hmgapi.star.*) service call com.hkmc.micom.mode 37 s16 com.mobis.intent.action.CUSTOM_SHORTCUT >/dev/null 2>&1 && log "head unit star key: set to None" ;;
    esac
    if [ "$(getprop persist.sys.hmgapi.otaoff)" = 1 ]; then pm enable com.hkmc.system.app.OTAClient >/dev/null && setprop persist.sys.hmgapi.otaoff ""; fi
    p=$(getprop persist.sys.hmgapi.autoupd)
    [ -n "$p" ] && settings put system gen_auto_update "$p" && setprop persist.sys.hmgapi.autoupd ""
    # the parking guide lines a mod changed (vehicle command guide_lines): their stock state back
    if [ -f "$D/state/guide-lines.stock" ]; then
        if r=$(CLASSPATH=/system/framework/hmgapi-hook.jar app_process /system/bin hmgapi.vehicle.Hub restore-lines 2>&1); then
            log "parking guide lines: back to stock ($r)"
        else
            log "parking guide lines: couldn't put them back ($r); set them in the camera settings"
        fi
    fi
    # the side panel's page lists: HMG-API's page (slot 22) out
    for k in ss_list ss_list_dr1 ss_list_dr2 ss_setting ss_setting_dr1 ss_setting_dr2; do
        v=$(settings get system $k)
        case ",$v," in *,22,*) ;; *) continue ;; esac
        n=""; o=$IFS; IFS=,
        for i in $v; do [ "$i" = 22 ] || n="${n:+$n,}$i"; done
        IFS=$o
        settings put system $k "$n" && log "side panel: HMG-API's page out of $k"
    done
fi

# Android's settings can't be written with Android down: the ones engine restore had to leave
# (files.json: the stock value) or a cut-off apply's rollback (settings-pending.json: the value
# before it). Their names in the warning, their values only here and in install.log: the warning
# goes to HMG-API's log too, which the Car Report takes
if [ -z "$RESET" ]; then
    left= vals=
    for f in "$D/state/files.json" "$D/state/settings-pending.json"; do
        [ -f "$f" ] || continue
        k=
        while read -r a b; do
            case "$a" in
                '"global/'*|'"secure/'*|'"system/'*) k=${a#\"}; k=${k%\":} ;;
                '"stock":'|'"value":')
                    [ -n "$k" ] || continue
                    case "$left " in *" $k "*) ;; *) left="$left $k"; vals="$vals${vals:+$NL}  $k before the mod: ${b%,}" ;; esac
                    k= ;;
            esac
        done < "$f"
    done
    if [ -n "$left" ]; then
        log "warning: Android settings a mod changed, still as the mod set them (Android isn't up?):$left"
        log_text "$vals"
    fi
fi
# mods' services stop (hmgapid keeps running until the restart; an empty list stops them)
if [ -f "$D/state/services.txt" ]; then
    : > "$D/state/services.txt"
    [ -n "$ROOT" ] || sleep 7
    log "mods' services stopped"
fi
# the home Wi-Fi keeper gives the radio back as it stops, and hmgapid gives it 45 s for that: ended first, so it and
# the "down" below never do it at the same time, and none of it still runs when HMG-API's files go from /system
wifi_keeper_end 50 || log "note: home Wi-Fi's keeper hadn't stopped by itself, so it was ended"
# mods' network rules, routes and settings out (the keeper does it when stopped; again in case it couldn't)
if [ -z "$ROOT" ] && [ -f "$D/state/wifi.sh" ]; then
    sh "$D/state/wifi.sh" down >/dev/null 2>&1 && log "home Wi-Fi off, its routes out"
fi
if [ -z "$ROOT" ] && [ -f "$D/state/net.sh" ]; then
    sh "$D/state/net.sh" down >/dev/null 2>&1 && log "mods' network rules out"
fi

# 3. hooks off at the next start even if a step below fails
: > "$D/hook/disable" 2>/dev/null

progress 3 "Putting back the stock /system files"
# 4. /system back
# NEMESIS may take farms down before its underlying remount fails. fail()
# must restore them even when no writable remount ultimately succeeds.
REMOUNTED=1
remount rw || fail "can't remount /system rw"
# half-written copies a cut-off install or uninstall left beside these files, under the names
# install.sh (put, its write check), lib.sh (hook_add) and this script give them. First, for their room
for f in bin/hmgapid bin/lpatch lib/libhmgapi_hook.so framework/hmgapi-hook.jar \
    bin/app_process bin/app_process.real bin/app_process.hmgapi-stock \
    etc/install-recovery.sh etc/qb_runtime.sh; do rm -f "$ROOT/system/$f.hmgapi-new"; done
for f in install-recovery.sh qb_runtime.sh; do
    for x in body nl check; do rm -f "$ROOT/system/etc/$f.hmgapi-new.$x"; done
done
for d in bin lib framework etc; do rm -f "$ROOT/system/$d"/.hmgapi-write-test-[0-9]*; done
if [ -n "$RESET" ]; then
    log "app_process: the new firmware's, left as it is"
else
    stock_zygote
fi
rm -f "$KEEP"
# the boot scripts: the install's backup byte for byte when nothing else changed the file
# since (lib.sh, hook_restore); otherwise only HMG-API's block comes out. Never the backup
# after a firmware update: it's the old firmware's.
for f in /system/etc/install-recovery.sh /system/etc/qb_runtime.sh; do
    if [ -z "$RESET" ] && hook_restore "$f" "$D/stock$f"; then log "$f: stock bytes back ($(sum "$ROOT$f"))"
    else hook_remove "$f" || fail "boot hook in $f"; fi
done
# HMG-API's own Wi-Fi feature files that no record names any more
if [ -n "$LOST" ]; then
    for f in $(hmgapi_own_features); do
        rm -f "$ROOT$f" && log "$f: removed (HMG-API's own Wi-Fi feature file, known by its bytes)"
    done
fi
for f in /system/lib/libhmgapi_hook.so /system/framework/hmgapi-hook.jar /system/bin/lpatch /system/bin/hmgapid; do
    rm -f "$ROOT$f"
done
rm -f "$ROOT/data/dalvik-cache/system@framework@hmgapi-hook.jar@classes.dex"
sync
remount ro || log "note: /system stays rw until the next restart"
REMOUNTED=
for f in /system/lib/libhmgapi_hook.so /system/framework/hmgapi-hook.jar /system/bin/lpatch /system/bin/hmgapid /system/bin/app_process.hmgapi-stock; do
    [ ! -e "$ROOT$f" ] || fail "$f is still there"
done
if [ -z "$RESET" ]; then
    for z in $ZS; do [ "$(sum "$ROOT$z")" = "$ORIG" ] || fail "${z#/system/bin/} isn't stock after the restore"; done
fi
if [ -z "$LOST" ]; then log "/system: HMG-API's files removed, app_process and boot scripts stock"
else
    log "/system: HMG-API's files removed, app_process stock, HMG-API's lines out of the boot scripts"
    f=$(hmgapi_commented_features) && log "warning: $f: has feature lines commented out, as HMG-API and mods do; it stays as it is (the firmware may have had some that way)"
    log "warning: $RECORD_LOST. $FIRMWARE_BACK"
    rm -f "$D/state/record-lost"
fi

progress 4 "Removing the HMG-API app (this screen closes)"
# 5. the app
if [ -z "$ROOT" ]; then
    pm uninstall hmgapi.app >/dev/null 2>&1 && log "removed the HMG-API app"
    # the mods' own apps: off (data kept, they come back with a reinstall), or gone with --purge
    for a in $(cat "$D/state/apps.installed" 2>/dev/null); do
        if [ -n "$PURGE" ]; then pm uninstall "$a" >/dev/null 2>&1 && log "removed $a (a mod's app)"
        else pm disable "$a" >/dev/null 2>&1 && log "turned off $a (a mod's app; its data stays)"; fi
    done
    [ -s "$D/state/apps.installed" ] && : > "$D/state/apps.alloff"   # a reinstall turns them on again
fi
rm -f "$D/installed.txt" "$D/hook/enable" "$D/public/HmgApi.apk" "$D/HmgApi.apk" "$D/open.sh" "$D/hook-check.sh" "$D/after-nemesis.sh" "$D/boot.sh" \
    "$D/public/after-nemesis" "$D/state/nemesis.seen" "$ROOT/data/data/com.android.launcher3/files/hmgapi-seeded-menu.json"
# the undo of an apply not started with yet (boot.sh): nothing may put a mod's file back after this
# (engine restore above dropped its list already), or open the app to tell of it
rm -rf "$D/state/undo" "$D/state/undone" "$D/public/undone" "$D/state/open-once"
rm -rf "$D/record.new"   # what an install that stopped before its record went in staged (install.sh)

# 6. NEMESIS's package list: HMG-API and its mods off it too, the mods first (they depend on
# HMG-API's package). HMGAPI_NEMESIS_SYNC=1: their scripts only unlist (refreshed first: an
# older package's copies would uninstall again). Not when NEMESIS runs this: it's unlisting it already.
N=$ROOT/system/xbin/nemesis
unlist() {   # unlist <package dir> [quiet]: 0 if NEMESIS unlisted it
    [ -f "$1/NEMESIS.data" ] || return 1
    id=${1##*/}
    t=$D/nemesis/scripts; [ "$id" = hmgapi ] || t=$D/nemesis/mod/scripts
    [ -d "$t" ] && [ -d "$1/scripts" ] && cp "$t"/*.sh "$1/scripts/" 2>/dev/null
    if r=$(HMGAPI_NEMESIS_SYNC=1 "$N" uninstall "$id" 2>&1); then log "NEMESIS: $id unlisted"; return 0; fi
    [ -n "$2" ] || log "NEMESIS: couldn't unlist $id ($r): uninstall it in NEMESIS Manager"
    return 1
}
if [ "$HMGAPI_FROM_NEMESIS" != 1 ] && [ -x "$N" ] && [ -d "$ROOT/data/nemesis/apps" ]; then
    # a mod's package can depend on another's (its "requires"), and NEMESIS won't unlist that
    # one while it's listed (exit 4): go round until a round unlists nothing (at most 20)
    n=0 more=1
    while [ -n "$more" ] && [ $n -lt 20 ]; do
        n=$((n + 1)) more=
        for a in "$ROOT"/data/nemesis/apps/hmgapi.*; do unlist "$a" quiet && more=1; done
    done
    for a in "$ROOT"/data/nemesis/apps/hmgapi.* "$ROOT/data/nemesis/apps/hmgapi"; do unlist "$a"; done
fi
if [ "$HMGAPI_SOURCE" = usb ]; then RESTART_BY=auto; else RESTART_BY=owner; fi
progress_end done "HMG-API uninstalled." $RESTART_BY
# asked again: an apply that was waiting for the engine could have changed files since step 1
[ -n "$PURGE" ] && why=$(still_needed) && no_purge "$why"
if [ -n "$PURGE" ]; then
    [ -z "$RESET" ] && bad_journal && echo "warning: deleting /data/hmgapi as asked (--keep-nothing), though a /system file may still be changed: the stock copies go with it"
    rm -r "$D"
    echo "removed /data/hmgapi (mods, settings, backups)"
elif [ -n "$ASKED" ]; then
    log "kept /data/hmgapi (see the warning above)"
else
    log "kept /data/hmgapi (mods, settings and stock backups); uninstall with --purge to remove it"
fi
if [ -n "$P_LOST" ]; then echo "HMG-API uninstalled, but don't restart the head unit: Android may not start again. Ask for help at github.com/Open-HMG/HMG-API."
else echo "HMG-API uninstalled. Restart the head unit."; fi
