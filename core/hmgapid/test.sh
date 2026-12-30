#!/bin/sh
# EH: a printf format for the smallest ARM ELF32 binary in one piece (lib.sh is_runnable): the
# 52-byte header and one 84-byte loaded segment. The stand-ins' own text follows it.
EH='\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000\001\000\000\000\000\000\000\000\064\000\000\000\000\000\000\000\000\000\000\000\064\000\040\000\001\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\124\000\000\000\005\000\000\000\000\020\000\000'
# Off-car test of hmgapid under qemu-arm (binfmt): the real daemon and client,
# pointed at a temp root, the host's sh, and a fake packages.list. Three builds
# test the three kinds of caller: shell/root, the hmgapi.app uid, anyone else.
set -e
cd "$(dirname "$0")"
# what the daemon runs gets the unit's PATH (/sbin:/system/bin:...): host commands by full path
SLEEP=$(command -v sleep); CAT=$(command -v cat); SH=$(command -v sh); RM=$(command -v rm)
T=$(mktemp -d)
RUNAS=   # how the root daemon below is started (and ended)
cleanup() {
    [ -z "$RUNAS" ] || grp_end
    pkill -f "$T/" 2>/dev/null || true   # the test daemons (their paths contain $T)
    rm -rf "$T"
}
trap cleanup EXIT
[ -n "$KEEP_T" ] && trap - EXIT
ME=$(id -u)
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] found in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }

# build <name> <shell uid> <packages.list line or empty> [more -D flags]
# (system uid: 99998, no one, as this test may run as uid 1000; the sys build gives -DSYSTEM_UID itself)
build() {
    mkdir -p "$T/$1/root/mods"
    printf '%s\n' "$3" > "$T/$1/packages.list"
    printf '#!/bin/sh\necho "fake logcat $*"\n' > "$T/$1/logcat"
    printf '#!/bin/sh\necho "$*" >> "%s/engine.log"\ncase "$*" in *--trial*) '"$SLEEP"' 2; : > "%s/engine.done" ;; esac\necho "app_process $* CLASSPATH=$CLASSPATH ROOT=$ANDROID_ROOT KEEP=$KEEPME PRELOAD=${LD_PRELOAD:-none}"\n' "$T/$1" "$T/$1" > "$T/$1/app_process"
    # settings-store: what's in the file hmgapid wrote (it's deleted once the engine has run)
    printf 'case "$3" in settings-store) echo "IN=$(%s "$5")" ;; esac\n' "$CAT" >> "$T/$1/app_process"
    # publish-state: fails if pub.fail is there as it starts, lasts while pub.hold is, hangs once for pub.hang
    printf 'case "$3" in publish-state) r=0; [ ! -e "%s/pub.fail" ] || r=1; [ ! -e "%s/pub.hang" ] || { '"$RM"' "%s/pub.hang"; exec '"$SLEEP"' 60; }; while [ -e "%s/pub.hold" ]; do '"$SLEEP"' 0.1; done; exit $r ;; esac\n' "$T/$1" "$T/$1" "$T/$1" "$T/$1" >> "$T/$1/app_process"
    printf '#!/bin/sh\n'"$CAT"' "%s/bootprop" 2>/dev/null\n' "$T/$1" > "$T/$1/getprop"
    chmod +x "$T/$1/logcat" "$T/$1/app_process" "$T/$1/getprop"
    mkdir -p "$T/$1/system/bin"; printf "$EH"'stock' > "$T/$1/system/bin/app_process"   # what the next start runs (zygote_lost)
    OUT="$T/$1" sh build.sh -DNOCAPCHECK -DROOTDIR="\"$T/$1/root\"" -DSH="\"/bin/sh\"" -DLOGCAT="\"$T/$1/logcat\"" \
        -DREBOOT="\"/bin/true\"" -DAPP_PROCESS="\"$T/$1/app_process\"" -DPACKAGES_LIST="\"$T/$1/packages.list\"" -DGETPROP="\"$T/$1/getprop\"" -DUSBROOT="\"$T/$1/usb\"" -DBOOTMARK="\"$T/$1/bootmark\"" -DINSTALL_LOCK="\"$T/$1/install-lock\"" -DSYSTEMDIR="\"$T/$1/system\"" -DSOCK_NAME="\"hmgapid-test-$1-$$\"" -DVEHICLE_SOCK="\"hmgapi-vehicle-test-$$\"" \
        -DSHELL_UID="$2" $(case " $4" in *" -DSYSTEM_UID="*) ;; *) echo -DSYSTEM_UID=99998 ;; esac) $4 >/dev/null
}
run() { b=$1; shift; "$T/$b/hmgapid" "$@" 2>&1; }
code() { b=$1; shift; set +e; "$T/$b/hmgapid" "$@" >/dev/null 2>&1; c=$?; set -e; echo $c; }

build root "$ME" ""
build app 99999 "hmgapi.app $ME 0 /data/data/hmgapi.app default 3003"
build other 99999 "hmgapi.app 12345 0 /data/data/hmgapi.app default 3003"
build mod 99999 "hmgapi.app 12345 0 /data/data/hmgapi.app default 3003
com.example.demo $ME 0 /data/data/com.example.demo default 3003,1015"
# system_server's uid (HMG-API's driver profile watcher): this test's uid, not shell's
build sys 99999 "hmgapi.app 12345 0 /data/data/hmgapi.app default 3003" "-DSYSTEM_UID=$ME -DSYSTEM_SERVER_CMD=\"$T/sys/hmgapid\" -DPEER_CMD_PAST_QEMU"
mkdir -p "$T/mod/root/state" "$T/mod/root/mods/demo"
printf 'com.example.demo demo\n' > "$T/mod/root/state/apps.txt"

check "client without daemon" "hmgapid: not running" "$(run root ping)"
mkdir -p "$T/root/root/stock"; chmod 700 "$T/root/root/stock"   # as an older hmgapid left it
for b in root app other mod sys; do
    out=$(KEEPME=yes LD_PRELOAD= "$T/$b/hmgapid" daemon)
    check "$b daemon starts" "hmgapid: started" "$out"
done
check "second daemon refuses" "hmgapid: already running" "$("$T/root/hmgapid" daemon)"

# --- root/shell caller
check "ping" "ok" "$(run root ping)"
check "version: Engine.java's" "hmgapid $(sed -n 's/.*HMGAPI_VERSION = "\(.*\)";/\1/p' ../runtime/java/hmgapi/engine/Engine.java)" "$(run root version)"
check "sh output and exit code" "hi 3" "$(run root sh 'echo hi; exit 3' | tr '\n' ' ')$(code root sh 'exit 3')"
check "sh stderr streamed" "err" "$(run root sh 'echo err >&2')"
# a background job with its output elsewhere (the boot hook's "(sleep 120; ...) &") must not
# hold the client: only fds 1 and 2 may have the pipe, and those it redirected
t0=$(date +%s)
run root sh "($SLEEP 6) </dev/null >/dev/null 2>&1 &" >/dev/null
check "sh: a background job doesn't hold the client" "yes" "$([ $(( $(date +%s) - t0 )) -lt 4 ] && echo yes || echo no)"
# ... nor one holding a copy of the pipe made after the exec: the unit's mksh keeps fds 1 and 2
# above 9 while it applies ">file 2>&1", and the job inherits them (seen on the US EV6: 1.0.1's
# boot hook still waited two minutes). 9>&1 makes such a copy here (dash takes one digit only).
t0=$(date +%s)
out=$(run root sh "echo before; ($SLEEP 6) 9>&1 </dev/null >/dev/null 2>&1 & echo after")
check "sh: a job holding a copy of the pipe doesn't hold the client either" "yes|before after" "$([ $(( $(date +%s) - t0 )) -lt 4 ] && echo yes || echo no)|$(echo $out)"
check "... and the exit code still comes back" "5" "$(code root sh "($SLEEP 6) 9>&1 </dev/null >/dev/null 2>&1 & exit 5")"
big=$(run root sh 'i=0; while [ $i -lt 20000 ]; do echo 0123456789; i=$((i+1)); done' | wc -c)
check "220 KB of output, not cut" "220000" "$big"
mkdir -p "$T/root/root/mods/demo" "$T/root/root/mods/other"
check "mods list" "demo	enabled other	enabled" "$(run root mods | sort | tr '\n' ' ' | sed 's/ $//')"
check "disable" "disabled (apply to change files; its hooks stop now)" "$(run root disable demo)"
check "disabled file" "yes" "$([ -e "$T/root/root/mods/demo/.disabled" ] && echo yes || echo no)"
has "mods shows disabled" "demo	disabled" "$(run root mods)"
check "enable" "enabled (apply to change files; live mods change now, others at the next start)" "$(run root enable demo)"
sleep 1
has "a switch publishes the live state" "hmgapi.engine.Engine publish-state" "$(cat "$T/root/engine.log" 2>/dev/null)"
check "bad id refused" "2" "$(code root disable ../x)"
check "reserved id refused" "2" "$(code root disable hmgapi)"
check "missing mod" "1" "$(code root disable nope)"
printf '{"id": "demo"}\n' > "$T/root/root/mods/demo/mod.json"
printf '{"settings": []}\n' > "$T/root/root/mods/demo/settings.json"
check "mod-file mod.json" '{"id": "demo"}' "$(run root mod-file demo mod.json)"
check "mod-file settings.json" '{"settings": []}' "$(run root mod-file demo settings.json)"
check "mod-file other names refused" "2" "$(code root mod-file demo patches.json)"
check "mod-file no path tricks" "2" "$(code root mod-file ../demo mod.json)"
check "mod-file missing file" "1" "$(code root mod-file other mod.json)"
# binds (the mount itself needs real root; these check everything around it)
mkdir -p "$T/root/root/state"
check "binds: none" "no binds" "$(run root binds)"
printf '/system/bin/sh /sbin/adbd adbd\n' > "$T/root/root/state/binds.txt"
has "binds: source outside a mod's folder refused" "bind refused" "$(run root binds)"
printf '%s/root/mods/x/files/nope /sbin/adbd adbd\n' "$T/root" > "$T/root/root/state/binds.txt"
rm -f "$T/root/root/state/binds.failed"
has "binds: missing binary" "bind: no $T/root/root/mods/x/files/nope" "$(run root binds)"
check "binds: failure recorded" "$T/root/root/mods/x/files/nope /sbin/adbd adbd" "$(cat "$T/root/root/state/binds.failed")"
has "binds: failed line not tried again" "skip (failed before)" "$(run root binds)"
# a bind that hangs the unit: its line is in binds.trying before the mount, and two such starts in a
# row give it up. The mod's file links to the target, so there's nothing to mount, and the daemon is
# killed while it waits for the service, as a hang and a restart would
# (a plain name: on merged-/usr systems the first one can be "[", which grep would read as a pattern)
BT=; for f in /sbin/*; do case ${f##*/} in *[!A-Za-z0-9._-]*) continue ;; esac; [ -f "$f" ] && { BT=$f; break; }; done
mkdir -p "$T/root/root/mods/x/files"; ln -sf "$BT" "$T/root/root/mods/x/files/hang"
L="$T/root/root/mods/x/files/hang $BT hangtest"
echo "$L" > "$T/root/root/state/binds.txt"; rm -f "$T/root/root/state/binds.failed"
for n in 1 2; do
    "$T/root/hmgapid" binds > /dev/null 2>&1 &
    i=0; until [ "$(grep -c . "$T/root/root/state/binds.trying" 2>/dev/null)" = $n ] || [ $i -ge 80 ]; do sleep 0.1; i=$((i + 1)); done
    pkill -9 -f "$T/root/hmgapid" || true; sleep 0.5
    check "binds: try $n marked before its check" "$n|no" "$(grep -cxF "$L" "$T/root/root/state/binds.trying")|$([ -e "$T/root/root/state/binds.failed" ] && echo yes || echo no)"
    KEEPME=yes LD_PRELOAD= "$T/root/hmgapid" daemon > /dev/null; sleep 0.5
done
has "binds: given up after two" "bind: given up, the unit went down during its last tries: $L" "$(run root binds)"
check "... marked failed, its tries gone" "$L|no" "$(cat "$T/root/root/state/binds.failed")|$([ -e "$T/root/root/state/binds.trying" ] && echo yes || echo no)"
has "... not tried again" "skip (failed before)" "$(run root binds)"
echo "$L" > "$T/root/root/state/binds.trying"
printf '%s/root/mods/x/files/nope /sbin/adbd adbd\n' "$T/root" > "$T/root/root/state/binds.txt"; rm -f "$T/root/root/state/binds.failed"
run root binds > /dev/null || true
check "binds: a try that came to its end leaves no mark" no "$([ -e "$T/root/root/state/binds.trying" ] && echo yes || echo no)"
# ... nor one that was cut off once, came to its end since, and then the next bind hangs
N="$T/root/root/mods/x/files/nope /sbin/adbd adbd"
echo "$N" > "$T/root/root/state/binds.trying"; printf '%s\n%s\n' "$N" "$L" > "$T/root/root/state/binds.txt"; rm -f "$T/root/root/state/binds.failed"
"$T/root/hmgapid" binds > /dev/null 2>&1 &
i=0; until grep -qxF "$L" "$T/root/root/state/binds.trying" 2>/dev/null || [ $i -ge 80 ]; do sleep 0.1; i=$((i + 1)); done
pkill -9 -f "$T/root/hmgapid" || true; sleep 0.5
check "binds: a try that came to its end clears the cut-off ones before it" "$L" "$(cat "$T/root/root/state/binds.trying")"
rm -f "$T/root/root/state/binds.trying"
KEEPME=yes LD_PRELOAD= "$T/root/hmgapid" daemon > /dev/null; sleep 0.5
# safe mode: no bind but adbd's
{ echo "$L"; printf '%s/root/mods/x/files/nope /sbin/adbd adbd\n' "$T/root"; } > "$T/root/root/state/binds.txt"
rm -f "$T/root/root/state/binds.failed"; : > "$T/root/root/SAFE"
printf '%s\n%s\n' "$L" "$L" > "$T/root/root/state/binds.trying"
out=$(run root binds || true)
has "binds: safe mode skips a mod's" "skip (safe mode): $L" "$out"
has "... but tries adbd's" "bind: no $T/root/root/mods/x/files/nope" "$out"
check "... and the skipped one isn't marked failed" "0" "$(grep -cxF "$L" "$T/root/root/state/binds.failed")"
check "... its cut-off tries still counted" 2 "$(grep -cxF "$L" "$T/root/root/state/binds.trying")"
rm -f "$T/root/root/SAFE"
has "... so it's given up once safe mode is off" "bind: given up, the unit went down during its last tries: $L" "$(run root binds || true)"
check "... and then they're gone" no "$([ -e "$T/root/root/state/binds.trying" ] && echo yes || echo no)"
rm -f "$T/root/root/state/binds.failed"; rm -r "$T/root/root/mods/x"
check "binds: app may not" "13" "$(code app binds)"
rm -f "$T/root/root/state/binds.txt" "$T/root/root/state/binds.failed"
# a client that goes away: sh is stopped, an engine command finishes
rm -f "$T/root/sh.done" "$T/root/engine.done"
"$T/root/hmgapid" sh "$SLEEP 2; echo x; $SLEEP 1; : > $T/root/sh.done" >/dev/null 2>&1 & c1=$!
"$T/root/hmgapid" engine apply --trial >/dev/null 2>&1 & c2=$!
sleep 1; kill $c1 $c2 2>/dev/null || true
sleep 4
check "client gone: sh command stopped" "no" "$([ -e "$T/root/sh.done" ] && echo yes || echo no)"
check "client gone: engine apply still finishes" "yes" "$([ -e "$T/root/engine.done" ] && echo yes || echo no)"
check "setting-set" "saved (live settings change now; apply for file changes)" "$(run root setting-set demo '{"a": 1}')"
check "setting-get" '{"a": 1}' "$(run root setting-get demo)"
check "setting file mode" "-rw-------" "$(ls -l "$T/root/root/settings/demo.json" | cut -c1-10)"
check "... no temp file left" "" "$(ls -a "$T/root/root/settings" | grep '\.tmp$' || true)"
check "settings must be an object" "2" "$(code root setting-set demo 'nope')"
check "hmgapi settings allowed" "0" "$(code root setting-set hmgapi '{}')"
check "unset setting is {}" "{}" "$(run root setting-get other)"
# a mod with per-profile settings (state/profile-mods.txt): the engine's values for the
# current profile, and a set goes through the engine (settings-store), which splits them
mkdir -p "$T/root/root/state/settings"
printf 'other\nprof\n' > "$T/root/root/state/profile-mods.txt"
printf '{"g": 1}' > "$T/root/root/settings/prof.json"
check "profile mod, no resolved values yet: the global file" '{"g": 1}' "$(run root setting-get prof)"
printf '{"g": 1, "p": 2}' > "$T/root/root/state/settings/prof.json"
check "profile mod: the current profile's values" '{"g": 1, "p": 2}' "$(run root setting-get prof)"
check "profile mod: a mod named like it isn't one (pro)" "{}" "$(run root setting-get pro)"
o=$(run root setting-set prof '{"p": 3}')
has "profile mod: setting-set runs the engine's settings-store" "hmgapi.engine.Engine settings-store prof $T/root/root/settings/.prof." "$o"
# each call its own file, settings/.<id>.<pid>.json.in (two saves at once: AwsomeFox, #591)
in1=${o#*settings-store prof }; in1=${in1%% *}
check "... with the values in its own file, named for the call" "IN={\"p\": 3} yes" "$(printf '%s\n' "$o" | grep '^IN=') $(case ${in1##*/} in .prof.[0-9]*.json.in) echo yes ;; *) echo "no: $in1" ;; esac)"
check "... and the file is gone after it (the engine busy or failing leaves none)" "no" "$([ -e "$in1" ] && echo yes || echo no)"
o=$(run root setting-set prof '{"p": 4}'); in2=${o#*settings-store prof }; in2=${in2%% *}
check "... another call, another file" "yes IN={\"p\": 4}" "$([ "$in1" != "$in2" ] && echo yes) $(printf '%s\n' "$o" | grep '^IN=')"
check "... none left in settings/" "" "$(ls -a "$T/root/root/settings" | grep '\.json\.in$' || true)"
# the profile the values were read for (the app sends it): passed on to the engine, which refuses a
# save once the car is on another; a mod without per-profile settings doesn't need it (#591 follow-ups)
has "... with the profile they were read for: passed to settings-store" ".json.in 2 CLASSPATH=" "$(run root setting-set prof '{"p": 5}' 2)"
check "... -2 to 2 only" "2" "$(code root setting-set prof '{"p": 5}' 7)"
check "... not a profile mod: taken, not needed" "saved (live settings change now; apply for file changes)" "$(run root setting-set demo '{"a": 1}' 1)"
rm -f "$in1" "$in2"
check "... and the global file as it was (the engine writes it)" '{"g": 1}' "$(cat "$T/root/root/settings/prof.json")"
check "... not an object: refused before the engine" "2" "$(code root setting-set prof 'nope')"
check "profile: not known yet" "-1" "$(run root profile)"
printf '2\n' > "$T/root/root/state/profile"
check "profile: the engine's state/profile" "2" "$(run root profile)"
has "profile-event: root may (maintainers)" "hmgapi.engine.Engine profile guest-off" "$(run root profile-event guest-off)"
check "profile-event: only the car's events" "2" "$(code root profile-event 7)"
has "log runs logcat" "fake logcat -d -v time -s HMG-API:V" "$(run root log)"
check "unknown op" "2" "$(code root frobnicate)"
check "engine runs app_process" "app_process /system/bin hmgapi.engine.Engine apply --trial CLASSPATH=/system/framework/hmgapi-hook.jar ROOT=/system KEEP=yes PRELOAD=none" "$(run root engine apply --trial)"
check "engine refuses other subcommands" "2" "$(code root engine rm -rf)"
check "... and says which it takes (ENGINE_OPS, one line each)" \
  "usage: engine plan | apply [--trial] [--force] [--gear-unknown-ok] | keep | restore | status | recover | install <zip> | remove <id> | safe [on | off] | nemesis-sync | map | map-car [--local | --write | --forget] | verify-map | report [--usb] | rescue-stick | problem record [--no-log] [--crash-dumps] [--crash-reports] [--kernel] [--usb] [--seconds N] | problem stop | boot-guard [reset] | usb-port [reset] | sites | catalog [--refresh] | catalog-plan <id>... [--update] | catalog-install <id>... [--any-car[=<id>,...]] [--any-author=<id>,...] | updates [--refresh] | update <id>... | --all | hmgapi [--force] | update-check | update-source <id> catalogue | releases | off | default | audio-effects [on | off]" \
  "$(run root engine rm -rf 2>&1)"
check "engine: audio-effects (the guard's step and the owner's way back) runs" "0" "$(code root engine audio-effects off)"
check "engine: report-options (a Car Report's late options) runs" "0" "$(code root engine report-options car-report-x)"
check "engine: a command listed but not in the usage (probe) runs" "0" "$(code root engine probe)"
check "engine: release-held (boot.sh starts the apps a cut-off apply left stopped) runs" "0" "$(code root engine release-held)"
check "engine: a command with its arguments (map-car --local) runs" "0" "$(code root engine map-car --local)"
check "engine: a longer name than a listed one (map-carx) is refused" "2" "$(code root engine map-carx)"
check "engine: the table's hidden mark isn't part of a name (-probe)" "2" "$(code root engine -probe)"
check "engine: no command is refused" "2" "$(code root engine)"
has "engine usb-port reset: passed to the engine" "hmgapi.engine.Engine usb-port reset" "$(run root engine usb-port reset)"
has "engine safe: passed to the engine" "hmgapi.engine.Engine safe on" "$(run root engine safe on)"
check "root dir mode (traverse only for apps)" "drwx--x--x" "$(ls -ld "$T/root/root" | cut -c1-10)"
check "stock dir mode (traverse only: the zygote wrapper's fallback runs for am and pm too)" "drwx--x--x" "$(ls -ld "$T/root/root/stock" | cut -c1-10)"
has "log file" "(root) disable -> 0" "$(cat "$T/root/root/hmgapid.log")"

# --- the hmgapi.app uid
check "app: mods" "0" "$(code app mods)"
check "app: setting-set" "0" "$(code app setting-set x '{}')"
check "app: sh refused" "13" "$(code app sh 'echo no')"
check "app: profile" "-1" "$(run app profile)"
check "app: profile-event refused (only system_server's watcher)" "13" "$(code app profile-event 1)"

# --- system_server (uid 1000): the driver profile watcher, nothing else
check "system: ping" "ok" "$(run sys ping)"
check "system: profile" "-1" "$(run sys profile)"
has "system: profile-event runs the engine" "hmgapi.engine.Engine profile 1 CLASSPATH=/system/framework/hmgapi-hook.jar" "$(run sys profile-event 1)"
check "system: profile-event guest-to-1" "0" "$(code sys profile-event guest-to-1)"
check "system: profile-event none (a car with no profiles)" "0" "$(code sys profile-event none)"
mkdir -p "$T/sys/root/state" && echo none > "$T/sys/root/state/profile"
check "profile: -2 for a car with no profiles" "-2" "$(run sys profile)"
rm -f "$T/sys/root/state/profile"
mkdir -p "$T/sys/root/state"; printf 'echo "keeper verb=$* args=$#"\n' > "$T/sys/root/state/wifi.sh"
check "system: ap2 up refused while ap2 mode is off" "ap2 mode is off (hmgapid allow wifi_ap2 on): the second hotspot isn't started" "$(run sys ap2 up)"
check "... plain too" "1" "$(code sys ap2 plain)"
check "... a stop still runs" "keeper verb=ap2 down args=2" "$(run sys ap2 down)"
# ap2 mode's default is the unit's (state/ap2.default, written by the engine): on on tcc803x
echo on > "$T/sys/root/state/ap2.default"
check "default on (tcc803x), no switch: ap2 up runs" "keeper verb=ap2 up projection args=3" "$(run sys ap2 up)"
mkdir -p "$T/sys/root/settings/allow"; : > "$T/sys/root/settings/allow/no_wifi_ap2"
check "... the owner's off switch: refused" 1 "$(code sys ap2 up)"
rm -f "$T/sys/root/settings/allow/no_wifi_ap2"; : > "$T/sys/root/settings/allow/ap2_after_wifi"
check "the owner's option, no home Wi-Fi connected yet: refused, both" "1 1" "$(code sys ap2 up) $(code sys ap2 plain)"
has "... says what it waits for" "starts with the restart after home Wi-Fi first connects, as you chose" "$(run sys ap2 up)"
mkdir -p "$T/sys/root/wifi/ap2"; cat /proc/sys/kernel/random/boot_id > "$T/sys/root/wifi/joined"
has "... connected in this boot: the restart, and what to use meanwhile" "starts with the next restart. Until then, use the hotspot in the car's own settings" "$(run sys ap2 plain)"
echo earlier-boot > "$T/sys/root/wifi/joined"; check "... in an earlier boot: runs" "keeper verb=ap2 up projection args=3" "$(run sys ap2 up)"
rm -f "$T/sys/root/settings/allow/ap2_after_wifi" "$T/sys/root/wifi/joined"; cat /proc/sys/kernel/random/boot_id > "$T/sys/root/wifi/ap2/late"
check "the keeper first started long after this boot: refused" 1 "$(code sys ap2 plain)"
check "... a stop still runs" "keeper verb=ap2 down args=2" "$(run sys ap2 down)"
rm -f "$T/sys/root/wifi/ap2/late"; echo none > "$T/sys/root/state/ap2.default"; : > "$T/sys/root/settings/allow/wifi_ap2"
check "no Wi-Fi: refused even with the on switch" 1 "$(code sys ap2 up)"
rm -f "$T/sys/root/state/ap2.default" "$T/sys/root/settings/allow/wifi_ap2"
for b in sys app root; do mkdir -p "$T/$b/root/settings/allow"; : > "$T/$b/root/settings/allow/wifi_ap2"; done
check "system: ap2 up runs the keeper's verb, for projection (HMG-API's Wi-Fi hooks)" "keeper verb=ap2 up projection args=3" "$(run sys ap2 up)"
check "system: ... ap2 down" "keeper verb=ap2 down args=2" "$(run sys ap2 down)"
check "system: ap2 plain: the owner's own hotspot, through the keeper's ap2 up plain" "keeper verb=ap2 up plain args=3" "$(run sys ap2 plain)"
check "system: ... ap2 status, never the hotspot key" "keeper verb=ap2 status args=2" "$(run sys ap2 status)"
check "system: ap2 hooks (the Wi-Fi hooks are in this boot) runs the keeper's verb" "keeper verb=ap2 hooks args=2" "$(run sys ap2 hooks)"
check "... the app may not say it" 13 "$(code app ap2 hooks)"
cp "$T/sys/hmgapid" "$T/sys/other-system-app"
check "uid 1000 but not system_server (another system app): ap2 refused" "13" "$(set +e; "$T/sys/other-system-app" ap2 down >/dev/null 2>&1; echo $?)"
rm -f "$T/sys/other-system-app"
# a caller that goes away (a timeout, a killed client) doesn't cut the keeper's script off halfway
printf '%s 1; : > "%s/ap2.done"; echo done\n' "$SLEEP" "$T/sys" > "$T/sys/root/state/wifi.sh"   # (the PATH hmgapid gives scripts has no sleep)
"$T/sys/hmgapid" ap2 down >/dev/null 2>&1 & cl=$!
sleep 0.3; kill -9 $cl 2>/dev/null || true; wait $cl 2>/dev/null || true
sleep 1.5
check "a killed ap2 call: the keeper's script still finishes" yes "$([ -f "$T/sys/ap2.done" ] && echo yes || echo no)"
printf 'echo "keeper verb=$* args=$#"\n' > "$T/sys/root/state/wifi.sh"
mkdir -p "$T/sys/root/wifi/ap2" "$T/root/root/wifi/ap2" "$T/app/root/wifi/ap2" "$T/root/root/state" "$T/app/root/state"
printf 'Ab3dEf6hJk8mNp2q\n' > "$T/sys/root/wifi/ap2/plain.key"
check "system: hotspot-key refused" "13" "$(code sys hotspot-key)"
for b in root app; do cp "$T/sys/root/state/wifi.sh" "$T/$b/root/state/wifi.sh"; done
check "root and shell: ap2 status shows the key HMG-API made" "keeper verb=ap2 status args=2
hotspot key: none made (the hotspot's own key is used, or it hasn't started yet)" "$(run root ap2 status)"
printf 'Ab3dEf6hJk8mNp2q\n' > "$T/root/root/wifi/ap2/plain.key"; printf 'Ab3dEf6hJk8mNp2q\n' > "$T/app/root/wifi/ap2/plain.key"
has "... once there is one" "hotspot key: Ab3dEf6hJk8mNp2q" "$(run root ap2 status)"
check "the app: hotspot-key" "hotspot key: Ab3dEf6hJk8mNp2q" "$(run app hotspot-key)"
check "the app: ap2 plain (the owner's hotspot from the app)" "keeper verb=ap2 up plain args=3" "$(run app ap2 plain)"
check "the app: ap2 down, status" "keeper verb=ap2 down args=2|0" "$(run app ap2 down)|$(code app ap2 status)"
check "the app: never the projection hotspot (ap2 up)" "13" "$(code app ap2 up)"
printf 'bad key\n' > "$T/app/root/wifi/ap2/plain.key"
check "... a key file that isn't one key: not shown" "1" "$(code app hotspot-key)"
check "a mod: hotspot-key refused" "13" "$(code mod hotspot-key)"
check "allow hotspot_data: a switch (off by default)" "off" "$(run root allow hotspot_data)"
check "allow hotspot_open: a switch (off by default)" "off" "$(run root allow hotspot_open)"
check "system: ... any other ap2 verb refused" "2" "$(code sys ap2 rm)"
check "system: ... no extra arguments" "13" "$(code sys ap2 up 36)"
rm -f "$T/sys/root/state/wifi.sh"
check "system: ap2 with no keeper: said, refused" "the Wi-Fi keeper isn't set up (HMG-API settings)" "$(run sys ap2 up)"
check "a mod: ap2 refused" "13" "$(code mod ap2 up)"
check "system: anything else refused (mods)" "13" "$(code sys mods)"
check "system: ... setting-get" "13" "$(code sys setting-get demo)"
check "system: ... sh" "13" "$(code sys sh 'echo no')"
check "system: ... engine" "13" "$(code sys engine status)"
has "system: logged as system" "(system) profile-event" "$(cat "$T/sys/root/hmgapid.log")"
# a mod's service running as uid 1000 ("user": "system", hello-service) is its mod, not
# system_server: known by its session before its uid
Y=$T/sys/root
mkdir -p "$Y/mods/sysvc/bin"
printf '"$1" whoami > "$HMGAPI_DATA/who"; "$1" services > /dev/null 2>&1; echo $? > "$HMGAPI_DATA/services.rc"; "$1" profile-event 1 > /dev/null 2>&1; echo $? > "$HMGAPI_DATA/event.rc"\n' > "$Y/mods/sysvc/bin/ask.sh"
printf 'sysvc ask root boot no script bin/ask.sh - %s\n' "$T/sys/hmgapid" > "$Y/state/services.txt"
i=0; while [ $i -lt 40 ] && [ ! -f "$Y/run/sysvc/ask/event.rc" ]; do sleep 0.25; i=$((i+1)); done
check "system uid: a mod's service is its mod (whoami)" sysvc "$(cat "$Y/run/sysvc/ask/who" 2>/dev/null)"
check "... and gets its mod's ops (services)" 0 "$(cat "$Y/run/sysvc/ask/services.rc" 2>/dev/null)"
check "... but not system_server's profile-event" 13 "$(cat "$Y/run/sysvc/ask/event.rc" 2>/dev/null)"
: > "$Y/state/services.txt"
# --- setting: one setting by key, through the engine (hmgapi.engine.SettingCommand)
has "root: setting list runs the engine" "hmgapi.engine.Engine setting list CLASSPATH=/system/framework/hmgapi-hook.jar" "$(run root setting list)"
has "root: setting set, value passed as one word" "hmgapi.engine.Engine setting set hmgapi park_rule 300" "$(run root setting set hmgapi park_rule 300)"
has "app: setting set any id" "hmgapi.engine.Engine setting set demo k a b c" "$(run app setting set demo k 'a b c')"
check "setting: bad verb" 2 "$(code root setting frob x)"
check "setting: set needs a value" 2 "$(code root setting set demo k)"
check "setting: get needs a key" 2 "$(code root setting get demo)"
check "system: setting refused" 13 "$(code sys setting list)"
check "app: remount refused" "13" "$(code app remount rw)"
# a restart only in P (op_reboot): no vehicle service here, so no gear reading
check "app: reboot with no gear reading refused" "76" "$(code app reboot)"
has "... and says how to go on" "reboot --gear-unknown-ok" "$(run app reboot)"
check "app: reboot --gear-unknown-ok allowed" "0" "$(code app reboot --gear-unknown-ok)"
check "app: reboot with another argument refused (not an op it may use)" "13" "$(code app reboot --now)"
check "app: engine allowed" "0" "$(code app engine status)"
check "app: safe mode switch allowed" "0" "$(code app engine safe off)"

# --- anyone else
check "other: ping" "ok" "$(run other ping)"
check "other: mods refused" "13" "$(code other mods)"
check "other: sh refused" "13" "$(code other sh 'echo no')"
check "other: engine refused" "13" "$(code other engine status)"

# --- services (the supervisor runs them as this user: off-car tests aren't root)
S=$T/root/root
mkdir -p "$S/mods/svc/bin"
printf 'echo "started $HMGAPI_MOD/$HMGAPI_SERVICE data=$HMGAPI_DATA android_data=$ANDROID_DATA args=$*"\necho run >> "$HMGAPI_DATA/runs"\nexec '"$SLEEP"' 60\n' > "$S/mods/svc/bin/loop.sh"
printf 'echo crash >> "$HMGAPI_DATA/runs"\nexit 3\n' > "$S/mods/svc/bin/crash.sh"
printf 'echo once\n' > "$S/mods/svc/bin/once.sh"
printf 'echo "dns=$ANDROID_DNS_MODE"\n' > "$S/mods/svc/bin/dns.sh"
printf '"$1" whoami > "$HMGAPI_DATA/who"; '"$SH"' -c "\\"$1\\" whoami > \\"$HMGAPI_DATA/who2\\""\n' > "$S/mods/svc/bin/ask.sh"
cat > "$S/state/services.txt" <<EOS
svc loop root boot yes script bin/loop.sh - a b
svc crash root boot yes script bin/crash.sh -
svc once root boot no script bin/once.sh -
svc later root android yes script bin/loop.sh -
svc dexy root boot no jar bin/x.jar com.example.Main --flag
svc bad root boot yes script ../../etc/passwd -
svc ask root boot no script bin/ask.sh - $T/root/hmgapid
hmgapi vehicle root boot no jar /system/framework/hmgapi-hook.jar hmgapi.vehicle.Hub
svc steal root boot no jar /system/framework/hmgapi-hook.jar hmgapi.vehicle.Hub
hmgapi other root boot no jar /system/framework/other.jar x.Main
hmgapi net root boot no script $S/state/net.sh - 1a2b
hmgapi wifi root boot no script $S/state/wifi.sh - 3c4d
hmgapi wifinet root boot no script $S/state/net.sh -
hmgapi netx root boot no script $S/state/other.sh -
svc netsteal root boot no script $S/state/net.sh -
svc dnsmode root boot no script bin/dns.sh -
EOS
printf 'echo "keeper $*"\n' > "$S/state/net.sh"
printf 'echo "wifi keeper dns=$ANDROID_DNS_MODE."\n' > "$S/state/wifi.sh"
waitfor() { i=0; while [ $i -lt 40 ]; do if eval "$1"; then return 0; fi; sleep 0.25; i=$((i+1)); done; return 1; }
waitfor '[ -f "$S/run/svc/loop/runs" ]' || true
sleep 2
st() { run root services svc | awk -v n="$1" '$2 == n { print $3 }'; }
check "service started at boot" running "$(st loop)"
has "its log: env and args" "started svc/loop data=$S/run/svc/loop android_data=$S/run/svc/loop args=a b" "$(run root service-log svc loop)"
check "its own folder" "drwx------" "$(ls -ld "$S/run/svc/loop" | cut -c1-10)"
check "one-shot service ran and stays exited" exited "$(st once)"
check "android service waits for Android" waiting "$(st later)"
check "bad path refused" "" "$(st bad)"
has "HMG-API's own service runs from its jar" "app_process /system/bin --nice-name=hmgapi.vehicle hmgapi.vehicle.Hub CLASSPATH=/system/framework/hmgapi-hook.jar" "$(run root service-log hmgapi vehicle)"
check "a mod can't run HMG-API's jar" "" "$(st steal)"
check "HMG-API's services: only its jar" "" "$(run root services hmgapi | awk '$2 == "other"')"
has "the home Wi-Fi keeper runs" "wifi keeper" "$(run root service-log hmgapi wifi)"
check "a keeper script only under its own name" "" "$(run root services hmgapi | awk '$2 == "wifinet"')"
has "a mod's service: its lookups in its own process (never netd's cellular DNS)" "dns=local" "$(run root service-log svc dnsmode)"
has "HMG-API's own keepers: the system's DNS" "wifi keeper dns=." "$(run root service-log hmgapi wifi)"
has "wpa: nobody listening" "wpa_supplicant isn't answering" "$(run root wpa "$T/no-such-socket" STATUS)"
# a command from stdin ("-"): what carries a network's key, so it's in no argument
python3 - "$T/wpa.sock" "$T/wpa.got" <<'PY' &
import socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
s.bind(sys.argv[1]); s.settimeout(30)
for _ in range(3):
    try: d, who = s.recvfrom(4096)
    except socket.timeout: break
    open(sys.argv[2], "ab").write(b"[" + d + b"]")
    s.sendto(b"<3>CTRL-EVENT-SCAN-RESULTS", who); s.sendto(b"OK\n", who)
PY
WPAPY=$!
n=0; while [ ! -S "$T/wpa.sock" ] && [ $n -lt 50 ]; do sleep 0.1; n=$((n + 1)); done
check "wpa: a command as an argument" OK "$(run root wpa "$T/wpa.sock" PING)"
check "wpa -: the command from stdin" OK "$(printf '%s\n' 'SET_NETWORK 1 psk "a $ key  9"' | run root wpa "$T/wpa.sock" -)"
check "... its first line only, no newline needed" OK "$(printf 'STATUS\nnot this' | run root wpa "$T/wpa.sock" -)"
check "... sent as it is" '[PING][SET_NETWORK 1 psk "a $ key  9"][STATUS]' "$(cat "$T/wpa.got")"
has "... a longer one than any command: refused" "too long" "$(head -c 600 /dev/zero | tr '\0' a | run root wpa "$T/wpa.sock" -)"
wait $WPAPY 2>/dev/null || true
# wifi: the app's home Wi-Fi verbs, through the keeper's script; the key only in its environment
mv "$S/state/wifi.sh" "$S/state/wifi.sh.keep"
check "wifi: off without its keeper" "home Wi-Fi is off (HMG-API settings)" "$(run root wifi saved)"
mkdir -p "$S/settings/allow"; : > "$S/settings/allow/home_wifi"
has "wifi: switched on, its keeper not there yet: what to do, not \"off\"" "home Wi-Fi is on, but not set up yet: try again in a few seconds" "$(run root wifi now)"
check "... refused" 1 "$(code root wifi now)"
rm -f "$S/settings/allow/home_wifi"
mkdir -p "$T/app/root/state"
for d in "$S" "$T/app/root"; do printf 'echo "verb=$1 net=$2 key=$HMGAPI_WIFI_PSK args=$#"\n' > "$d/state/wifi.sh"; done
check "wifi: join, the key in the environment" "verb=join net=Home key=sekret-key args=2" "$(run root wifi join Home sekret-key)"
check "wifi: saved" "verb=saved net= key= args=1" "$(run root wifi saved)"
check "wifi: the HMG-API app may" "verb=forget net=Home key= args=2" "$(run app wifi forget Home)"
check "wifi: anyone else may not" 13 "$(code other wifi saved)"
check "wifi: unknown verb" 2 "$(code root wifi up)"
check "wifi: now, minutes passed on" "verb=now net=20 key= args=2" "$(run app wifi now 20)"
check "wifi: back" "verb=back net= key= args=1" "$(run app wifi back)"
check "wifi: move" "verb=move net= key= args=1" "$(run app wifi move)"
# wifi iface / dhd: root and shell only (a hotspot next to the car's own client); no wireless driver here,
# and qemu-arm has no generic netlink: the error comes back cleanly, never a crash
check "wifi iface: the HMG-API app may not" 13 "$(code app wifi iface list)"
check "wifi dhd: the HMG-API app may not" 13 "$(code app wifi dhd get proptx)"
check "wifi iface: anyone else may not" 13 "$(code other wifi iface list)"
check "wifi iface: usage" 2 "$(code root wifi iface up)"
check "wifi iface add: a name over 15 characters refused" 2 "$(code root wifi iface add wlan0 abcdefghijklmnop)"
check "wifi dhd: usage" 2 "$(code root wifi dhd show proptx)"
check "wifi dhd set: only proptx and ptxmode" "only proptx and ptxmode may be set" "$(run root wifi dhd set roam_off 1)"
check "wifi dhd set: a number" "a number, please" "$(run root wifi dhd set proptx x)"
has "wifi iface list: no wireless here: the kernel's error, cleanly" "nl80211" "$(run root wifi iface list)"
check "... exit 1" 1 "$(code root wifi iface list)"
has "wifi dhd get: no driver here: the error, cleanly" "dhd: error" "$(run root wifi dhd get proptx)"
check "... exit 1" 1 "$(code root wifi dhd get proptx)"
check "wifi wl: the HMG-API app may not" 13 "$(code app wifi wl get chanspec)"
check "wifi wl: only chanspec" "only chanspec may be read" "$(run root wifi wl get roam_off)"
check "wifi wl: usage" 2 "$(code root wifi wl set chanspec 1)"
has "wifi wl get: no driver here: the error, cleanly" "wl: error" "$(run root wifi wl get chanspec)"
check "wifi wl decode: 2.4 GHz ch 6, 20 MHz" "chanspec 0x1006 channel 6 width 20 band 2.4" "$(run root wifi wl decode 0x1006)"
check "wifi wl decode: 5 GHz ch 149, 40 MHz (center 151)" "chanspec 0xd897 channel 149 width 40 band 5" "$(run root wifi wl decode 0xd897)"
check "wifi wl decode: 5 GHz ch 149 control, 80 MHz (center 155)" "chanspec 0xe09b channel 149 width 80 band 5" "$(run root wifi wl decode 0xe09b)"
check "wifi wl decode: ch 153 control of 149-161 at 80 MHz" "chanspec 0xe19b channel 153 width 80 band 5" "$(run root wifi wl decode e19b)"
check "wifi wl decode: not hex" "a hex number, please" "$(run root wifi wl decode 0xzz)"
# wifi ie: Apple's element through the driver (tcc897x hostapd has no apple_device_ie); read from the keeper's
# root-only projection file, never a command line, never printed
IE=$T/root/root/wifi/ap2; rm -rf "$IE"
check "wifi ie: the HMG-API app may not" 13 "$(code app wifi ie add wlan1)"
check "wifi ie: usage" 2 "$(code root wifi ie put wlan1)"
check "wifi ie: an odd interface name refused" 2 "$(code root wifi ie add 'wl;an1')"
has "wifi ie add: no projection network yet" "no projection network written yet" "$(run root wifi ie add wlan1)"
mkdir -p "$IE"; printf 'ssid=x\nkey=y\nie=00zz\n' > "$IE/projection"
has "wifi ie add: not hex: refused" "no Apple element in the projection network" "$(run root wifi ie add wlan1)"
printf 'ssid=x\nkey=y\nie=0000020021\nie_via=driver\n' > "$IE/projection"
out=$(run root wifi ie add wlan1 || true)
has "wifi ie add: no driver commands here (qemu: ENOTTY): stopped at the probe" "Apple's element not added on wlan1: " "$out"
hasnt "... no frame tried" "beacon" "$out"
hasnt "... the element never printed" "0000020021" "$out"
check "... exit 1" 1 "$(code root wifi ie add wlan1)"
check "wifi ie del: nothing was added" "no Apple element was added" "$(run root wifi ie del wlan1)"
# ... against the driver's answers (IE_FAKE: bcmdhd's wl_android_priv_cmd returns 0 for a command it ran, one it
# doesn't know ("OK" in the buffer) and one it ignores with Wi-Fi off (the buffer as sent); the last two print the
# command to the kernel log, so nothing with the car's element goes to it until a probe without it has run)
build ie "$ME" "" "-DIE_FAKE=\"$T/ie/fake\""
KEEPME=yes LD_PRELOAD= "$T/ie/hmgapid" daemon >/dev/null
IF=$T/ie/root/wifi/ap2; mkdir -p "$IF"; printf 'ssid=x\nkey=y\nie=0000020021\nie_via=driver\n' > "$IF/projection"
fk() { echo "$1" > "$T/ie/fake"; : > "$T/ie/fake.log"; }
sent() { cat "$IF/ie.sent" 2>/dev/null || echo none; }
for m in off:"ignored the command (Wi-Fi off in it?)" unknown:"doesn't know add_ie/del_ie"; do
    fk "${m%%:*}"; out=$(run ie wifi ie add wlan1 && echo "exit 0" || echo "exit $?")
    has "wifi ie add, driver ${m%%:*}: said, not added" "Apple's element not added on wlan1: the Wi-Fi driver ${m#*:}" "$out"
    has "... exit 1" "exit 1" "$out"
    check "... only the probe, nothing of the car's to the driver" "wlan1 del_ie 0 00A040 00" "$(cat "$T/ie/fake.log")"
    check "... nothing on record" none "$(sent)"
done
fk fail; out=$(run ie wifi ie add wlan1 && echo "exit 0" || echo "exit $?")
has "wifi ie add, the driver refusing each: each frame's error" "beacon failed (error -22), probe response failed (error -22), association response failed (error -22)" "$out"
check "... exit 1, nothing on record" "exit 1 none" "$(echo "$out" | grep -o 'exit 1') $(sent)"
fk ok; out=$(run ie wifi ie add wlan1 && echo "exit 0" || echo "exit $?")
has "wifi ie add, the driver running it: all three" "Apple's element (5 bytes) on wlan1: beacon ok, probe response ok, association response ok" "$out"
has "... exit 0" "exit 0" "$out"
hasnt "... the element never printed" "0000020021" "$out"
check "... the probe first, then the three" "wlan1 del_ie 0 00A040 00|wlan1 add_ie 0 00A040 0000020021|wlan1 add_ie 1 00A040 0000020021|wlan1 add_ie 2 00A040 0000020021" "$(paste -sd'|' "$T/ie/fake.log")"
check "... on record, with its interface" "wlan1 0000020021" "$(sent)"
fk off; out=$(run ie wifi ie del wlan1 && echo "exit 0" || echo "exit $?")
has "wifi ie del, Wi-Fi off in the driver: not taken off, said" "Apple's element added before on wlan1 not taken off: the Wi-Fi driver ignored the command (Wi-Fi off in it?) (kept on record)" "$out"
check "... exit 1, still on record, only the probe sent" "exit 1|wlan1 0000020021|wlan1 del_ie 0 00A040 00" "$(echo "$out" | grep -o 'exit 1')|$(sent)|$(cat "$T/ie/fake.log")"
fk off; out=$(run ie wifi ie add wlan1 && echo "exit 0" || echo "exit $?")
check "wifi ie add over one that can't come off: stops, nothing new sent" "exit 1|wlan1 0000020021|wlan1 del_ie 0 00A040 00" "$(echo "$out" | grep -o 'exit 1')|$(sent)|$(cat "$T/ie/fake.log")"
fk ok; out=$(run ie wifi ie del wlan0)
check "wifi ie del: from the interface it went on, whatever is asked" "Apple's element removed from wlan1" "$out"
check "... the three off there" "wlan1 del_ie 0 00A040 00|wlan1 del_ie 0 00A040 0000020021|wlan1 del_ie 1 00A040 0000020021|wlan1 del_ie 2 00A040 0000020021" "$(paste -sd'|' "$T/ie/fake.log")"
check "... off the record" none "$(sent)"
fk ok; run ie wifi ie add wlan1 >/dev/null; fk nodev
check "wifi ie del, the interface gone: the element with it, off the record" "Apple's element: its interface is gone, and the element with it|none" "$(run ie wifi ie del wlan1)|$(sent)"
check "the app's home Wi-Fi verbs still work" "verb=saved net= key= args=1" "$(run app wifi saved)"
# wifi projection: the one verb also for the projection apps (the CarPlay app runs as the system user)
# and mods that ask for "wifi": {"projection": true}. Only with a script that knows it: an older one
# would take the word for the service's argument and run a second keeper
check "wifi: projection with a keeper's script from before it: refused" 1 "$(code root wifi projection)"
has "... and says why" "from an older HMG-API" "$(run root wifi projection)"
mkdir -p "$T/mod/root/state" "$T/sys/root/state" "$T/other/root/state"
for d in "$S" "$T/app/root" "$T/mod/root" "$T/sys/root" "$T/other/root"; do cat > "$d/state/wifi.sh" <<'W'
projection() { echo "projection [$1] args=$n"; }
n=$#
case $1 in
    projection) projection "$2"; exit $? ;;
esac
echo "verb=$1"
W
done
check "wifi: projection, the app" "projection [] args=1" "$(run app wifi projection)"
check "wifi: projection anyway, root" "projection [anyway] args=2" "$(run root wifi projection anyway)"
check "wifi: projection, the system user" "projection [] args=1" "$(run sys wifi projection)"
check "... anyway" "projection [anyway] args=2" "$(run sys wifi projection anyway)"
check "... off" "projection [off] args=2" "$(run sys wifi projection off)"
check "... another word: refused" 2 "$(code sys wifi projection now)"
check "... too many" 2 "$(code sys wifi projection anyway off)"
for v in saved seen now back "now 5" "forget Home" "join Home sekret-key"; do check "... no other wifi verb ($v)" 13 "$(code sys wifi $v)"; done
# wifi scan, current, use: the app, shell and root only; the keeper's exit code and lines as they are
check "wifi: scan with a keeper's script from before it: refused" 1 "$(code app wifi scan)"
has "... and says why" "from an older HMG-API" "$(run app wifi use Willows)"
for d in "$S" "$T/app/root" "$T/mod/root" "$T/sys/root" "$T/other/root"; do cat > "$d/state/wifi.sh" <<W
scan() { [ -f "\${0%/*}/slow" ] && { $SLEEP 2; : > "\${0%/*}/slow.done"; }; printf '2437\t-61\t[ESS]\tWillows\n'; case \$1 in "") return 3 ;; quiet) return 4 ;; esac; return 0; }
projection() { echo "projection [\$1] args=\$n"; }
n=\$#
case \$1 in
    scan) scan "\$2"; exit \$? ;;
    projection) projection "\$2"; exit \$? ;;
esac
echo "verb=\$1 net=\$2"
W
done
check "wifi: scan, the app: the keeper's lines" "2437	-61	[ESS]	Willows" "$(run app wifi scan)"
check "... and its exit code (3: ask first)" 3 "$(code app wifi scan)"
check "... anyway" 0 "$(code root wifi scan anyway)"
check "... quiet: the keeper's exit code too (4: only when tapped)" 4 "$(code app wifi scan quiet)"
check "... another word, too many: usage" "2 2 2" "$(code app wifi scan now) $(code app wifi scan anyway now) $(code app wifi scan quiet now)"
check "wifi: current" "verb=current net=" "$(run app wifi current)"
check "wifi: use" "verb=use net=Two Words" "$(run app wifi use "Two Words")"
check "... no network, an empty one: usage" "2 2" "$(code app wifi use) $(code app wifi use "")"
for v in scan "scan anyway" "scan quiet" current "use Home"; do check "wifi $v: not the system user, a mod or anyone else" "13 13 13" "$(code sys wifi $v) $(code mod wifi $v) $(code other wifi $v)"; done
: > "$T/app/root/state/slow"; "$T/app/hmgapid" wifi scan >/dev/null 2>&1 & p=$!
"$SLEEP" 0.3; check "a search running: others are answered meanwhile" "ok no" "$(run app ping) $([ -f "$T/app/root/state/slow.done" ] && echo yes || echo no)"
kill $p 2>/dev/null; wait $p 2>/dev/null || true; "$SLEEP" 3
check "... its caller gone: finished all the same" yes "$([ -f "$T/app/root/state/slow.done" ] && echo yes || echo no)"
rm -f "$T/app/root/state/slow" "$T/app/root/state/slow.done"
rm -f "$T/mod/root/state/wifi.txt"
check "wifi: projection, a mod with no Wi-Fi keeper's asks" 13 "$(code mod wifi projection)"
printf 'home\nprojection demo2\nprojection dem\n' > "$T/mod/root/state/wifi.txt"
check "... a mod that didn't ask for projection" 13 "$(code mod wifi projection)"
printf 'home\nprojection other\nprojection demo\n' > "$T/mod/root/state/wifi.txt"
check "... a mod that did" "projection [] args=1" "$(run mod wifi projection)"
check "... anyway" "projection [anyway] args=2" "$(run mod wifi projection anyway)"
check "... another word: refused" 2 "$(code mod wifi projection now)"
for v in saved seen now back "now 5" "forget Home"; do check "... no other wifi verb ($v)" 13 "$(code mod wifi $v)"; done
rm -f "$T/mod/root/state/wifi.txt"
check "wifi: projection, anyone else" 13 "$(code other wifi projection)"
has "HMG-API's network keeper runs from state/net.sh" "keeper 1a2b" "$(run root service-log hmgapi net)"
check "... no other HMG-API script" "" "$(run root services hmgapi | awk '$2 == "netx"')"
check "... and a mod can't run it" "" "$(st netsteal)"
has "refusal logged" "service line refused" "$(cat "$S/hmgapid.log")"
check "log times are wall-clock seconds (time(2) is OABI only; the cars answer -ENOSYS)" yes "$(awk 'NR==1 { print ($1 > 1600000000) ? "yes" : "no" }' "$S/hmgapid.log")"
has "jar service: app_process with its jar and main class" "app_process /system/bin --nice-name=svc.dexy com.example.Main --flag CLASSPATH=$S/mods/svc/bin/x.jar" "$(run root service-log svc dexy)"
waitfor '[ "$(grep -c crash "$S/run/svc/crash/runs" 2>/dev/null)" -ge 3 ]' || true
check "a service is known by its session: whoami" svc "$(cat "$S/run/svc/ask/who" 2>/dev/null)"
check "... and so are processes it starts" svc "$(cat "$S/run/svc/ask/who2" 2>/dev/null)"
check "a plain root caller" root "$(run root whoami)"
check "crashing service restarted with backoff" yes "$([ "$(grep -c crash "$S/run/svc/crash/runs")" -ge 3 ] && echo yes || echo no)"
echo 1 > "$T/root/bootprop"
waitfor '[ "$(st later)" = running ]' || true
check "android service starts once Android is up" running "$(st later)"
pid=$(run root services svc | awk '$2 == "loop" { print $4 }')
check "restart asked" "restart svc/loop: asked" "$(run root service-restart svc loop)"
waitfor '[ "$(grep -c run "$S/run/svc/loop/runs")" -ge 2 ]' || true
check "restarted: runs again with a new pid" yes "$(n=$(run root services svc | awk '$2 == "loop" { print $4 }'); [ "$n" != "$pid" ] && [ "$(st loop)" = running ] && echo yes || echo no)"
now=$(run root services svc | awk '$2 == "loop" { print $4 }')
run root service-stop svc loop >/dev/null
waitfor '[ "$(st loop)" = stopped ]' || true
check "stopped" stopped "$(st loop)"
# stopped is set before the process exits (TERM, then KILL after 5 s): wait for both to end
waitfor '! kill -0 "$pid" 2>/dev/null && ! kill -0 "$now" 2>/dev/null' || true
check "old process gone" no "$(kill -0 "$pid" 2>/dev/null && echo yes || echo no)"
check "... and the one the stop was for" no "$([ -z "$now" ] && echo "no pid" || { kill -0 "$now" 2>/dev/null && echo yes || echo no; })"
# a service's own folder is its user's: a link put where its dalvik-cache goes must not get
# the daemon (root on the unit) to chmod or chown what it points at
echo private > "$T/private"; chmod 644 "$T/private"
rm -rf "$S/run/svc/loop/dalvik-cache"; ln -s "$T/private" "$S/run/svc/loop/dalvik-cache"
run root service-start svc loop >/dev/null
waitfor '[ "$(st loop)" = running ]' || true
check "started again" running "$(st loop)"
check "a link in place of the service's dalvik-cache: what it points at is untouched" "-rw-r--r--" "$(ls -l "$T/private" | cut -c1-10)"
check "... and the link is replaced by the folder" "drwx------" "$(ls -ld "$S/run/svc/loop/dalvik-cache" | cut -c1-10)"
pid=$(run root services svc | awk '$2 == "loop" { print $4 }')
check "public/services.txt absent while ble is off" no "$([ -e "$S/public/services.txt" ] && echo yes || echo no)"
run root allow ble on >/dev/null
waitfor '[ -f "$S/public/services.txt" ]' || true
has "public/services.txt lists running mod service pid when ble is on" "$pid svc" "$(cat "$S/public/services.txt")"
check "public/services.txt leaves out core hmgapi services" "" "$(grep ' hmgapi$' "$S/public/services.txt" || true)"
grep -v '^svc loop ' "$S/state/services.txt" > "$S/state/s.tmp" && mv "$S/state/s.tmp" "$S/state/services.txt"
waitfor '[ -z "$(st loop)" ]' || true
check "mod turned off (line gone): service stopped and dropped" "" "$(st loop)"
check "public/services.txt drops stopped service" "" "$(grep "^$pid svc$" "$S/public/services.txt" || true)"
run root allow ble off >/dev/null
waitfor '[ ! -e "$S/public/services.txt" ]' || true
check "public/services.txt removed when ble goes off again" no "$([ -e "$S/public/services.txt" ] && echo yes || echo no)"
waitfor '! kill -0 "$pid" 2>/dev/null' || true   # dropped from the list at once, TERM ends it a moment later
check "... its process ended" no "$(kill -0 "$pid" 2>/dev/null && echo yes || echo no)"
# the home Wi-Fi keeper gives the radio back when it's stopped, which can take longer than the 5 s others get;
# switched off and on again meanwhile, the new one waits for it
cp "$S/state/wifi.sh" "$S/state/wifi.sh.keep"
printf 'trap "%s 7; echo back >> %s/keeper; exit 0" TERM\necho up >> %s/keeper\nwhile :; do %s 1; done\n' "$SLEEP" "$S" "$S" "$SLEEP" > "$S/state/wifi.sh"
kline() {   # its line in services.txt: hash $1, or gone
    grep -v '^hmgapi wifi ' "$S/state/services.txt" > "$S/state/s.tmp"; [ -z "$1" ] || echo "hmgapi wifi root boot yes script $S/state/wifi.sh - $1" >> "$S/state/s.tmp"
    mv "$S/state/s.tmp" "$S/state/services.txt"
}
ks() { [ -f "$S/keeper" ] && paste -sd' ' "$S/keeper"; }
kline 5e6f; waitfor '[ "$(ks)" = up ]' || true
check "home Wi-Fi switched on: its keeper starts, no restart" up "$(ks)"
kline; sleep 2; kline 7a8b; sleep 2
check "switched off and on again: the new keeper waits for the old one" up "$(ks)"
waitfor '[ "$(ks)" = "up back up" ]' || waitfor '[ "$(ks)" = "up back up" ]' || true
check "... which gives the radio back first (not killed after 5 s)" "up back up" "$(ks)"
kline; waitfor '[ "$(ks)" = "up back up back" ]' || true
check "switched off: it gives the radio back and stays stopped" "up back up back" "$(ks)"
mv "$S/state/wifi.sh.keep" "$S/state/wifi.sh"
check "app may list services" 0 "$(code app services)"
check "other may not" 13 "$(code other services)"
check "bad names refused" 2 "$(code root service-restart ../x loop)"

# --- services' users and groups (svc_start): only a daemon running as root switches, so this one
# does. CI has sudo; anywhere else only when this already runs as root. Each service says who it is
# to hmgapid, its groups (real, effective, saved, file system; then the supplementary ones), the
# library path its shell was left with (the C library drops it when the kernel marks the exec
# secure, as Android's linker does: #378) and the group of a file it makes.
grp_end() {   # as root: its processes and most of its files are root's or its services' users'
    for p in $(pgrep -f "$T/grp/"); do $RUNAS kill -9 "$p" 2>/dev/null || true; done
    $RUNAS rm -rf "$T/grp" || true
    RUNAS=
}
if [ "$ME" = 0 ]; then RUNAS=env; elif [ -n "${CI:-}" ]; then RUNAS="sudo -n"; fi
if [ -z "$RUNAS" ]; then
    echo "skip  services' users and groups (needs root: CI runs them)"
else
    build grp "$ME" "com.example.demo2 10098 0 /data/data/com.example.demo2 default 3002
com.example.demo 10099 0 /data/data/com.example.demo default 3003,1015
com.example.none 10100 0 /data/data/com.example.none default none
com.example.old 10101 0 /data/data/com.example.old default"
    G=$T/grp/root
    mkdir -p "$G/state"
    for m in asroot assys asapp asnone asold cell home; do mkdir -p "$G/mods/$m"; done
    cat > "$G/mods/asroot/ids.sh" <<EOS
me=\$("\$1" whoami); : > made
while read -r k v; do case "\$k" in Uid:) u=\$v ;; Gid:) g=\$v ;; Groups:) s=\$v ;; esac; done < /proc/self/status
set -- \$u; u="\$*"; set -- \$g; g="\$*"; set -- \$s; s="\$*"
set -- \$($(command -v ls) -n made)
echo "mod=\$me uid=\$u gid=\$g groups=\$s made=\$4 ld=\$LD_LIBRARY_PATH."
EOS
    for m in assys asapp asnone asold cell home; do cp "$G/mods/asroot/ids.sh" "$G/mods/$m/"; done
    printf 'home 2951\ncell 0\n' > "$G/state/service-gids.txt"   # (not listed: 2950; 0: mobile data allowed)
    printf '%s script ids.sh - '"$T/grp/hmgapid"'\n' "asroot ids root boot no" "assys ids system boot no" \
        "asapp ids app:com.example.demo boot no" "asnone ids app:com.example.none boot no" \
        "asold ids app:com.example.old boot no" "cell ids app:com.example.demo boot no" "home ids root boot no" > "$G/state/services.txt"
    chmod 711 "$T" "$T/grp" "$G"; chmod -R a+rX "$G/mods" "$T/grp/hmgapid"   # the services' users pass through
    check "daemon as root starts" "hmgapid: started" "$($RUNAS "$T/grp/hmgapid" daemon 2>&1 || true)"
    for m in asroot assys asapp asnone asold cell home; do
        waitfor 'case "$(run grp service-log $m ids)" in *ld=*) true ;; *) false ;; esac' || true
    done
    libs=/vendor/lib:/system/lib.
    has "a root service: the firewall's group all through, keeps LD_LIBRARY_PATH" \
        "mod=asroot uid=0 0 0 0 gid=2950 2950 2950 2950 groups= made=2950 ld=$libs" "$(run grp service-log asroot ids)"
    has "a system service: the same, its own group a supplementary one" \
        "mod=assys uid=1000 1000 1000 1000 gid=2950 2950 2950 2950 groups=1000 1000 1007 1015 1023 1028 3001 3002 3003 made=2950 ld=$libs" "$(run grp service-log assys ids)"
    # its app's groups (packages.list; 3003: the internet) only as supplementary ones: the firewall
    # goes by the effective group, so they don't get it onto mobile data
    has "a service as the mod's app: the same, with its app's groups" \
        "mod=asapp uid=10099 10099 10099 10099 gid=2950 2950 2950 2950 groups=1015 3003 10099 made=2950 ld=$libs" "$(run grp service-log asapp ids)"
    has "... an app with no groups: only its own" \
        "mod=asnone uid=10100 10100 10100 10100 gid=2950 2950 2950 2950 groups=10100 made=2950 ld=$libs" "$(run grp service-log asnone ids)"
    has "... a packages.list line without the groups: the same" \
        "mod=asold uid=10101 10101 10101 10101 gid=2950 2950 2950 2950 groups=10101 made=2950 ld=$libs" "$(run grp service-log asold ids)"
    has "... mobile data allowed by the owner: the app's own group, and its groups" \
        "mod=cell uid=10099 10099 10099 10099 gid=10099 10099 10099 10099 groups=1015 3003 10099 made=10099 ld=$libs" "$(run grp service-log cell ids)"
    has "a mod with home Wi-Fi: its group" \
        "mod=home uid=0 0 0 0 gid=2951 2951 2951 2951 groups= made=2951 ld=$libs" "$(run grp service-log home ids)"
    grp_end
fi

# --- publishes: one at a time, any number of changes meanwhile one more after it (15 engines of
# 35 MB waited behind each other on a car), and one that failed or was cut off is done again
build pub "$ME" "" "-DPUB_RETRY=2"
P="$T/pub"; mkdir -p "$P/root/mods/demo"
pubs() { grep -c publish-state "$P/engine.log" 2>/dev/null || true; }
left() { ls "$P/root/state" | grep -E '^publish\.(want|doing)$' | tr '\n' ' '; }
check "publish: the daemon" "hmgapid: started" "$(KEEPME=yes LD_PRELOAD= "$P/hmgapid" daemon)"
: > "$P/pub.hold"
for i in 1 2 3 4 5 6 7 8; do run pub disable demo >/dev/null; run pub enable demo >/dev/null; done
sleep 1
check "publish: 16 changes while one runs: only that one runs" 1 "$(pubs)"
check "... and one more is asked for" "publish.doing publish.want " "$(left)"
rm "$P/pub.hold"
waitfor '[ "$(pubs)" = 2 ] && [ -z "$(left)" ]' || true
sleep 1
check "... one more after it, for all of them" "2 " "$(pubs) $(left)"
: > "$P/pub.fail"; run pub disable demo >/dev/null
waitfor '[ "$(pubs)" = 5 ]' || true
sleep 1
check "a publish that fails: tried three times, and not forgotten" "5 publish.doing " "$(pubs) $(left)"
has "... logged" "the mods' state wasn't published" "$(cat "$P/root/hmgapid.log")"
run pub enable demo >/dev/null
waitfor '[ "$(pubs)" = 7 ]' || true
: > "$P/pub.hold"; waitfor '[ "$(pubs)" = 8 ]' || true
sleep 0.5; rm "$P/pub.fail"; run pub disable demo >/dev/null; rm "$P/pub.hold"   # the third try fails all the same
waitfor '[ "$(pubs)" = 9 ] && [ -z "$(left)" ]' || true
check "a change during the last try that fails: published at once after it" "9 " "$(pubs) $(left)"
: > "$P/pub.fail"; run pub enable demo >/dev/null
waitfor '[ "$(pubs)" = 12 ]' || true
sleep 1; echo 1 > "$P/bootprop"   # Android up: the daemon looks for one left over
waitfor '[ "$(pubs)" -ge 13 ]' || true
sleep 9
check "one that keeps failing: one try at a time, after 2 s, 4 s, 8 s" "15 publish.doing " "$(pubs) $(left)"
rm "$P/pub.fail"
waitfor '[ -z "$(left)" ]' || true
check "... the daemon has it done again" "16 " "$(pubs) $(left)"
pkill -f "$P/hmgapid" 2>/dev/null || true
# an engine that hangs as it starts: ended after PUB_LIMIT, so it doesn't keep the others waiting for good
build hang "$ME" "" "-DPUB_LIMIT=3"
P="$T/hang"; mkdir -p "$P/root/mods/demo"
check "publish: a daemon with a short limit" "hmgapid: started" "$(KEEPME=yes LD_PRELOAD= "$P/hmgapid" daemon)"
: > "$P/pub.hang"; run hang disable demo >/dev/null
waitfor '[ ! -e "$P/pub.hang" ]' || true
run hang enable demo >/dev/null
check "a publish that hangs, and a change meanwhile: asked for" "1 publish.doing publish.want " "$(pubs) $(left)"
waitfor '[ "$(pubs)" = 2 ] && [ -z "$(left)" ]' || true
check "... published once the one that hangs is ended" "2 " "$(pubs) $(left)"
pkill -f "$P/hmgapid" 2>/dev/null || true

# --- service logs while the service runs, priority, safe mode: a daemon of its own with small
# limits (a looping echo under hmgapid wrote 885 MB in 8 s when the log was only checked at start)
build logs "$ME" "" "-DLOG_MAX=16384 -DLOG_RATE=16384 -DLOG_WINDOW=3"   # rate = cap, as on the unit
L=$T/logs/root
mkdir -p "$L/mods/spam/bin" "$L/state"
printf 'while :; do echo 0123456789012345678901234567890123456789; done\n' > "$L/mods/spam/bin/spam.sh"
printf 'i=0; while [ $i -lt 100 ]; do echo line $i; i=$((i+1)); done; exec '"$SLEEP"' 60\n' > "$L/mods/spam/bin/quiet.sh"
printf 'i=0; while [ $i -lt 1000 ]; do echo 0123456789012345678901234567890123456789; i=$((i+1)); done; exec '"$SLEEP"' 60\n' > "$L/mods/spam/bin/burst.sh"
printf 'exec '"$SLEEP"' 60\n' > "$L/state/net.sh"
printf 'spam quiet normal\n' > "$L/state/service-priority.txt"
cat > "$L/state/services.txt" <<EOS
spam spam root boot yes script bin/spam.sh -
spam quiet root boot yes script bin/quiet.sh -
spam burst root boot yes script bin/burst.sh -
hmgapi net root boot yes script $L/state/net.sh - 1a2b
EOS
# logs grown before the cap (older releases): emptied when the service starts, not kept as .1
mkdir -p "$L/logs/spam"
head -c 3145728 /dev/zero > "$L/logs/spam/quiet.log"; head -c 3145728 /dev/zero > "$L/logs/spam/quiet.log.1"
lst() { run logs services "$1" | awk -v n="$2" '$2 == n { print $3 }'; }
lpid() { run logs services "$1" | awk -v n="$2" '$2 == n { print $4 }'; }
nice_of() { [ -n "$1" ] && awk '{ print $19 }' "/proc/$1/stat" 2>/dev/null; }
check "logs daemon starts" "hmgapid: started" "$(KEEPME=yes LD_PRELOAD= "$T/logs/hmgapid" daemon)"
waitfor '[ "$(lst spam spam)" = running ]' || true
sleep 4
check "a service logging in a loop keeps running" running "$(lst spam spam)"
size=$(cat "$L/logs/spam/spam.log" "$L/logs/spam/spam.log.1" 2>/dev/null | wc -c | tr -d ' ')
check "... its log stays capped while it runs (log + .1)" yes "$([ "$size" -gt 0 ] && [ "$size" -le $((2 * 16384 + 512)) ] && echo yes || echo "no ($size bytes)")"
check "... rotated to .1" yes "$([ -s "$L/logs/spam/spam.log.1" ] && echo yes || echo no)"
# a burst (40 KB at once, then quiet): what's left out is said, and how much once its window ends
has "a burst: says what it leaves out" "the rest is left out until the next 3 s" "$(cat "$L/logs/spam/burst.log" 2>/dev/null)"
waitfor 'grep -q "KB of output left out" "$L/logs/spam/burst.log"' || true
has "... and how much, once the window ends" "KB of output left out" "$(cat "$L/logs/spam/burst.log" 2>/dev/null)"
check "... still running" running "$(lst spam burst)"
has "... in hmgapid's log too" "service output left out (KB)" "$(cat "$L/hmgapid.log")"
has "a quiet service's log is whole" "line 99" "$(run logs service-log spam quiet)"
has "... an old oversized log emptied, saying so" "[hmgapid] this log was 3 MB: emptied" "$(head -1 "$L/logs/spam/quiet.log")"
check "... and its oversized .1 gone" no "$([ -e "$L/logs/spam/quiet.log.1" ] && echo yes || echo no)"
check "a mod's service: nice 10" 10 "$(nice_of "$(lpid spam spam)")"
check "... unless it asked for normal" 0 "$(nice_of "$(lpid spam quiet)")"
check "HMG-API's own: normal" 0 "$(nice_of "$(lpid hmgapi net)")"
# safe mode: the file (as `engine safe on` writes it, or by hand)
spid=$(lpid spam spam)
echo owner > "$L/SAFE"
waitfor '[ -z "$(lst spam spam)" ]' || true
check "safe mode: a mod's service stops" "" "$(lst spam spam)$(lst spam burst)"
check "... all of them" "" "$(lst spam quiet)"
# gone is set before the process exits (TERM, then KILL after 5 s): wait for it to end
waitfor '! kill -0 "$spid" 2>/dev/null' || true
check "... its processes end" no "$([ -z "$spid" ] && echo "no pid" || { kill -0 "$spid" 2>/dev/null && echo yes || echo no; })"
check "... HMG-API's own keep running" running "$(lst hmgapi net)"
has "... logged" "safe mode on" "$(cat "$L/hmgapid.log")"
waitfor 'grep -q publish-state "$T/logs/engine.log"' || true
has "... the engine publishes the state for it" "hmgapi.engine.Engine publish-state" "$(cat "$T/logs/engine.log" 2>/dev/null)"
printf 'spam late root boot yes script bin/quiet.sh -\n' >> "$L/state/services.txt"
sleep 2
check "... a new boot-start service doesn't start" "" "$(lst spam late)"
pkill -f "$T/logs/" 2>/dev/null || true
sleep 1
check "a daemon started in safe mode" "hmgapid: started" "$(KEEPME=yes LD_PRELOAD= "$T/logs/hmgapid" daemon)"
waitfor '[ "$(lst hmgapi net)" = running ]' || true
sleep 1
check "... starts no mod's boot service" "" "$(run logs services spam)"
check "... but HMG-API's own" running "$(lst hmgapi net)"
rm "$L/SAFE"
waitfor '[ "$(lst spam late)" = running ]' || true
check "safe mode off: mods' services start again" "running running" "$(lst spam late) $(lst spam quiet)"
has "... logged" "safe mode off" "$(cat "$L/hmgapid.log")"
# hmgapid's own log: answered reads aren't in it (keepers poll them), a failed one is; LOG_MAX, then .1
echo "$(code logs version) $(code logs whoami) $(code logs setting-get hmgapi)" > "$T/reads.rc"
check "hmgapid.log: reads answered" "0 0 0" "$(cat "$T/reads.rc")"
check "... and left out of it (keepers poll them)" "" "$(grep -E ' (version|whoami|setting-get) ->' "$L/hmgapid.log" || true)"
code logs vehicle speed >/dev/null   # no vehicle service: 69
has "... a failed one logged" "vehicle -> 69" "$(cat "$L/hmgapid.log")"
rm -f "$L/hmgapid.log.1"; head -c 16384 /dev/zero | tr '\0' x >> "$L/hmgapid.log"
code logs services >/dev/null
check "... full: moved to .1" yes "$(grep -q xxxx "$L/hmgapid.log.1" 2>/dev/null && echo yes || echo no)"
check "... the new line in a fresh one" "yes no" "$(grep -q 'services ->' "$L/hmgapid.log" && echo yes || echo no) $(grep -q xxxx "$L/hmgapid.log" && echo yes || echo no)"
rm "$L/hmgapid.log.1"; head -c 65536 /dev/zero | tr '\0' x > "$L/hmgapid.log"
code logs services >/dev/null
check "... grown far past the cap (older releases): emptied, not kept as .1" "no" "$([ -e "$L/hmgapid.log.1" ] && echo yes || echo no)"
check "... saying so" "[hmgapid] this log was 64 KB: emptied" "$(head -1 "$L/hmgapid.log")"
pkill -f "$T/logs/" 2>/dev/null || true

# --- a mod's own app (its uid is an app an enabled mod declared)
check "mod app: whoami" demo "$(run mod whoami)"
check "mod app: own settings" 0 "$(code mod setting-set '{"x": 2}')"
check "mod app: own settings, with the profile" 0 "$(code mod setting-set '{"x": 2}' -1)"
check "mod app: reads them" '{"x": 2}' "$(run mod setting-get)"
check "mod app: not another mod's" 13 "$(code mod setting-get other)"
check "mod app: profile" "-1" "$(run mod profile)"
check "mod app: no profile-event" 13 "$(code mod profile-event 1)"
has "mod app: setting list means its own" "hmgapi.engine.Engine setting list demo --json" "$(run mod setting list --json)"
has "mod app: setting set its own" "hmgapi.engine.Engine setting set demo k v" "$(run mod setting set demo k v)"
check "mod app: not another mod's setting" 13 "$(code mod setting get other k)"
check "mod app: not HMG-API's own" 13 "$(code mod setting set hmgapi trust_commands on)"
check "mod app: not every mod's list" 13 "$(code mod setting list other)"
check "mod app: no sh" 13 "$(code mod sh 'echo no')"
check "mod app: no engine" 13 "$(code mod engine status)"
check "mod app: no enable" 13 "$(code mod enable demo)"
mkdir -p "$T/mod/usb/storage/usb1/Dashcam" "$T/mod/usb/storage/usb0/Other"
printf 'demo Dashcam\nother Other\n' > "$T/mod/root/state/usb.txt"
check "mod app: its USB folder" "/storage/usb1/Dashcam" "$(run mod usb)"
mkdir -p "$T/root/usb/storage/usb1/Dashcam" "$T/root/usb/storage/usb0/Other"
cp "$T/mod/root/state/usb.txt" "$S/state/usb.txt"
check "root: every mod's" "demo /storage/usb1/Dashcam other /storage/usb0/Other" "$(run root usb | sort | tr '\n' ' ' | sed 's/ $//')"
# --- vehicle readings: relayed to HMG-API's vehicle service, only what the mod declared
check "vehicle: service not running" 69 "$(code root vehicle speed)"
python3 - "hmgapi-vehicle-test-$$" "$T/vehicle.req" "$T/gear" "$T/app/install-lock" <<'PY' &
import os, socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.bind("\0" + sys.argv[1]); s.listen(4); s.settimeout(30)
held = []
for _ in range(26):   # every request the tests below make, with room
    try: c, _ = s.accept()
    except socket.timeout: break
    line = c.makefile().readline()
    open(sys.argv[2], "a").write(line)
    if line.startswith("do "): c.sendall(("ok %s\n" % line.strip()).encode()); c.close(); continue
    gear = open(sys.argv[3]).read().strip() if os.path.exists(sys.argv[3]) else "42"
    if gear.startswith("lock "):   # "lock <pid> <gear>": an install takes the lock while the gear is read
        _, pid, gear = gear.split()
        os.mkdir(sys.argv[4]); open(sys.argv[4] + "/pid", "w").write(pid + "\n")
    c.sendall("".join("%s %s\n" % (n, gear if n == "gear.park" else "42") for n in line.split()[1:]).encode())
    if "speed.held" in line: held.append(c); continue   # the car's service: its close never reached hmgapid (#145)
    c.close()
PY
VP=$!
sleep 0.5
printf 'demo speed\ndemo gear.park\nother hv.soc\n' > "$T/mod/root/state/vehicle.txt"
check "vehicle: mod reads what it declared" "speed 42 gear.park 42" "$(run mod vehicle speed gear.park | tr '\n' ' ' | sed 's/ $//')"
check "vehicle: request passed on" "read speed gear.park" "$(head -1 "$T/vehicle.req")"
check "vehicle: not declared refused" 13 "$(code mod vehicle hv.soc)"
check "vehicle: bad name refused" 2 "$(code mod vehicle 'speed;x')"
check "vehicle: root reads any" "hv.soc 42" "$(run root vehicle hv.soc)"
check "vehicle: a whole answer with the connection left open is still ok (#145)" "0 speed.held 42" "$(set +e; o=$(run root vehicle speed.held); echo "$? $o")"
check "vehicle: other app refused" 13 "$(code other vehicle speed)"
# the restart's gear check, through the same service
echo 1 > "$T/gear"
check "reboot: in P, restarts" "0 restarting" "$(set +e; o=$(run app reboot); echo "$? $o")"
echo 0 > "$T/gear"
check "reboot: not in P, refused" 75 "$(code app reboot)"
check "reboot: not in P, refused even with the override" 75 "$(code app reboot --gear-unknown-ok)"
# never while an HMG-API install or uninstall runs (lib.sh's install_lock): 77, in P or not
echo 1 > "$T/gear"
IL=$T/app/install-lock
sh -c "$SLEEP 60; :" x-uninstall.sh & HOLDER=$!
mkdir "$IL"; echo $HOLDER > "$IL/pid"
check "reboot: an uninstall running, refused" 77 "$(code app reboot)"
has "... says why" "not restarting: an HMG-API install or uninstall is running" "$(run app reboot)"
check "... with --gear-unknown-ok too" 77 "$(code app reboot --gear-unknown-ok)"
check "... before the gear" 77 "$(echo 0 > "$T/gear"; code app reboot; echo 1 > "$T/gear")"
mv "$T/app/system/bin/app_process" "$T/app/ap.keep"
check "... and before the zygote (half-way through an uninstall there may be none)" 77 "$(code app reboot)"
mv "$T/app/ap.keep" "$T/app/system/bin/app_process"
kill $HOLDER; wait $HOLDER 2>/dev/null || true
check "reboot: a lock whose holder was killed: restarts" 0 "$(code app reboot)"
"$SLEEP" 60 & HOLDER=$!
echo $HOLDER > "$IL/pid"
check "reboot: a lock whose pid is another process now: restarts" 0 "$(code app reboot)"
kill $HOLDER; wait $HOLDER 2>/dev/null || true
for p in '' '../../x' 0 99999999999999999999; do
    printf '%s\n' "$p" > "$IL/pid"
    check "reboot: a lock with [$p] for a pid: restarts" 0 "$(code app reboot)"
done
rm "$IL/pid"
check "reboot: a lock with no pid (cut off right after it was taken): restarts" 0 "$(code app reboot)"
rmdir "$IL"
# one that takes the lock while the gear is being read (the answer can take seconds): refused too
sh -c "$SLEEP 60; :" x-install.sh & HOLDER=$!
echo "lock $HOLDER 1" > "$T/gear"
check "reboot: an install that starts during the gear's reading, refused" 77 "$(code app reboot)"
check "... (it did start then)" "$HOLDER" "$(cat "$IL/pid" 2>/dev/null)"
rm -rf "$IL"; echo "lock $HOLDER 42" > "$T/gear"
check "... with no reading and --gear-unknown-ok too" 77 "$(code app reboot --gear-unknown-ok)"
kill $HOLDER; wait $HOLDER 2>/dev/null || true
rm -rf "$IL"; echo 1 > "$T/gear"
check "... and once it's gone: restarts" 0 "$(code app reboot)"
# never when the next start would run no zygote (#397): lib.sh's zygote_lost, in hmgapid
Z=$T/app/system
zy() {   # zy <app_process> [.real] [nemesis] [/data stock]: a fresh /system/bin
    rm -rf "$Z" "$T/app/root/stock/system"; mkdir -p "$Z/bin" "$Z/xbin"
    printf "$1" > "$Z/bin/app_process"
    [ -n "$2" ] && printf "$2" > "$Z/bin/app_process.real"
    [ -n "$3" ] && : > "$Z/xbin/nemesis"
    [ -n "$4" ] && { mkdir -p "$T/app/root/stock/system/bin"; printf "$4" > "$T/app/root/stock/system/bin/app_process"; }
    return 0
}
W1="$EH"' wrapper runs app_process.hmgapi-stock'
W2="$EH"' wrapper runs app_process.hmgapi-stock, else /data/hmgapi/stock/system/bin/app_process'
LP='#!/system/bin/sh\n# NEMESIS LivePatch v1\nexec app_process.real "$@"\n'
zy "$W1"; printf "$EH"'stock' > "$Z/bin/app_process.hmgapi-stock"
check "reboot: our wrapper with its stock copy restarts" "0 restarting" "$(set +e; o=$(run app reboot); echo "$? $o")"
zy "$W1"
check "reboot: our wrapper with no stock copy refused (#397)" 78 "$(code app reboot)"
check "... with --gear-unknown-ok too" 78 "$(code app reboot --gear-unknown-ok)"
o=$(run app reboot || true)
has "... says why" "/system/bin/app_process is HMG-API's wrapper with no stock app_process it can run" "$o"
has "... and not to restart" "Don't restart the head unit: ask for help at github.com/Open-HMG/HMG-API first." "$o"
check "... before the gear: refused out of P as 78 too" 78 "$(echo 0 > "$T/gear"; code app reboot; echo 1 > "$T/gear")"
zy "$W1" "" "" "$EH"'stock'
check "reboot: 1.x wrapper (no /data fallback) with only /data's copy refused" 78 "$(code app reboot)"
zy "$W2" "" "" "$EH"'stock'
check "reboot: 2.0 wrapper with /data's stock copy restarts" 0 "$(code app reboot)"
zy "$W2" "" "" "$W1"
check "reboot: 2.0 wrapper whose /data copy is a wrapper refused" 78 "$(code app reboot)"
zy ''
check "reboot: empty app_process refused" 78 "$(code app reboot)"
has "... says it isn't a binary" "/system/bin/app_process isn't a binary" "$(run app reboot)"
rm -f "$Z/bin/app_process"
check "reboot: no app_process refused" 78 "$(code app reboot)"
zy "$LP" "$EH"'stock'
check "reboot: LivePatch's script over a stock .real restarts" 0 "$(code app reboot)"
zy "$LP" "$W1"
check "reboot: LivePatch's script over our wrapper with no stock copy refused" 78 "$(code app reboot)"
has "... names .real" "/system/bin/app_process.real is HMG-API's wrapper" "$(run app reboot)"
zy "$LP"
check "reboot: LivePatch's script with no .real refused" 78 "$(code app reboot)"
zy "$EH"'stock' "$W1" nemesis
check "reboot: NEMESIS there, stock app_process, .real our wrapper with no stock copy refused" 78 "$(code app reboot)"
zy "$EH"'stock' "$W1"
check "reboot: NEMESIS gone, a leftover .real isn't run: restarts" 0 "$(code app reboot)"
zy "$EH$(printf '%4010s' '')app_process.hmgapi-stock"
check "reboot: the wrapper's name found across two reads" 78 "$(code app reboot)"
# a binary counts only in one piece (Isaac on #602): an ARM ELF32 header, its program headers and
# loaded segments inside the file. patch <file> <printf bytes> <offset>: those bytes over the file's
patch() { printf "$2" | dd of="$1" bs=1 seek="$3" conv=notrunc 2>/dev/null; }
zy '\177ELFstock'
check "reboot: an app_process cut off after its first bytes refused" 78 "$(code app reboot)"
has "... says it isn't a binary" "/system/bin/app_process isn't a binary" "$(run app reboot)"
zy "$W1"; printf '\177ELF' > "$Z/bin/app_process.hmgapi-stock"
check "reboot: our wrapper whose stock copy was cut off refused" 78 "$(code app reboot)"
zy "$W1"; printf "$EH" | dd bs=52 count=1 2>/dev/null > "$Z/bin/app_process.hmgapi-stock"
check "reboot: ... a stock copy whose program headers are past its end refused" 78 "$(code app reboot)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\000\004' 68
check "reboot: a loaded segment past the file's end refused" 78 "$(code app reboot)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\003' 18
check "reboot: not an ARM binary refused" 78 "$(code app reboot)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\003' 16
check "reboot: a shared object (ET_DYN) restarts" 0 "$(code app reboot)"
zy "$EH"'stock'
printf 'demo charge_door\n' > "$T/mod/root/state/commands.txt"
check "vehicle-do: a declared command passed on with the mod" "ok do demo charge_door open" "$(run mod vehicle-do charge_door open)"
check "vehicle-do: undeclared refused" 13 "$(code mod vehicle-do wheel_heat on)"
check "vehicle-do: root as the owner" "ok do - wheel_heat on" "$(run root vehicle-do wheel_heat on)"
check "vehicle-do: odd arguments refused" 2 "$(code root vehicle-do wheel_heat 'on;reboot')"
check "micom-watch: off by default" off "$(run root micom-watch)"
check "micom-watch: categories by hex id" "88 c2" "$(run root micom-watch 88 0xc2 | sed 's/0x//')"
check "... saved for the vehicle service" "88 0xc2" "$(cat "$T/root/root/state/micom-watch.txt")"
check "micom-watch: odd ids refused" 2 "$(code root micom-watch hev)"
check "micom-watch: telematics never" 13 "$(code root micom-watch 88 c5)"
check "micom-watch: a mod's app can't" 13 "$(code mod micom-watch all)"
check "micom-watch: off" no "$(run root micom-watch off >/dev/null; [ -f "$T/root/root/state/micom-watch.txt" ] && echo yes || echo no)"
mkdir -p "$T/root/root/logs/hmgapi"; echo "123 88 8c1b 0102" > "$T/root/root/logs/hmgapi/micom.log"
check "micom-log: the recording" "123 88 8c1b 0102" "$(run root micom-log)"
check "allow: off by default" off "$(run root allow startup_notice)"
check "allow: the owner turns it on" on "$(run root allow startup_notice on)"
check "... saved for the vehicle service" yes "$([ -f "$T/root/root/settings/allow/startup_notice" ] && echo yes || echo no)"
check "allow: a mod's app can't" 13 "$(code mod allow startup_notice on)"
check "allow: only known switches" 2 "$(code root allow everything on)"
check "allow: block_ambient_light off by default" off "$(run root allow block_ambient_light)"
check "allow: block_ambient_light on" on "$(run root allow block_ambient_light on)"
run root allow block_ambient_light off >/dev/null
# home_wifi: its keeper starts and stops by the published state, and with the base state in there's nothing to
# apply, so the switch publishes it, both ways
pubs() { grep -c publish-state "$T/root/engine.log" 2>/dev/null || true; }
sleep 2; p0=$(pubs)   # (the switches above published too, in the background)
WCL=$T/root/system/etc/permissions/android.hardware.wifi.xml; mkdir -p "${WCL%/*}"; : > "$WCL"
check "allow: home_wifi on, the car's Wi-Fi client in (base state)" on "$(run root allow home_wifi on)"
waitfor '[ "$(pubs)" -gt "$p0" ]' || true
check "... publishes the live state: its keeper starts" yes "$([ "$(pubs)" -gt "$p0" ] && echo yes || echo no)"
p0=$(pubs)
check "allow: home_wifi read: publishes nothing" "on $p0" "$(run root allow home_wifi) $(pubs)"
check "allow: home_wifi off" off "$(run root allow home_wifi off)"
waitfor '[ "$(pubs)" -gt "$p0" ]' || true
check "... publishes it too: its keeper stops" yes "$([ "$(pubs)" -gt "$p0" ] && echo yes || echo no)"
rm -f "$WCL"
has "allow: home_wifi on, the client not in (base state off): apply and restart, said" "then restart the head unit" "$(run root allow home_wifi on)"
run root allow home_wifi off >/dev/null
JAVA=$(command -v java)
mkdir -p "$T/engcp" "$T/app/data"
javac --release 8 -Xlint:-options -nowarn -d "$T/engcp" ../runtime/java/hmgapi/engine/*.java
ln -s "$T/app/root" "$T/app/data/hmgapi"
cat > "$T/app/app_process" <<EOF
#!/bin/sh
echo "\$*" >> "$T/app/engine.log"
if [ "\$3" = "publish-state" ]; then
    export HMGAPI_ROOT="$T/app" HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1
    exec "$JAVA" -cp "$T/engcp" "\$2" "\$3"
fi
echo "app_process \$* CLASSPATH=\$CLASSPATH ROOT=\$ANDROID_ROOT KEEP=\$KEEPME PRELOAD=\${LD_PRELOAD:-none}"
EOF
chmod +x "$T/app/app_process"
ble_state() { python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['ble'])" "$T/app/root/public/state.json" 2>/dev/null; }
check "allow: ble off by default" off "$(run root allow ble)"
check "allow: the HMG-API app turns ble on" on "$(run app allow ble on)"
check "... saved in settings/allow/ble" yes "$([ -f "$T/app/root/settings/allow/ble" ] && echo yes || echo no)"
waitfor '[ "$(ble_state)" = "True" ]' || true
check "... and publishes ble: true in public/state.json" True "$(ble_state)"
check "allow: a mod's app can't turn ble on" 13 "$(code mod allow ble on)"
check "allow: ble off again" no "$(run app allow ble off >/dev/null; [ -f "$T/app/root/settings/allow/ble" ] && echo yes || echo no)"
waitfor '[ "$(ble_state)" = "False" ]' || true
check "... and publishes ble: false in public/state.json" False "$(ble_state)"
check "allow: no_base_state off by default (base state on)" off "$(run root allow no_base_state)"
check "allow: the owner turns the base state off" yes "$(run root allow no_base_state on >/dev/null; [ -f "$T/root/root/settings/allow/no_base_state" ] && echo yes || echo no)"
check "allow: and back on" no "$(run root allow no_base_state off >/dev/null; [ -f "$T/root/root/settings/allow/no_base_state" ] && echo yes || echo no)"
check "allow: off again" no "$(run root allow startup_notice off >/dev/null; [ -f "$T/root/root/settings/allow/startup_notice" ] && echo yes || echo no)"
# wifi_ap2: ap2 mode now, over the unit's default (state/ap2.default); off and on are a pair of files
AA=$T/root/root/settings/allow; DF=$T/root/root/state/ap2.default; mkdir -p "${DF%/*}"; rm -f "$AA/wifi_ap2" "$AA/no_wifi_ap2"
check "ap2 default: none written: off (other head units, an unreadable platform)" off "$(run root ap2 default)"
check "allow wifi_ap2: none written, no switch: off" off "$(run root allow wifi_ap2)"
echo on > "$DF"; W2=$T/root/root/wifi; JW=$W2/joined ST=$W2/ap2/start LT=$W2/ap2/late BI=/proc/sys/kernel/random/boot_id; mkdir -p "$W2/ap2"; rm -f "$JW"
# what it waits for (ap2 waiting), with the owner's option (ap2_after_wifi) and the keeper's marks; its own switch reads on meanwhile
ap2now() { echo "$(run root ap2 default) $(run root ap2 waiting) $(run root allow wifi_ap2)"; }
said() { run root allow ap2_after_wifi "$1" | paste -sd'|' -; }
check "ap2: default on, nothing touched: right away" "on no on|off" "$(ap2now)|$(run root allow ap2_after_wifi)"
has "ap2_after_wifi on, before the keeper has run in this boot: waits at once" "on|the second hotspot waits until home Wi-Fi has connected once" "$(said on)"
check "... reads on" on "$(run root allow ap2_after_wifi)"
check "... no home Wi-Fi joined yet" "on after-wifi on" "$(ap2now)"
echo no > "$JW"; check "... the keeper says not yet" "on after-wifi on" "$(ap2now)"
echo "$(cat $BI) wait" > "$ST"; check "... its choice for this boot" "on after-wifi on" "$(ap2now)"
cat $BI > "$JW"; check "... joined in this boot: after the restart" "on after-restart on" "$(ap2now)"
echo earlier-boot > "$JW"; check "... in an earlier one: no more" "on no on" "$(ap2now)"
echo before > "$JW"; check "... or before this was kept" "on no on" "$(ap2now)"
echo no > "$JW"; check "... turned off while it waits: after the restart, said" "off|the second hotspot starts with the next restart|on after-restart on" "$(said off)|$(ap2now)"
check "... the second hotspot turned off: nothing's waited for" "on no off" "$(run root allow wifi_ap2 off >/dev/null; ap2now)"
has "... and on again: said" "it starts with the next restart" "$(run root allow wifi_ap2 on)"
echo "$(cat $BI) now" > "$ST"; check "it runs in this boot, the option on: from the next restart" "on|from the next restart, the second hotspot waits until home Wi-Fi has connected once|on no on" "$(said on)|$(ap2now)"
check "... off again: as it was" "off|the second hotspot starts right away" "$(said off)"
echo 2 > "$W2/ap2/gen"; has "a second hotspot started here before: nothing to wait for, said" "nothing to wait for" "$(said on)"
rm -f "$ST"; check "... in the next boot either" "on no on" "$(ap2now)"
rm -f "$W2/ap2/gen"; echo "earlier-boot now" > "$ST"; check "an earlier boot's choice doesn't count" "on after-wifi on" "$(ap2now)"
echo earlier-boot > "$JW"; has "home Wi-Fi connected before: nothing to wait for either" "nothing to wait for" "$(said on)"
run root allow wifi_ap2 off >/dev/null; check "... with the second hotspot off: it changes nothing, said" "on|nothing to wait for: the second hotspot or home Wi-Fi has already been in use on this head unit, so this changes nothing (the second hotspot is off)" "$(said on)"
echo no > "$JW"; for v in on off; do check "the second hotspot switched off, the option $v: it counts later, no restart named" "$v|saved: it counts once the second hotspot is on" "$(said $v)"; done
echo off > "$DF"; rm -f "$AA/no_wifi_ap2" "$ST"
for v in on off; do check "... off by default (not tcc803x), the option $v: the same" "$v|saved: it counts once the second hotspot is on" "$(said $v)"; done
echo on > "$DF"; echo "earlier-boot now" > "$ST"
cat $BI > "$LT"; check "the keeper only first started this boot: after the restart" "on after-restart on" "$(ap2now)"
has "... said when it's turned on" "starts with the next restart" "$(run root allow wifi_ap2 on)"
run root allow ap2_after_wifi on >/dev/null; check "... with the option on: after home Wi-Fi" "on after-wifi on" "$(ap2now)"
run root allow ap2_after_wifi off >/dev/null; echo earlier-boot > "$LT"; check "... an earlier boot's mark: no more" "on no on" "$(ap2now)"
rm -rf "$W2" "$AA/wifi_ap2"
check "allow: a mod's app can't set the option" 13 "$(code mod allow ap2_after_wifi on)"
check "ap2 default: on (tcc803x)" on "$(run root ap2 default)"
mkdir -p "$T/app/root/state"; cp "$DF" "$T/app/root/state/ap2.default"
check "... the app may read it (its switch), and what it waits for" "on no" "$(run app ap2 default) $(run app ap2 waiting)"
check "allow wifi_ap2: default on, no switch: on" on "$(run root allow wifi_ap2)"
check "... off: the off file, no on file" "off yes no" "$(run root allow wifi_ap2 off) $([ -f "$AA/no_wifi_ap2" ] && echo yes || echo no) $([ -f "$AA/wifi_ap2" ] && echo yes || echo no)"
check "... reads off" off "$(run root allow wifi_ap2)"
check "... on again: the on file, the off one gone; no warning on tcc803x" "on no yes" "$(run root allow wifi_ap2 on | paste -sd'|' -) $([ -f "$AA/no_wifi_ap2" ] && echo yes || echo no) $([ -f "$AA/wifi_ap2" ] && echo yes || echo no)"
echo off > "$DF"; rm -f "$AA/wifi_ap2"
check "default off: off" off "$(run root allow wifi_ap2)"
out=$(run root allow wifi_ap2 on)
has "... on: with the warning (not yet tested there)" "warning: not yet tested on this head unit type. If the second hotspot can't start, the car's own hotspot is used until the next restart." "$out"
check "... on (no refusal: the owner's override)" "on yes" "$(run root allow wifi_ap2) $([ -f "$AA/wifi_ap2" ] && echo yes || echo no)"
echo off > "$T/app/root/state/ap2.default"
check "... the app's switch (confirmed): on, exit 0" "0 yes" "$(code app allow wifi_ap2 on) $([ -f "$T/app/root/settings/allow/wifi_ap2" ] && echo yes || echo no)"
rm -f "$T/app/root/state/ap2.default" "$T/app/root/settings/allow/wifi_ap2"
check "... off: straight back" off "$(run root allow wifi_ap2 off >/dev/null; run root allow wifi_ap2)"
echo none > "$DF"
check "no Wi-Fi: ap2 default none (no switch in the app)" none "$(run root ap2 default)"
check "... nothing waited for" no "$(run root ap2 waiting)"
check "... on refused" 1 "$(code root allow wifi_ap2 on)"
rm -f "$DF" "$AA/wifi_ap2" "$AA/no_wifi_ap2"
check "park-rule: door by default" door "$(run root park-rule)"
check "park-rule: closed" closed "$(run root park-rule closed)"
check "... saved for the vehicle service" closed "$(cat "$T/root/root/settings/park_rule")"
check "park-rule: seconds" 60 "$(run root park-rule 60)"
check "park-rule: too short refused" 2 "$(code root park-rule 5)"
check "park-rule: too long refused" 2 "$(code root park-rule 3600)"
check "park-rule: odd refused" 2 "$(code root park-rule 'door;reboot')"
check "... the rule kept" 60 "$(run root park-rule)"
check "park-rule: a mod's app can't" 13 "$(code mod park-rule closed)"
check "park-rule: the HMG-API app can" closed "$(run app park-rule closed)"
check "park-rule: back to door" door "$(run root park-rule door)"
kill $VP 2>/dev/null || true; wait $VP 2>/dev/null || true
check "vehicle: nothing reached the service for refused asks (5, and the 18 restarts' gear: none for a restart refused as 78)" 23 "$(wc -l < "$T/vehicle.req" | tr -d ' ')"

: > "$T/mod/root/state/apps.txt"
check "mod turned off: its app is anyone again" 13 "$(code mod whoami)"

# --- robustness
python3 - "hmgapid-test-root-$$" <<'PY' && echo "ok    oversized request dropped" || { echo "FAIL  oversized request"; exit 1; }
import socket, struct, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.connect("\0" + sys.argv[1])
s.sendall(b"LFD1" + struct.pack("<I", 1) + struct.pack("<I", 10_000_000))
s.settimeout(5)
assert s.recv(10) == b""
PY
python3 - "hmgapid-test-root-$$" <<'PY' && echo "ok    bad magic dropped" || { echo "FAIL  bad magic"; exit 1; }
import socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.connect("\0" + sys.argv[1])
s.sendall(b"NEM\x01")
s.settimeout(5)
assert s.recv(10) == b""
PY
check "still answers after bad clients" "ok" "$(run root ping)"

# --- boot: the boot hook's line returns at once (NEMESIS's start comes after it); detached, it
# starts the daemon if none runs and runs boot.sh, once per boot (BOOTMARK): a second trigger
# (NEMESIS's service) stops there. On the car the zygote wrapper has usually started the daemon
# already, so boot.sh must run then too.
build boot "$ME" ""
B=$T/boot
printf 'echo ran >> "%s/ran"
echo "boot output"
%s 3
echo done >> "%s/ran"
' "$B" "$SLEEP" "$B" > "$B/root/boot.sh"
LD_PRELOAD= "$B/hmgapid" daemon >/dev/null   # the zygote wrapper's start
t0=$(date +%s)
out=$("$B/hmgapid" boot 2>&1)   # $(...) waits for every holder of its pipe: the detached child may hold none
check "boot returns at once, saying nothing" "yes|" "$([ $(( $(date +%s) - t0 )) -lt 2 ] && echo yes || echo no)|$out"
waitfor '[ "$(run boot ping)" = ok ]' || true
check "... the daemon runs" "ok" "$(run boot ping)"
waitfor '[ -f "$B/ran" ]' || true
check "... and it ran boot.sh, though the daemon was already up (the zygote started it)" "ran" "$(cat "$B/ran" 2>/dev/null)"
check "... its output in boot.log" "boot output" "$(cat "$B/root/boot.log" 2>/dev/null)"
t0=$(date +%s)
out=$("$B/hmgapid" boot 2>&1)
check "a second boot returns at once too" "yes|" "$([ $(( $(date +%s) - t0 )) -lt 2 ] && echo yes || echo no)|$out"
waitfor 'grep -q done "$B/ran"' || true
check "... and doesn't run boot.sh again" "ran done" "$(cat "$B/ran" | tr '\n' ' ' | sed 's/ $//')"
has "... boot.sh logged in hmgapid.log" "boot: running boot.sh" "$(cat "$B/root/hmgapid.log")"
check "boot takes no arguments" "2" "$(code boot boot extra)"
# no daemon yet (the zygote wrapper didn't start one): boot starts it, and runs boot.sh
build boot2 "$ME" ""
B=$T/boot2
printf 'echo ran >> "%s/ran"\n' "$B" > "$B/root/boot.sh"
"$B/hmgapid" boot >/dev/null 2>&1
waitfor '[ "$(run boot2 ping)" = ok ] && [ -f "$B/ran" ]' || true
check "boot with no daemon: starts it and runs boot.sh" "ok ran" "$(run boot2 ping) $(cat "$B/ran" 2>/dev/null)"

# lib.sh's zygote_lost (the installers', the sticks') on the same trees as hmgapid's: the same
# answer and the same reason (AwsomeFox and zpoon on #602). Here, at the end: hmgapid's answer
# for a unit that would start is the gear's (75/76), nothing a check above counts.
LIB=$PWD/../../install/common/lib.sh
PR=$T/parity
par() {   # par <name>: both answers on the tree zy (and what followed it) left
    rm -rf "$PR"; mkdir -p "$PR/data/hmgapi"; cp -R "$Z" "$PR/system"
    [ -d "$T/app/root/stock" ] && cp -R "$T/app/root/stock" "$PR/data/hmgapi/"
    a=$(env ROOT="$PR" sh -c ". \"$LIB\"; zygote_lost" 2>/dev/null) || a=ok
    b=$(run app reboot || true)
    case "$b" in
        "not restarting: Android may not start again as the head unit is now ("*)
            b=${b#*is now (}; b=${b%"). Don't restart the head unit"*} ;;
        *) b=ok ;;
    esac
    check "lib.sh's zygote_lost agrees: $1" "$a" "$b"
}
zy "$EH"'stock';                                                          par "stock app_process"
zy "$W1"; printf "$EH"'stock' > "$Z/bin/app_process.hmgapi-stock";        par "our wrapper with its stock copy"
zy "$W1";                                                                   par "our wrapper with no stock copy (#397)"
zy "$W1" "" "" "$EH"'stock';                                              par "1.x wrapper with only /data's copy"
zy "$W2" "" "" "$EH"'stock';                                              par "2.0 wrapper with /data's stock copy"
zy "$W2" "" "" "$W1";                                                       par "2.0 wrapper whose /data copy is a wrapper"
zy "$W1"; printf "$W1" > "$Z/bin/app_process.hmgapi-stock";                 par "a wrapper whose stock copy is a wrapper (#400)"
zy "$W1"; printf "$LP" > "$Z/bin/app_process.hmgapi-stock";                 par "a wrapper whose stock copy is LivePatch's script"
zy '';                                                                      par "empty app_process"
zy ''; rm -f "$Z/bin/app_process";                                          par "no app_process"
zy "$LP" "$EH"'stock';                                                    par "LivePatch's script over a stock .real"
zy "$LP" "$W1";                                                             par "LivePatch's script over our wrapper with no stock copy"
zy "$LP";                                                                   par "LivePatch's script with no .real"
zy "$EH"'stock' "$W1" nemesis;                                            par "NEMESIS, stock app_process, .real our wrapper with no stock copy"
zy "$W1" "$W1" nemesis; printf "$EH"'stock' > "$Z/bin/app_process.hmgapi-stock"; par "NEMESIS, both our wrapper, a stock copy"
zy "$EH"'stock' "$W1";                                                    par "NEMESIS gone, a leftover .real"
zy "$EH"'stock' "$W1"; mkdir -p "$Z/app"; : > "$Z/app/NEMESIS.apk";        par "NEMESIS's app only, .real our wrapper with no stock copy"
zy "$EH$(printf '%4010s' '')app_process.hmgapi-stock";                par "the wrapper's name across two reads"
zy '\177ELFstock';                                                          par "only the first bytes of a binary (a write cut off)"
zy "$W1"; printf '\177ELF' > "$Z/bin/app_process.hmgapi-stock";            par "our wrapper whose stock copy was cut off"
zy "$W1"; printf "$EH" | dd bs=52 count=1 2>/dev/null > "$Z/bin/app_process.hmgapi-stock"; par "a stock copy whose program headers are past its end"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\000\004' 68;               par "a loaded segment past the file's end"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\003' 18;                    par "not ARM (e_machine 3)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\002' 4;                     par "64-bit (ELFCLASS64)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\002' 5;                     par "big-endian"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\001' 16;                    par "a relocatable object (ET_REL)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\003' 16;                    par "a shared object (ET_DYN)"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\006' 52;                    par "no loaded segment"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\002' 44;                    par "a second program header past the end"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\000' 44;                    par "no program headers"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\001' 31;                    par "program headers 16 MiB in"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\000\000' 68;               par "a loaded segment with no bytes in the file"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\131' 68;                    par "a loaded segment ending on the file's last byte"
zy "$EH"'stock'; patch "$Z/bin/app_process" '\132' 68;                    par "... one past it"
zy "$EH"'stock'
exit $fail
