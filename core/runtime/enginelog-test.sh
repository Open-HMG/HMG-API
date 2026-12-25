#!/bin/sh
# Off-car test of the engine's lines in HMG-API's log (EngineLog; on the unit logcat's HMG-API tag,
# here the file HMGAPI_TEST_LOG names): an engine error says where (the whole trace stays in
# state/engine-error.txt), a failed op its exit code, neither what the command was given or printed;
# the installers' FAIL and warning lines (install/common/lib.sh log) go there too, other lines don't.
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

[ $fail = 0 ] && echo "all engine log checks passed"
exit $fail
