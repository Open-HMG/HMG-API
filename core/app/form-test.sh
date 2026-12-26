#!/bin/sh
# Off-car test of a mod's settings form in the app (core/app/java/hmgapi/app/SettingsForm.java),
# run with stand-ins for the Android views, org.json, Ui and hmgapid (core/app/form-test/): an
# emptied number goes back to its default while command-only values survive an app save; a
# driver profile switch while the form is open saves nothing into the other profile, and the
# form draws itself again for the new one (Apply waiting on it is told, then can go on), also
# with a field that keeps the focus while it redraws; a switch the engine catches mid-save
# (exit 3) does the same; "schema": 1 is drawn as schema 1 (#591); a choice's options go under its
# title on a 1280 px screen when they'd leave it no room (#495).
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" \
    $(find core/app/form-test -name '*.java' | LC_ALL=C sort) core/app/java/hmgapi/app/SettingsForm.java
java -cp "$CP" hmgapi.app.FormTest

# ModsTab.notice() puts its box on the mod's page itself: adding it again throws, and the app closes
if grep -q 'notice("Limited on this car"' core/app/java/hmgapi/app/ModsTab.java \
    && ! grep -q 'addView(notice(' core/app/java/hmgapi/app/ModsTab.java; then
    echo "ok    a mod's notice (limited, conflict, withdrawn) is added to its page once"
else
    echo "FAIL  ModsTab: notice() adds its box to the page: addView(notice(...)) adds it twice and crashes the app"
    exit 1
fi
