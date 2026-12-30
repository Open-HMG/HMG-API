#!/bin/sh
# Off-car test of the engine's lines in HMG-API's log (EngineLog; on the unit logcat's HMG-API tag,
# here the file HMGAPI_TEST_LOG names): an engine error says where (the whole trace stays in
# state/engine-error.txt), a failed op its exit code, neither what the command was given or printed
# (no exception's message that quotes a value, no path of a file it couldn't open); every line one
# line, of limited length; plan's 3 (a problem) as info. The installers' FAIL and warning lines
# (install/common/lib.sh log) go there too, their first line only, other lines and what a command
# printed (log_text) don't, and install.sh and uninstall.sh never put a command's output in them.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root
D=$R/data/hmgapi
L=$T/hmgapi.log
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
eng() { : > "$L"; set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_TEST_LOG=$L java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }

mkdir -p "$D/settings" "$D/mods"

# ---- an op that works: nothing
eng status
check "status: works" 0 $rc
check "... nothing in HMG-API's log" "" "$(cat "$L")"

# ---- an engine error (here an hmgapi.json that isn't JSON): where, not the message
printf '{"car": {"name": "my-secret-value"' > "$D/settings/hmgapi.json"
eng status
check "engine error: exit 1" 1 $rc
has "... the owner sees it" "engine error:" "$out"
has "... in HMG-API's log as an error, with where" "E/HMG-API: engine status: " "$(cat "$L")"
has "... the first frame" " at hmgapi.engine." "$(cat "$L")"
has "... and where the whole trace is" "state/engine-error.txt" "$(cat "$L")"
has "... its exit code" "W/HMG-API: engine status -> 1" "$(cat "$L")"
hasnt "... never what it read" "my-secret-value" "$(cat "$L")"
has "... the whole trace kept" "engine status" "$(cat "$D/state/engine-error.txt")"
rm "$D/settings/hmgapi.json"
# an exception whose message quotes the value (Long.parseLong: For input string: "..."): not logged
: > "$L"; set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_LOCK_WAIT=my-secret-wait HMGAPI_TEST_LOG=$L java -cp "$CP" hmgapi.engine.Engine plan 2>&1); set -e
has "an error whose message quotes a value: the owner sees it" "my-secret-wait" "$out"
has "... HMG-API's log has the error" "E/HMG-API: engine plan: java.lang.NumberFormatException at " "$(cat "$L")"
hasnt "... never the value" "my-secret-wait" "$(cat "$L")"
: > "$L"

# ---- a zip that can't be read (not missing): its path is what the command was given, folders included
mkdir -p "$T/owner-folder"; echo x > "$T/owner-folder/my-mod.zip"; chmod 000 "$T/owner-folder/my-mod.zip"
if [ -r "$T/owner-folder/my-mod.zip" ]; then
    echo "ok    an unreadable zip: skipped (root reads it anyway)"
else
    eng install "$T/owner-folder/my-mod.zip"
    has "an unreadable zip: the error in HMG-API's log" "E/HMG-API: engine install: java.io.FileNotFoundException at hmgapi.engine." "$(cat "$L")"
    hasnt "... not its path" "owner-folder" "$(cat "$L")"
fi
chmod 644 "$T/owner-folder/my-mod.zip"

# ---- plan's 3 (a mod has a problem) is its answer, asked at every refresh: info, not a warning
mkdir -p "$D/mods/broken"; echo '{"id": "notbroken", "version": "1.0.0"}' > "$D/mods/broken/mod.json"; echo '{"changes": []}' > "$D/mods/broken/patches.json"
eng plan
check "plan with a problem: 3" 3 $rc
has "... in HMG-API's log as info" "I/HMG-API: engine plan -> 3" "$(cat "$L")"
hasnt "... not as a warning" "W/HMG-API" "$(cat "$L")"
eng apply
has "an apply with a problem: a warning" "W/HMG-API: engine apply -> 3" "$(cat "$L")"
rm -r "$D/mods/broken"

# ---- a refused op: its code, never its arguments or output
eng install /nonexistent/my-secret-arg.zip
[ $rc != 0 ] && echo "ok    install of a missing zip: refused" || { echo "FAIL  install of a missing zip: exit 0"; fail=1; }
has "... in HMG-API's log: the op and its code" "W/HMG-API: engine install -> $rc" "$(cat "$L")"
hasnt "... not its argument" "my-secret-arg" "$(cat "$L")"
eng not-an-op
has "an unknown op that is a name: by its name" "W/HMG-API: engine not-an-op -> " "$(cat "$L")"
eng 'Secret Words'
has "... a name that isn't one: ?" "W/HMG-API: engine ? -> " "$(cat "$L")"
hasnt "... not the words" "Secret" "$(cat "$L")"

# ---- what HMG-API did, not only what went wrong: the op and ids or switches, never values or paths
eng apply
check "an apply with nothing to change: works" 0 $rc
has "... says so, as info" "I/HMG-API: engine apply: nothing to change" "$(cat "$L")"
# one that adds a file, a trial of another, that trial undone, and the way back: what each did to /system
mkdir -p "$D/mods/f/files" "$R/system/etc"
printf '{"id": "f", "version": "1.0.0"}\n' > "$D/mods/f/mod.json"
printf '{"changes": [{"type": "add", "path": "/system/etc/x.txt", "src": "files/x.txt", "mode": "644", "stock": "absent"}]}\n' > "$D/mods/f/patches.json"
echo one > "$D/mods/f/files/x.txt"
eng apply --gear-unknown-ok
check "an apply that adds a file: works" "0 one" "$rc $(cat "$R/system/etc/x.txt")"
has "... says /system changed" "I/HMG-API: engine apply: done, /system files changed" "$(cat "$L")"
eng keep
check "keep with no trial: nothing" "0|" "$rc|$(cat "$L")"
echo two > "$D/mods/f/files/x.txt"
eng apply --trial --gear-unknown-ok
has "a trial of an update to it: the same" "I/HMG-API: engine apply --trial: done, /system files changed" "$(cat "$L")"
eng recover
check "... undone: the file is back" "0 one" "$rc $(cat "$R/system/etc/x.txt")"
has "... and said" "I/HMG-API: engine recover: trial undone, what it changed put back" "$(cat "$L")"
eng recover
check "... nothing to recover: nothing" "0|" "$rc|$(cat "$L")"
# a trial whose file can't go back (its saved copy gone): a warning, not "put back"
echo three > "$D/mods/f/files/x.txt"
eng apply --trial --gear-unknown-ok
rm -f "$D/state/prev/_system_etc_x.txt"
eng recover
check "a trial's file that can't be put back: stays" "0 three" "$rc $(cat "$R/system/etc/x.txt")"
check "... and said, as a warning" "W/HMG-API: engine recover: trial dropped, but 1 file(s) couldn't be put back" "$(grep 'engine recover' "$L")"
eng apply --force --gear-unknown-ok
eng restore --gear-unknown-ok
has "back to stock: says so" "I/HMG-API: engine restore: done, /system files changed" "$(cat "$L")"
rm -rf "$D/mods/f"
eng audio-effects status
hasnt "a command asked for its status: nothing done" ": done" "$(cat "$L")"
mkdir -p "$D/mods/m"
printf '{"id": "m", "version": "1.0.0"}\n' > "$D/mods/m/mod.json"
printf '{"schema": 2, "settings": [{"key": "srv", "type": "text", "default": "", "scope": "global", "applies": "live", "ui": false}]}\n' > "$D/mods/m/settings.json"
eng setting set m srv my-secret-setting
check "a setting set: works" 0 $rc
check "... which one, never its value" "I/HMG-API: setting m srv changed" "$(cat "$L")"
eng setting reset m srv
check "... and back to its default" "I/HMG-API: setting m srv back to its default" "$(cat "$L")"
eng setting get m srv
check "... a read: nothing" "" "$(cat "$L")"
eng boot-guard
check "a command that only shows (bare boot-guard): nothing" "0|" "$rc|$(cat "$L")"
eng boot-guard reset
check "... and when it changes something: the op and its switch" "0|I/HMG-API: engine boot-guard reset: done" "$rc|$(cat "$L")"
mkdir -p "$D/settings"; printf '{"srv": "my-secret-setting"}' > "$D/settings/.m.json.in"   # what hmgapid setting-set leaves
eng settings-store m
check "the app's settings saved: the mod only" "0|I/HMG-API: settings saved: m" "$rc|$(cat "$L")"
eng remove m
check "a mod removed: says which" "0|I/HMG-API: removed m" "$rc|$(grep -v 'engine ' "$L")"
eng safe on
has "safe mode on: said" "I/HMG-API: safe mode on" "$(cat "$L")"
eng safe on
check "... not again when it already was" "" "$(grep 'safe mode' "$L" || true)"
eng safe off
has "... and off" "I/HMG-API: safe mode off" "$(cat "$L")"
check "nothing it was given in any of them" "" "$(grep -r my-secret "$L" || true)"

# ---- the installers: FAIL and warning lines to HMG-API's log (the unit's /system/bin/log), others not
mkdir -p "$R/system/bin"
printf '#!/bin/sh\necho "$*" >> %s\n' "$T/logcat.txt" > "$R/system/bin/log"; chmod +x "$R/system/bin/log"
env ROOT="$R" LOG="$T/install.log" sh -c ". install/common/lib.sh; log 'step one'; log 'warning: a thing'; log 'WARNING: a big thing'; log 'FAIL: it broke'" > /dev/null
check "installer: every line in install.log" 4 "$(grep -c . "$T/install.log")"
check "... FAIL and warnings to HMG-API's log" "-t HMG-API -p w installer: warning: a thing|-t HMG-API -p w installer: WARNING: a big thing|-t HMG-API -p w installer: FAIL: it broke" \
    "$(paste -sd'|' "$T/logcat.txt")"
rm "$R/system/bin/log"
set +e; env ROOT="$R" LOG="$T/install.log" sh -c "set -e; . install/common/lib.sh; log 'FAIL: no log command'; echo went on" > "$T/o" 2>&1; r=$?; set -e
check "... no log command (off the unit): goes on, nothing on stderr" "0|FAIL: no log command|went on" "$r|$(paste -sd'|' "$T/o")"
# a message of several lines (an engine answer after a warning): its first line only, all of it in install.log
printf '#!/bin/sh\necho "$*" >> %s\n' "$T/logcat.txt" > "$R/system/bin/log"; chmod +x "$R/system/bin/log"; : > "$T/logcat.txt"; : > "$T/install.log"
env ROOT="$R" LOG="$T/install.log" sh -c '. install/common/lib.sh; log "WARNING: a mod: overrides.ignore_system is set
setting  persist.my.key = my-secret-setting [mod]"; log_text "FAIL: engine output
setting  persist.my.key = my-secret-setting [mod]"' > /dev/null 2>&1 || :
check "a warning of several lines: its first line to HMG-API's log" "-t HMG-API -p w installer: WARNING: a mod: overrides.ignore_system is set" "$(cat "$T/logcat.txt")"
hasnt "... never the value on a later line" "my-secret-setting" "$(cat "$T/logcat.txt")"
check "... all of both in install.log" 4 "$(grep -c . "$T/install.log")"
rm "$R/system/bin/log"
# install.sh and uninstall.sh: a command's output ($r: the engine's, pm's) only through log_text, never
# in a FAIL or warning line (engine apply's WARNING printed all of it, with its setting lines; firmware-reset's FAIL too)
bad=$(grep -nE 'log "(FAIL|WARNING|warning)[^"]*\$r\b|fail "[^"]*\$r\b|^[^#]*\blog "\$r"' install/common/install.sh install/common/uninstall.sh || true)
check "installers: no command output in a logged line" "" "$bad"

# ---- a process that can't start at all: Android 4.4's message quotes the whole command
mkdir -p "$T/src/hmgapi/engine"
cat > "$T/src/hmgapi/engine/ExecFail.java" <<'J'
package hmgapi.engine;
public class ExecFail {
    public static void main(String[] a) throws Exception {
        java.io.IOException w = new java.io.IOException("Error running exec(). Command: [/system/bin/settings, put, global, wifi_ssid, my-secret-value] Working Directory: null Environment: null");
        w.initCause(new java.io.IOException("Too many open files"));
        java.io.IOException r = Engine.startFailed("/system/bin/settings", w);
        System.out.println(r.getMessage() + " cause=" + r.getCause());
        try { Engine.exec("/no/such/program", "my-secret-value"); } catch (java.io.IOException e) { System.out.println(e.getMessage()); }
    }
}
J
javac -nowarn -cp "$CP" -d "$CP" "$T/src/hmgapi/engine/ExecFail.java" 2>/dev/null
x=$(java -cp "$CP" hmgapi.engine.ExecFail 2>&1)
has "can't start: the program and why" "couldn't start /system/bin/settings: Too many open files cause=null" "$x"
has "... here too (the host's message)" "couldn't start /no/such/program:" "$x"
hasnt "... never its arguments" "my-secret-value" "$x"

[ $fail = 0 ] && echo "all engine log checks passed"
exit $fail
