#!/bin/sh
# Off-car test of what Get mods and Updates say about the catalogue check (core/app/java/hmgapi/app/CheckLine.java):
# when one fails, the line above the cards says so and that they are the last check that worked,
# with its time, rather than reading as this check's (on-car, US EV6 260903, 2.0.0-alpha.1).
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
javac --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/CheckLine.java
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
cl() { TZ=UTC java -cp "$CP" hmgapi.app.CheckLine "$@"; }
T=1766484000000   # 2025-12-23 10:00 UTC

check "checked: its time" "Checked Dec 23, 10:00." "$(cl checked $T)"
check "... never" "Not checked yet." "$(cl checked 0)"
check "... before the clock was set" "Checked since the head unit started." "$(cl checked 1000)"
check "a failed check: why, and that the cards are the last good check's, with its time" \
    "This check failed: the catalogue: HTTP 500. What's below is from the last check that worked (Dec 23, 10:00), not this one." \
    "$(cl failed "the catalogue: HTTP 500" $T)"
check "... a reason that ends with a full stop keeps one" \
    "This check failed: no connection. What's below is from the last check that worked (Dec 23, 10:00), not this one." \
    "$(cl failed "no connection." $T)"
check "... the last good one before the clock was set" \
    "This check failed: no connection. What's below is from the last check that worked (since the head unit started), not this one." \
    "$(cl failed "no connection" 1000)"
check "... no earlier check" "This check failed: no connection. There's no earlier check to show." "$(cl failed "no connection" 0)"
check "... nothing below (Updates with no updates): what the last good check found, not 'what's below'" \
    "This check failed: no connection. The last check that worked (Dec 23, 10:00) found no updates." "$(cl failed "no connection" $T "no updates")"

[ $fail = 0 ] && echo "all check line checks passed"
exit $fail
