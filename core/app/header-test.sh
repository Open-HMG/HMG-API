#!/bin/sh
# Off-car test of the main screen's header (core/app/java/hmgapi/app/HeaderRow.java, FitRow.java)
# with stand-ins for the Android views that measure as Android's do (core/app/header-test/): at
# 1024, 1280 and 1920 px wide, whatever the car's name and the statuses say, the header stays two
# or three lines tall, its buttons whole and on the screen, its first status shown (#495: a long
# car name left the status 0 px, the header as tall as the screen and Restart past the edge).
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
J=core/app/java/hmgapi/app
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" \
    $(find core/app/header-test -name '*.java' | LC_ALL=C sort) $J/HeaderRow.java $J/FitRow.java $J/MapLine.java
java -Dfile.encoding=UTF-8 -cp "$CP" hmgapi.app.HeaderTest

# the screen is built with them
if grep -q 'main.addView(new HeaderRow(this, title, pills, actions))' $J/MainActivity.java \
    && grep -q 'pills = new FitRow(this)' $J/MainActivity.java; then
    echo "ok    the main screen's header is a HeaderRow, its statuses a FitRow"
else
    echo "FAIL  MainActivity must build its header with HeaderRow and FitRow (a plain row lets a long text take the buttons' room)"
    exit 1
fi
# "Don't restart" (the next start would run no zygote, #397) is the first status, so it always shows
if grep -A6 'if (lost) {' $J/MainActivity.java | grep -q 'pills.addView(p, 0)' \
    && grep -q 'pills.addView(changesPill, lost ? 1 : 0)' $J/MainActivity.java; then
    echo "ok    \"Don't restart\" comes before every other status"
else
    echo "FAIL  MainActivity: put \"Don't restart: ask for help first\" first in the pills (only the first shows on a narrow screen)"
    exit 1
fi
# notice() puts its box on the mod's page itself: adding it again throws, and the app closes
if grep -q 'notice("Limited on this car"' $J/ModsTab.java && ! grep -q 'addView(notice(' $J/ModsTab.java; then
    echo "ok    a mod's notice (limited, conflict, withdrawn) is added to its page once"
else
    echo "FAIL  ModsTab: notice() adds its box to the page: addView(notice(...)) adds it twice and crashes the app"
    exit 1
fi
# the USB updates screen: the line above the list is bounded, the engine's output goes in a dialog
if grep -q 'message.setMaxLines(' $J/UpdatesActivity.java && ! grep -q 'message.setText(.*r\.output' $J/UpdatesActivity.java; then
    echo "ok    the USB updates screen's message can't take its list's room"
else
    echo "FAIL  UpdatesActivity: bound the message above the list (setMaxLines) and show the engine's output in a dialog (failed())"
    exit 1
fi
# long buttons side by side at 1920, stacked where a screen is too narrow for them (Ui.narrow)
if grep -q 'LinearLayout b1 = Ui.narrow(a) ? Ui.column(a) : Ui.row(a);' $J/SettingsTab.java \
    && grep -A9 'Ui.text(detail, "catalogue".equals(m.source)' $J/ModsTab.java | grep -q 'Ui.narrow(a) ? Ui.column(a) : Ui.row(a);'; then
    echo "ok    the map's and a mod's update source buttons are stacked on a narrow screen"
else
    echo "FAIL  Settings, Hook map and a mod's update source: stack the buttons on a narrow screen (Ui.narrow): the last was squeezed to nothing at 1280"
    exit 1
fi
