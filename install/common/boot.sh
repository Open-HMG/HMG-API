#!/system/bin/sh
# HMG-API at boot, once hmgapid is up. Run by `hmgapid boot` (the zygote wrapper at every
# zygote start, the boot hook's one line in install-recovery.sh and qb_runtime.sh, and
# HMG-API's NEMESIS service), detached from its caller, and once per boot: the first call
# runs this, the others stop there. The zygote wrapper's call keeps these steps running
# when a boot script lost the hook (NEMESIS's wipe deletes install-recovery.sh), and
# hook-check.sh below puts the hook back. So nothing here holds a boot script or NEMESIS's start.
# Output: /data/hmgapi/boot.log.
#
# The app's installer if the app is still waiting; hook-check.sh, which puts the boot
# hook back in a boot script something else rewrote; with NEMESIS, two minutes later,
# engine nemesis-sync, so NEMESIS lists what HMG-API has installed. If an engine apply
# was cut off (or a trial is waiting), roll it back, and restart once if anything was
# rolled back (apps may already have loaded the files): in the background, once the car
# is parked (restart_when_parked), never right after power-on.
# A finished apply Android then doesn't start with is undone here too (undo_files, #628), with sh,
# toolbox and hmgapid only: the broken file may be a library Dalvik, and so the engine, needs.
#   boot.sh undo          over adb (hmgapid sh): put back now what changed since the last good start
#   boot.sh undo guard    the same because the boot guard acted; boot.sh undo proven: a good start
#   boot.sh undo resume   one begun over adb (or by the uninstall) that was cut off, to its end
# HMGAPI_UNDO_FOR=<pid>: the uninstall (its pid) asks for it itself, as no engine runs (uninstall.sh)
# ROOT prefixes every path, for off-car tests only (HMGAPI_PARK_POLL, _TRIES and _HOLD,
# HMGAPI_UNDO_POLL, _GOOD and _IDLE too).
umask 077
ROOT=${ROOT:-}
if [ -z "$ROOT" ]; then
    # what hmgapid gives its commands (the caller's environment is init's or NEMESIS's)
    export PATH=/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin
    export LD_LIBRARY_PATH=/vendor/lib:/system/lib
    unset LD_PRELOAD
fi
D=$ROOT/data/hmgapi
H=$ROOT/system/bin/hmgapid
# A step that failed, for the owner to hear of: the line here (boot.log, or the step's own log), and
# HMG-API's log (logcat tag HMG-API, which HMG-API's log keeper keeps and the Car Report lists).
# hlog <priority w|e> <text>. toolbox's log; nothing here may stop on it (none off the car).
hlog() { echo "$(date) $2"; log -p "$1" -t HMG-API "boot: $2" >/dev/null 2>&1 || :; }

# What changed since the last good start (state/undo, written by the engine before each apply:
# hmgapi.engine.Undo has the format). The zygote wrapper's boot guard says when Android doesn't
# start: it turns safe mode on, then trips. Neither puts a file back, so this does, once: the
# folder is renamed when it's done, and only another apply makes a new one.
U=$D/state/undo
UL=$ROOT/dev/.hmgapi-undo
# A restart of this script's own is to come (restart_when_parked), on tmpfs: the app isn't opened
# before it (open_app), as the restart would close it again, with the owner told by nobody
RS=$ROOT/dev/.hmgapi-restart
sum() { set -- $(md5 "$1" 2>/dev/null); echo "${1:-absent}"; }
# running <pid> <word>: that process is there and its command line has the word
running() { [ -n "$1" ] && grep -q "$2" "$ROOT/proc/$1/cmdline" 2>/dev/null; }
# the guard acted since the last apply. Safe mode or a trip that was there already at that apply
# (was-safe, was-tripped) doesn't count until it's been off once
guard_acted() {
    local why=
    [ ! -f $U/was-safe ] || [ -f $D/SAFE ] || rm -f $U/was-safe
    [ ! -f $U/was-tripped ] || [ -f $D/hook/tripped ] || rm -f $U/was-tripped
    [ -f $D/hook/tripped ] && [ ! -f $U/was-tripped ] && return 0
    [ -f $D/SAFE ] && read -r why < $D/SAFE
    [ "$why" = "boot guard" ] && [ ! -f $U/was-safe ]
}
# an undo that began and didn't get to its end (a power cut, a file that wouldn't go back): some files are
# back and some aren't, so it goes on, whatever the guard says by now. by-owner: it was asked for by hand
undo_cut() { [ -f $U/by-owner ] || [ -f $U/changed ]; }
# there's an undo to do, or to finish. $due: for boot.sh undo: guard, or resume; "guard cut": the guard's, and
# it hasn't acted any more
undo_due() {
    [ -s $U/list ] || return 1
    due=guard
    guard_acted && return 0
    undo_cut || return 1
    due="guard cut"
    [ ! -f $U/by-owner ] || due="resume cut"
}
# the undo's lock, on tmpfs. Never while an engine runs (state/engine.lock: "<command> <pid>"): it
# may be changing the same files. The engine waits for this one in turn (Undo.settle), after taking its own.
# Nor while an install or uninstall does: /system going ro here would cut it off (but for the uninstall
# that asked for this undo and waits for it). One that starts later waits for this (lib.sh, install_lock)
undo_lock() {
    local c= p=
    if ! mkdir $UL 2>/dev/null; then
        p=$(cat $UL/pid 2>/dev/null)
        { [ -z "$p" ] || running "$p" boot.sh; } && return 1
        rm -r $UL; mkdir $UL 2>/dev/null || return 1
    fi
    echo $$ > $UL/pid
    p=$(cat $ROOT/dev/.hmgapi-install/pid 2>/dev/null)
    { [ -n "$p" ] && [ "$p" = "$HMGAPI_UNDO_FOR" ]; } || ! running "$p" install.sh || return 1
    p=
    [ -f $D/state/engine.lock ] && read -r c p < $D/state/engine.lock
    ! running "$p" hmgapi.engine
}
# the folder goes, unless an unfinished apply's journal is there: its saved copies are in it too
undo_drop() { if [ -f $D/state/journal.json ]; then rm -f $U/by-owner $U/changed; else rm -f $U/list && rm -rf $U; fi; }
# a good start: the folder goes, unless an apply in this same kernel boot made or added to it (its
# files haven't been started with yet). 0: decided, either way; 2: an engine is running, ask again
undo_proven() {
    local k v now=
    undo_lock || return 2
    [ -s $U/list ] || return 0
    ! undo_cut || return 2   # the copies it still needs
    now=$(cat $ROOT/proc/sys/kernel/random/boot_id 2>/dev/null)
    while read -r k v; do [ "$k" = boot ] && break; done < $U/list
    [ -n "$now" ] && [ "$k $v" != "boot $now" ] || return 0
    undo_drop
    [ -d $U ] || echo "$(date) a good start since the last apply: its undo isn't needed any more"
}
undo_mod() {   # each of a comma list's mods once, in $mods
    local o="$IFS" i
    IFS=,
    for i in $1; do case " $mods " in *" $i "*) ;; *) [ "$i" = - ] || mods="$mods $i" ;; esac; done
    IFS=$o
}
# the folder of <path>, made again if the apply removed it with the last file in it: open to every
# app, as stock's are (this script's own umask is 077)
undo_folder() {
    local d=${1%/*}
    [ -z "$d" ] || [ -d "$ROOT$d" ] || { undo_folder "$d" && (umask 022; mkdir "$ROOT$d"); }
}
# the copy <file> put at <path>, whole: beside it, checked, synced, renamed. 1: couldn't, and the
# file there stays as it was. <name>: the list's own for it
undo_put() {   # <file> <md5> <mode> <uid> <gid> <label|-> <path> <name>
    local new="$ROOT$7.hmgapi-new" now=$U/now.$8 was
    undo_folder "$7" || return 1
    cp "$1" "$new" 2>/dev/null
    if [ "$(sum "$new")" != "$2" ]; then
        # /system full: the file there makes room first. Only once a copy of it is on /data: something
        # else may be wrong with /system, and a missing file can be worse than a changed one
        rm -f "$new"
        was=$(sum "$ROOT$7")
        if [ "$was" != absent ]; then
            # not in a try by itself on a unit that may well start: the power could go with the file away
            [ "$why" = owner ] || guard_acted || return 1
            cp "$ROOT$7" "$now" 2>/dev/null
            [ "$(sum "$now")" = "$was" ] || { rm -f "$now"; return 1; }
            sync
            rm -f "$ROOT$7"
        else was=$(sum "$now"); fi   # gone already: the power went right after that rm, and its copy is there
        cp "$1" "$new" 2>/dev/null
        if [ "$(sum "$new")" != "$2" ]; then
            rm -f "$new"
            if [ "$was" != absent ] && [ ! -e "$ROOT$7" ]; then
                cp "$now" "$new" 2>/dev/null
                [ "$(sum "$new")" = "$was" ] || { rm -f "$new"; return 1; }   # its copy stays for the next try
                { chown $4:$5 "$new"; chmod $3 "$new"; [ "$6" = - ] || chcon $6 "$new"; } 2>/dev/null
                sync; mv "$new" "$ROOT$7" || return 1
            fi
            rm -f "$now"
            return 1
        fi
    fi
    chown $4:$5 "$new" 2>/dev/null || [ -n "$ROOT" ] || { rm -f "$new"; return 1; }
    chmod $3 "$new" || { rm -f "$new"; return 1; }   # after chown, which clears setuid bits
    [ "$6" = - ] || chcon $6 "$new" 2>/dev/null || echo "$(date) undo: couldn't label $7 $6"
    sync
    mv "$new" "$ROOT$7" || return 1
    [ ! -f "$now" ] || { sync; rm -f "$now"; }   # only now: until then it's the one whole copy of what was there
}
# the Dalvik cache entries of an app or jar (its .odex too): the changed file's. Android makes them again
undo_cache() {
    local o="$IFS" i n=
    IFS=/
    for i in ${1%.*}; do [ -z "$i" ] || n="${n:+$n@}$i"; done
    IFS=$o
    for i in apk jar; do rm -f "$ROOT/data/dalvik-cache/$n.$i@classes.dex" "$ROOT/cache/dalvik-cache/$n.$i@classes.dex"; done
}
# Everything in the list back as it was, the mods that changed it turned off, and the owner told.
# 0: something went back; 1: nothing to undo; 2: not finished, the folder stays for another try; 3: the
# same, and not even begun, as an engine or an install is at work.
# A power cut anywhere: the folder is still there and so is the guard's mark, so the next start does
# it again, and a file that's back already is left alone. state/undo/changed (written first) keeps what
# was found changed, so the second try still knows which mods.
undo_files() {
    local why=$1 k v pass src c m bad= lost= mods= off= own= changed= fw binds= all=
    [ -s $U/list ] || return 1
    undo_lock || return 3
    [ -s $U/list ] || return 1
    [ "$2" != cut ] || undo_cut || return 1   # an engine's apply ended it since, and that isn't undone
    [ "$(sum $U/list)" != absent ] || { echo "$(date) undo: md5 doesn't work here"; return 2; }   # nothing could be told apart
    fw=$(getprop ro.build.fingerprint 2>/dev/null)
    [ -n "$fw" ] || { echo "$(date) undo: can't read which firmware this is"; return 2; }
    set -f
    [ -f $U/changed ] && while read -r k v; do
        case $k in mod) undo_mod "$v" ;; *) changed=1 ;; esac
    done < $U/changed
    # it had begun, and couldn't note what it found (/data full): files that are back already don't show which mods
    [ ! -f $U/by-owner ] || [ -f $U/changed ] || { all=1; changed=1; }
    [ "$(cat $D/state/binds.txt 2>/dev/null)" = "$(cat $U/binds.txt 2>/dev/null)" ] || { binds=1; changed=1; }
    while read -r k v; do
        case $k in
            firmware)
                if [ "$v" != "$fw" ]; then
                    echo "$(date) undo: the head unit's firmware changed since ($v): nothing put back"
                    undo_drop
                    return 1
                fi ;;
            binds) [ -z "$binds$all" ] || undo_mod "$v" ;;
            file)
                set -- $v
                [ -z "$all" ] && [ "$(sum "$ROOT$8")" = "$1" ] || { changed=1; undo_mod "$7"; } ;;
        esac
    done < $U/list
    if [ -z "$changed" ]; then
        echo "$(date) undo: every file is as at the last good start, so HMG-API's changes aren't why Android doesn't start"
        undo_drop
        return 1
    fi
    # begun by hand: noted first (an empty file, so there's room on a full /data too), or a power cut from
    # here on would leave it half done, as the guard hasn't acted
    [ "$why" != owner ] || { cat /dev/null > $U/by-owner; } 2>/dev/null || echo "$(date) undo: couldn't note that it began"
    # /data full: on without it, as the files matter most (a power cut from here on may then leave those mods on)
    c=; for v in $mods; do c="${c:+$c,}$v"; done
    { { echo "found" && echo "mod ${c:--}"; } > $U/changed.new && sync && mv $U/changed.new $U/changed; } 2>/dev/null \
        || { rm -f $U/changed.new; echo "$(date) undo: couldn't write $U/changed (is /data full?): going on without it"; }
    sync   # the name too, before /system (its own filesystem) changes
    $H remount rw || { echo "$(date) undo: can't remount /system rw"; return 2; }
    for pass in absent copy; do   # added files go first: room for the others
        while read -r k v; do
            [ "$k" = file ] || continue
            set -- $v
            case $8 in /system/*) ;; *) continue ;; esac
            rm -f "$ROOT$8.hmgapi-new"
            [ "$(sum "$ROOT$8")" = "$1" ] && continue
            if [ "$1" = absent ]; then
                rm -f "$ROOT$8"; [ ! -e "$ROOT$8" ] || { bad=1; continue; }
            else
                [ $pass = copy ] || continue
                src=   # the saved copy, or the stock backup when that's the same file
                for c in "$U/files/$6" "$D/stock$8"; do [ "$(sum "$c")" = "$1" ] && { src=$c; break; }; done
                if [ -z "$src" ]; then
                    lost="$lost $8"
                    echo "$(date) undo: can't put back $8: its saved copy is gone or damaged"
                    continue
                fi
                undo_put "$src" $1 $2 $3 $4 $5 "$8" $6 || { bad=1; echo "$(date) undo: couldn't put back $8"; continue; }
            fi
            case $8 in *.apk|*.odex|*.jar) undo_cache "$8" ;; esac
            echo "$(date) undo: put back $8"
        done < $U/list
    done
    while read -r k v; do   # the folders HMG-API made since, innermost first; one with anything in it stays
        case "$k $v" in "folder /system/"*) rmdir "$ROOT$v" 2>/dev/null ;; esac
    done < $U/list
    sync
    $H remount ro >/dev/null 2>&1
    [ -z "$bad" ] || return 2
    if [ -n "$binds" ]; then
        cat $U/binds.txt > $D/state/binds.txt.new && mv $D/state/binds.txt.new $D/state/binds.txt || return 2
    fi
    # off, not removed: nothing applies them again until the owner turns them on. Their code may be
    # newer than the files that went back, so it doesn't load either
    for v in $mods; do
        if [ -d $D/mods/$v ]; then cat /dev/null > $D/mods/$v/.disabled || return 2; off="$off $v"
        elif [ $v = hmgapi ]; then own=1; fi   # HMG-API's own change set (engine BaseState)
    done
    for v in $lost; do echo "$v"; done > $U/lost
    m="HMG-API put the files mods changed on /system back as they were at the last good start"
    [ "$why" = guard ] && m="Android failed to start several times in a row after a change, so $m"
    [ -z "$off" ] || m="$m, and turned off:$off"
    [ -z "$own" ] || m="$m. HMG-API's own Wi-Fi change went back too, and the next apply puts it in again (Settings, Wi-Fi turns it off)"
    [ "$why" = guard ] && m="$m. Something else may have stopped it"
    [ -z "$off" ] || m="$m. To try a mod again, turn it on in Mods and apply"
    [ -z "$lost" ] || m="$m. Not put back (the saved copy is gone or damaged):$lost"
    echo "$m." > $D/public/undone && chmod 644 $D/public/undone
    # the app opens once to say so, after the restart (both callers do one). By hand over adb they know.
    # Before the undo is called done: a power cut in between must not lose it
    [ "$why" != guard ] || { echo > $RS; echo undone > $D/state/open-once; } 2>/dev/null
    # done: the engine makes its record match from here (Undo.settle)
    rm -rf $D/state/undone
    sync
    mv $U $D/state/undone || return 2
    sync
    rm -rf $D/state/undone/files
    # The guard counts from 0 again: tripped, or at its limit, it couldn't undo the next change, such as the
    # retry the words above speak of. Only now: with the power cut before the rename, the next start must
    # still see that it acted. Safe mode stays on
    if [ "$why" = guard ] && { echo 0 > $D/hook/starts.new; } 2>/dev/null && sync && [ -s $D/hook/starts.new ] \
        && mv $D/hook/starts.new $D/hook/starts; then rm -f $D/hook/boot $D/hook/tripped; fi
    hlog e "$m."
    return 0
}
if [ "$1" = undo ]; then
    trap '[ "$(cat $UL/pid 2>/dev/null)" != $$ ] || rm -rf $UL' EXIT   # here, not in undo_lock: a shell may run a function's own when it returns
    case $2 in
        proven) undo_proven; exit $? ;;
        guard|resume) undo_files $2 $3; exit $? ;;
    esac
    undo_files owner; r=$?
    [ $r != 3 ] || r=2
    case $r in
        0) [ -n "$HMGAPI_UNDO_FOR" ] || echo "Restart the head unit." ;;
        1) echo "Nothing to undo: no file changed since the last good start." ;;
        *) echo "Not finished: run it again (an engine command may be running). Once it has begun, HMG-API also goes on with it by itself." ;;
    esac
    exit $r
fi
echo "$(date) boot"
rm -f $D/public/restart-needed $D/public/restart-lost   # a restart the last boot was waiting for (or refused): this start is it

# An install, update or uninstall cut off (a power cut, a restart) leaves the progress file at
# "running" until the next one rewrites it, and the app's progress screen would show it as still
# going. Nothing can be running at this point unless it holds the install lock (lib.sh
# install_lock: a live install.sh, or one just taking it, with no pid yet): otherwise it's
# marked failed, saying it was cut off. Power cuts at every step left a unit that starts and a
# second run that finishes (2026-12-10, an emulated US EV6), so the advice is to run it again.
PG=$D/public/progress
if [ -f "$PG" ] && grep -q '^state=running$' "$PG"; then
    lp=$(cat $ROOT/dev/.hmgapi-install/pid 2>/dev/null)
    # the same live test as lib.sh's lock_live (keep the two alike): lib.sh isn't sourced here
    if [ -n "$lp" ] && grep -q install.sh /proc/$lp/cmdline 2>/dev/null; then
        :   # running now
    elif [ -d $ROOT/dev/.hmgapi-install ] && [ -z "$lp" ]; then
        :   # being taken right now
    else
        # every other line copied as it is (grep, not echo: the unit's mksh expands backslashes in
        # echo's arguments), then the three that change; the app reads key=value lines in any order
        if { grep -v -e '^state=' -e '^result=' -e '^restart=' "$PG"
             echo "state=failed"
             echo "result=It was cut off before it finished (the head unit lost power or restarted). Run it again to finish."
             echo "restart=no"; } > "$PG.new" && chmod 644 "$PG.new" && mv "$PG.new" "$PG"; then
            echo "$(date) progress: an install or uninstall was cut off, marked failed for the app"
        else
            rm -f "$PG.new"
        fi
    fi
fi

# The restart after a rollback, once the car is parked. A restart takes the reverse camera's
# picture away for about a minute (Android shows it on these units), and right after power-on,
# when this runs, the driver may be about to reverse: in P isn't enough then. So it waits, in
# the background, for HMG-API's parked state (the owner's rule: off, in P, the driver got out),
# or in P with the car off; on a car whose power status can't be read, in P for two minutes in
# a row. hmgapid's reboot checks P again. Meanwhile public/restart-needed tells the app (its
# Restart needed pill). With no gear reading for 10 minutes (the vehicle service never came up,
# or the car didn't answer), no restart: the notice stays, and the app's Restart asks
# the owner (the warning plus override). The app opens now if it was to open after the restart
# (open_app: only if the car's own service says P). A QuickBoot suspend doesn't end the wait. While the
# car reads as not in P there's no time limit, on purpose: the restart happens the next time
# the car is parked, however long that takes (don't "fix" it with a timeout). hmgapid refusing
# because the next start would run no zygote (78, #397's window) ends the wait: no retry, and
# public/restart-lost in place of restart-needed, so the app says not to restart (and opens now, too).
# Refusing because an install or uninstall is running (77) doesn't end it: the restart comes once
# that has finished.
restart_when_parked() {
    local poll=${HMGAPI_PARK_POLL:-10} tries=${HMGAPI_PARK_TRIES:-60} hold=${HMGAPI_PARK_HOLD:-120} unread=0 inp=0 g p k r why
    { echo > $RS; } 2>/dev/null
    echo "rolled back at $(date): restart once the car is parked" > $D/public/restart-needed
    chmod 644 $D/public/restart-needed
    while :; do
        g=-; p=-; k=-
        set -- $($H vehicle gear.park power parked 2>/dev/null)
        while [ $# -ge 2 ]; do
            case $1 in gear.park) g=$2 ;; power) p=$2 ;; parked) k=$2 ;; esac
            shift 2
        done
        case $g in
            1) unread=0; inp=$((inp + 1)) ;;
            0) unread=0; inp=0 ;;
            *) unread=$((unread + 1)); inp=0
               if [ $unread -ge $tries ]; then
                   echo "$(date) no gear reading: not restarting (the app asks the owner)"
                   echo "rolled back at boot; the gear can't be read, so the restart was left to the owner" > $D/public/restart-needed
                   open_now
                   return 0
               fi ;;
        esac
        if [ "$k" = 1 ] || { [ "$g" = 1 ] && [ "$p" != on ] && [ "$p" != - ]; } \
            || { [ "$g" = 1 ] && [ "$p" = - ] && [ $((inp * poll)) -ge $hold ]; }; then
            echo "$(date) parked (gear.park $g, power $p, parked $k): restarting"
            # the guard tripped: this closes the app that said so, so the next start opens it again
            [ ! -f $D/hook/tripped ] || rm -f $D/state/guard-told
            r=0; why=$($H reboot 2>&1) || r=$?
            [ $r = 0 ] && return 0
            if [ $r = 78 ]; then
                echo "$(date) $why"
                echo "$why" > $D/public/restart-lost
                chmod 644 $D/public/restart-lost
                rm -f $D/public/restart-needed
                open_now
                return 0
            fi
            [ -n "$why" ] || why="hmgapid didn't restart"
            echo "$(date) $why (exit $r): waiting again"
        fi
        sleep $poll
    done
}
# The guard acted at an earlier start, or at this one (its limit across restarts), or an undo was cut off: first of all
UNDONE= due=
if undo_due; then sh "$0" undo $due && UNDONE=1; fi
# Already detached (own session, output to boot.log), so the background jobs start from
# here: through `hmgapid sh` they'd hold its output pipe (mksh's saved fds), and this with it.
if [ -s $D/state/binds.txt ]; then ($H binds > $D/binds.log 2>&1 || hlog w "mods' binds didn't all go in (exit $?): see $D/binds.log") </dev/null & fi
if [ -f $D/public/HmgApi.apk ]; then sh $D/app-pending.sh </dev/null >/dev/null 2>&1 & fi
# then, after NEMESIS was removed, HMG-API checks its own state once (after-nemesis.sh), with the
# boot line already back
if [ -f $D/hook-check.sh ]; then (sh $D/hook-check.sh; [ ! -f $D/after-nemesis.sh ] || sh $D/after-nemesis.sh) </dev/null >/dev/null 2>&1 & fi
if [ -x $ROOT/system/xbin/nemesis ]; then (sleep 120; $H engine nemesis-sync) </dev/null >$D/nemesis-sync.log 2>&1 & fi
# mods' relocatable native recipes, for this unit's libraries: a library that changed since (a
# firmware update, another package's build of it) gets its sites found once, kept by its md5
if grep -qs '"native_sites"' $D/mods/*/mod.json; then (sleep 60; $H engine sites || hlog w "engine sites didn't finish (exit $?): see $D/sites.log") </dev/null >$D/sites.log 2>&1 & fi
# the points HMG-API's map lacks only because it's older than them, mapped and checked on this
# car (state/local-map.json): only when the map, the catalogue or the stock files changed since,
# so after an HMG-API install or update. Used from the next start. The owner's switch skips it.
if [ -d $D/maps ] && [ ! -f $D/settings/allow/no_local_points ]; then (sleep 90; $H engine map-car --local --if-needed || hlog w "engine map-car --local didn't finish (exit $?): see $D/map-local.log") </dev/null >$D/map-local.log 2>&1 & fi
# Once after an install or update (install.sh leaves state/open-once), and after an undo for the
# boot guard (undo_files leaves it, the app's banner says what went back): open the HMG-API app
# so the owner sees its status (hooks on or off and why, the map, the Car Report) with no
# tile, NEMESIS or adb, since the tile needs the hooks. Waits for Android and for the app's own
# install (app-pending.sh), gives the launcher and projection apps 20 s, then opens it only on an
# explicit "in P", checked right before opening (a shift out of P during the 20 s is seen):
# HMG-API's vehicle service, else the car's own system service (lib.sh stock_gear_park, no map
# needed). No reading is never taken for P. The flag goes only once open.sh succeeded. Given up
# after an hour: tried again at the next start. With a restart to come ($RS) it's left to the
# start after it, also when an undo begins while this waits; when that restart isn't coming by
# itself after all, open_now has it opened in this one ($OPEN: the flag alone doesn't say so, as
# an install leaves it for the restart after it).
# The same, once each time the boot guard turned the hooks off (guard_off) and no undo put it
# right: the tile and the star key choice go with the hooks, and the app is where the reset is.
# state/guard-told: the owner has been told of this one; it goes once the guard is reset (the app,
# engine boot-guard, an undo, an install), and just before restart_when_parked's restart, which
# closes the app. With no gear reading for 10 minutes, or when open.sh fails, the car's own toast
# says it and what to do; not while the car reads as not in P (it waits for P instead).
# A crash loop trips the guard in the middle of a boot, long after these steps ran, and with
# QuickBoot the next one can be weeks away: so this stays and looks once a minute, while the
# hooks are on (mksh's own sleep and tests, no process started).
OPEN=$ROOT/dev/.hmgapi-open-now
if [ -f $D/state/open-once ] || [ -f $D/hook/enable ]; then (
    step=${HMGAPI_TEST_STEP:-10}; tries=${HMGAPI_TEST_TRIES:-360}; unread=${HMGAPI_TEST_UNREAD:-60}
    in_p() {
        g=$($H vehicle gear.park 2>/dev/null)
        # no reading from the vehicle service (not "not in P"): the car's own service
        case "$g" in
            "gear.park 1") g=1 ;;
            "gear.park 0") g=0 ;;
            *) g=$(. $D/lib.sh 2>/dev/null; command -v stock_gear_park >/dev/null 2>&1 && stock_gear_park) ;;
        esac
        case "$g" in 0|1) noread=0 ;; *) noread=$((noread + 1)) ;; esac
        [ "$g" = 1 ]
    }
    # the hooks are off by the boot guard: tripped, or a count of starts the zygote wrapper can't
    # read (zygote.c readcount: there, but doesn't start with a digit). Sets why, for the toast.
    # Not when they're off by hand (hook/disable), or were never on (no hook/enable)
    guard_off() {
        local n=
        [ -f $D/hook/enable ] && [ ! -e $D/hook/disable ] || return 1
        why="turned its hooks off because Android kept failing to start with them"
        [ ! -e $D/hook/tripped ] || return 0
        [ -e $D/hook/starts ] || return 1
        IFS= read -r n 2>/dev/null < $D/hook/starts
        case "$n" in [0-9]*) return 1 ;; esac
        why="keeps its hooks off because its count of failed starts can't be read"
    }
    # told: the same as the file, for this boot: a /data that can't be written mustn't open the app
    # every minute (echo, not ":": a redirection that fails on ":" ends the shell)
    told=
    guard_new() { [ -z "$told" ] && [ ! -f $D/state/guard-told ] && guard_off; }
    guard_told() { told=1; { mkdir -p $D/state && echo told > $D/state/guard-told; } 2>/dev/null; }
    guard_reset() { told=; [ ! -f $D/state/guard-told ] || rm -f $D/state/guard-told; }
    # sys.boot_completed stays 1 while a crashed Android starts again: it's back once its package
    # manager answers
    android_back() { case "$(pm path android 2>/dev/null)" in package:*) return 0 ;; esac; return 1; }
    guard_toast() {
        guard_new && android_back || return 0
        guard_told
        hlog w "HMG-API $why, and the app couldn't be opened to say so ($1)"
        am broadcast -a com.hkmc.intent.action.TOAST -e com.hkmc.intent.extra.TOAST_MESSAGE \
            "HMG-API $why. Mods with code don't run and its tile is gone. To turn them back on, install the same HMG-API release again with the USB stick." \
            --ez com.hkmc.intent.extra.TOAST_POPUPSHOWING true >/dev/null 2>&1
    }
    # open_app <seconds>: once Android, the app and P are there; <seconds> for the apps to start.
    # For the guard alone it stops when the guard is reset meanwhile: an install that did it has
    # its own open waiting, for after the restart. once: it's for state/open-once, until that's gone
    # (an uninstall) or a restart is to come
    open_app() {
        n=0 settled= noread=0 once=
        rm -f $OPEN
        [ ! -f $D/state/open-once ] || once=1
        while [ $n -lt $tries ]; do
            [ -f $D/state/open-once ] || once=
            if [ -n "$once" ] && [ -e $RS ]; then
                once=; echo "$(date) open-once: a restart is to come: next start"
            fi
            [ -n "$once" ] || guard_off || return 0
            if [ "$(getprop sys.boot_completed)" = 1 ] && [ ! -f $D/public/HmgApi.apk ]; then
                [ -n "$settled" ] || { sleep $1; settled=1; continue; }   # (from the top: that was a while)
                in_p && break
                [ $noread -lt $unread ] || guard_toast "no gear reading"
            fi
            sleep $step; n=$((n + 1))
        done
        [ $n -lt $tries ] || { echo "$(date) open-once: Android, the app or P not there within the hour: next start"; return; }
        echo "$(date) open-once: opening the app"
        if sh $D/open.sh; then
            [ -e $RS ] || rm -f $D/state/open-once $OPEN   # (an undo during open.sh: again after its restart)
            ! guard_off || guard_told
            echo "$(date) open-once: opened"
        else
            rc=$?
            echo "$(date) open-once: open.sh failed (exit $rc): next start"
            guard_toast "open.sh failed"
        fi
    }
    guard_off || guard_reset
    if { [ -f $D/state/open-once ] && [ ! -e $RS ]; } || guard_new; then open_app ${HMGAPI_TEST_SETTLE:-20}; fi
    # boot.sh gone: uninstalled
    while [ -f $D/hook/enable ] || { [ -f $D/boot.sh ] && [ -f $D/state/open-once ] && { [ -e $RS ] || [ -e $OPEN ]; }; }; do
        guard_off || guard_reset
        if { { [ -e $OPEN ] && [ -f $D/state/open-once ]; } || guard_new; } && android_back; then
            open_app ${HMGAPI_TEST_SETTLE:-60}   # its home screen a while after
        fi
        sleep ${HMGAPI_TEST_WATCH:-60}
    done
) </dev/null >$D/open-once.log 2>&1 & fi
# the restart the flag was kept for isn't coming by itself: open now (the job above, within a minute)
open_now() { rm -f $RS; [ ! -f $D/state/open-once ] || { echo > $OPEN; } 2>/dev/null; }
# a journal, or staged updates an apply put in mods/ (state/staged-swap.json) before it was cut off;
# or an undo (above, or one a power cut left) the engine hasn't put on its record yet
recover_now() {   # 0: something was rolled back
    # Restart only after a recover that finished (it takes the journal away). One that
    # failed part-way has "rolled back" in its log too and keeps the journal: restarting
    # on that would come straight back here, at every start. It's tried again at the
    # next start instead, and `hmgapid engine recover` says what's wrong.
    if $H engine recover > $D/recover.log 2>&1; then
        grep -q "rolled back" $D/recover.log || grep -q "trial undone" $D/recover.log
    else
        hlog w "recover didn't finish (exit $?, see $D/recover.log): not restarting, tried again at the next start"
        return 1
    fi
}
if [ -f $D/state/journal.json ] || [ -f $D/state/staged-swap.json ] || [ -d $D/state/undone ]; then
    if recover_now; then UNDONE=1; fi
fi
if [ -n "$UNDONE" ]; then
    echo "$(date) something was rolled back: restarting once the car is parked"
    restart_when_parked </dev/null &   # its lines go to boot.log too (this script's output, a file)
fi
# The hooks run, so the wrapper counts failed starts (one it can't read keeps the hooks off too)
hooks_on() {
    local s=
    [ -f $D/hook/enable ] && [ ! -f $D/hook/disable ] && [ ! -f $D/hook/tripped ] || return 1
    [ -f $D/hook/starts ] || return 0
    read -r s < $D/hook/starts
    case "$s" in [0-9]*) ;; *) return 1 ;; esac
}
server_pid() { ps system_server 2>/dev/null | while read -r s p r; do case $p in [0-9]*) echo $p; break ;; esac; done; }
# This start, watched to its end: an apply can come at any time, and a crash loop never leaves this
# kernel boot, so the guard's acting is seen here, not at a next one. With no undo kept, only a look
# once a minute. A good start is Android up (sys.boot_completed) and the wrapper's count of failed starts
# back at 0 (the home screen stayed up), for HMGAPI_UNDO_GOOD seconds of the unit awake: a QuickBoot
# sleep and wake is the same start, and a crash in between counts from 0. With the hooks off nothing counts,
# and sys.boot_completed stays 1 in a crash loop: then the same system_server all that time, and Android
# answering at the end. No time limit: a unit stuck on its boot animation is decided at a later start.
undo_watch() {
    local poll=${HMGAPI_UNDO_POLL:-3} need=${HMGAPI_UNDO_GOOD:-120} idle=${HMGAPI_UNDO_IDLE:-60}
    local tries=${HMGAPI_UNDO_TRIES:-10} step=$poll good=0 n=0 fails=0 kept= gave= s p= was=
    while [ -f $D/boot.sh ]; do   # gone: uninstalled
        if [ ! -s $U/list ]; then
            step=$poll; good=0; n=0; fails=0; kept= gave=
            sleep $idle
            continue
        fi
        [ -z "$gave" ] || undo_cut || { gave=; fails=0; }   # that one is over: the next one gets its tries
        if undo_due && { [ -z "$gave" ] || guard_acted; }; then
            good=0
            sh "$0" undo $due
            case $? in
                0) recover_now   # Dalvik starts again now: the engine's record, and a journal's settings
                   echo "$(date) undone: restarting once the car is parked"
                   restart_when_parked
                   continue ;;
                1) [ ! -s $U/list ] || sleep $((idle * 10))   # nothing to put back; kept for a journal only
                   continue ;;
                3) sleep $((step * 3)); continue ;;   # an engine or an install at work: not a try
            esac
            fails=$((fails + 1))
            [ $fails != $tries ] || { step=30; hlog e "putting back what changed since the last good start hasn't worked yet: see $D/boot.log"; }
            [ $fails -lt $tries ] || guard_acted || { gave=1; kept=1; }   # nothing says Android doesn't start: the next start tries again
            sleep $((step * 3))
        # (files rolled back at this start, a restart to come: that start is the one that counts)
        elif [ -z "$kept$UNDONE" ] && [ "$(getprop sys.boot_completed)" = 1 ]; then
            s=0 p=
            if hooks_on; then
                [ ! -f $D/hook/starts ] || read -r s < $D/hook/starts
            else
                p=$(server_pid)
                { [ -n "$p" ] && [ "$p" = "$was" ]; } || s=1
                was=$p
            fi
            if [ "$s" = 0 ]; then good=$((good + step)); else good=0; fi
            if [ $good -ge $need ]; then
                if [ -n "$p" ]; then case "$(pm path android 2>/dev/null)" in package:*) ;; *) good=0 ;; esac; fi
                if [ $good != 0 ] && sh "$0" undo proven; then
                    good=0
                    # still there: an apply of this boot, which only a later one can prove
                    [ -f $D/state/journal.json ] || kept=1
                fi
            fi
        else
            good=0
        fi
        n=$((n + 1))
        [ $n != 200 ] || [ $step -ge 30 ] || step=30   # ten minutes on: no hurry any more
        sleep $step
    done
}
undo_watch </dev/null &
# Apps an apply stopped (pm disable) while their files changed and never started again: a power
# cut or a killed engine in the middle. Android keeps them off across restarts (GPM, DiPO, iAP2,
# navigation...). pm needs Android up, so once it is, and only with the files put back (the
# engine keeps them off while an unfinished apply's journal is there). One that fails (pm refused,
# or Android's package manager still busy just after boot) is tried once more a minute later;
# failing again, the apps stay off until the next start, so HMG-API's log says which (the Car
# Report lists it) and public/held-failed tells the app; a start that releases them takes it away.
# The same step puts back the Android settings recover couldn't, with Android not up yet above
# (state/settings-pending.json).
if [ -s $D/state/held.txt ] || [ -s $D/state/settings-pending.json ]; then
    (n=0; while [ "$(getprop sys.boot_completed)" != 1 ] && [ $n -lt 300 ]; do sleep 2; n=$((n + 1)); done
     $H engine release-held && { rm -f $D/public/held-failed; exit 0; }
     rc=$?; echo "$(date) release-held didn't finish (exit $rc): once more in a minute"
     sleep ${HMGAPI_HELD_RETRY:-60}
     $H engine release-held && { rm -f $D/public/held-failed; exit 0; }
     rc=$? left=
     # only settings waiting (the engine was busy): no app is off, so no notice
     [ -s $D/state/held.txt ] || { rm -f $D/public/held-failed; hlog w "a mod's Android settings aren't back yet (exit $rc, see $D/held.log): tried again at the next start"; exit 0; }
     [ -f $D/state/held.txt ] && while read -r p rest; do [ -n "$p" ] && left="$left $p"; done < $D/state/held.txt
     m="apps HMG-API stopped while their files changed are still off:${left:- (see held.log)}. Starting them again failed twice (exit $rc; $D/held.log says why); the next start tries again"
     { echo "$m" > $D/public/held-failed.new && chmod 644 $D/public/held-failed.new && mv $D/public/held-failed.new $D/public/held-failed; } 2>/dev/null \
         || rm -f $D/public/held-failed.new
     hlog e "$m"
    ) </dev/null >$D/held.log 2>&1 &
else
    rm -f $D/public/held-failed   # nothing held now (an apply or recover started them): nothing still off
fi
echo "$(date) boot done"
