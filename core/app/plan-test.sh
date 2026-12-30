#!/bin/sh
# Off-car test of how the app's Apply dialog groups an engine plan (core/app/java/hmgapi/app/PlanLines.java):
# each kind of line Engine writes lands under its heading, without md5s, and what the owner doesn't
# need (same, wrote, ok, the built-in safety list) is left out.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/PlanLines.java core/app/java/hmgapi/app/ModFacts.java core/app/java/hmgapi/app/MapLine.java
got=$(java -cp "$CP" hmgapi.app.PlanLines --mods <<'P'
change   /system/app/GPM.apk wireless-carplay-aa -> 0123456789abcdef0123456789abcdef
update   /system/framework/framework.jar hello,adb -> 0123456789abcdef0123456789abcdef
restore  /system/etc/x.cfg (stock)
same     /system/app/Y.apk
wrote    /system/app/GPM.apk
setting  persist.service.adb.tcp.enable = 0 [adb], stock 1
update   kilowatch 1.0.0 -> 1.1.0 (staged by the automatic check)
hooks    watchdog: framework.HevService.x capped to observe
hooks    foo won't load: point x refused
optional kilowatch runs without hmgapi.vehicle
network  wlan0 allows 5000-5001
note     GPM keeps running while /system/app/GPM.apk changes
warning  /system/etc/audio_effects.conf: eq: crashed
WARNING: the car's ADB TCP switch is on: phones get no address on the hotspot
problem  /system/app/GPM.apk wireless
left out: foo: app com.x is already bar's
hooks are off on this car (no map): mods apply without their hooks
safe mode is on (owner): the mods' files change as planned, but none of them runs until it's off
held     GPM stay off: an apply didn't finish
safety   process com.hkmc.system.app.rearcamera: the rear camera (no mod, built in)
nothing changed: 1 problem(s)
  eq needs foo
P
)
want="Warnings: /system/etc/audio_effects.conf: eq: crashed
Warnings: the car's ADB TCP switch is on: phones get no address on the hotspot
Warnings: /system/app/GPM.apk wireless
Warnings: foo: app com.x is already bar's
Warnings: hooks are off on this car (no map): mods apply without their hooks
Warnings: safe mode is on (owner): the mods' files change as planned, but none of them runs until it's off
Warnings: GPM stay off: an apply didn't finish
Warnings: nothing changed: 1 problem(s)
Warnings: eq needs foo
Mod updates: kilowatch 1.0.0 -> 1.1.0 (staged by the automatic check)
System files: /system/app/GPM.apk wireless-carplay-aa
System files: /system/framework/framework.jar hello,adb
System files: back to stock: /system/etc/x.cfg (stock)
Settings: persist.service.adb.tcp.enable = 0 [adb], stock 1
Hook limits: watchdog: framework.HevService.x capped to observe
Hook limits: foo won't load: point x refused
Hook limits: kilowatch runs without hmgapi.vehicle
Network: wlan0 allows 5000-5001
Notes: GPM keeps running while /system/app/GPM.apk changes
mods: [adb, hello, kilowatch, wireless-carplay-aa]"
if [ "$got" = "$want" ]; then
    echo "ok    an engine plan's $(echo "$want" | wc -l) lines for the owner under their headings, md5s and same/wrote/safety left out; the header counts 4 mods, not lines"
else
    echo "FAIL  the Apply dialog's groups"
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    exit 1
fi

# a plan with nothing but a folder to open (Engine: "change   <folder>/ [mods] (folder: ...)"): the app must offer it, in P
ch() { java -cp "$CP" hmgapi.app.PlanLines --changes | tr '\n' '|'; }
got=$(echo 'change   /system/etc/x/ [a] (folder: opened)   [restart the head unit]' | ch)$(echo 'setting  k = v [a]' | ch)$(printf 'same     /system/etc/x/y [a]\nnote     z\n' | ch)
want="System files: /system/etc/x/ [a] (folder: opened)   [restart the head unit]|changes: true files: true|Settings: k = v [a]|changes: true files: false|Notes: z|changes: false files: false|"
if [ "$got" = "$want" ]; then
    echo "ok    a folder to open counts as a change to /system, a setting only as a change, same and note lines as none"
else
    echo "FAIL  what counts as a change: wanted [$want], got [$got]"
    exit 1
fi

# the USB port left in computer mode: the engine's own words (UsbPort.java) are what the app looks for
up() { java -cp "$CP" hmgapi.app.PlanLines --usb-port | grep '^usb port'; }
said=$(sed -n 's/.*SAID = "\([^"]*\)", RESET = "\([^"]*\)".*/WARNING: \1 (x), so: `\2` puts it back/p' core/runtime/java/hmgapi/engine/UsbPort.java)
got="$(echo "$said" | up) | $(echo "${said%%\`*}" | up) | $(echo 'note     the USB port is fine' | up)"
if [ "$got" = "usb port: 2 | usb port: 1 | usb port: 0" ]; then
    echo "ok    the USB port in computer mode: seen in a plan, with the button only when the engine can put it back"
else
    echo "FAIL  the USB port's warning in a plan: got [$got] for [$said]"
    exit 1
fi

# one mod's facts on the Mods screen (ModFacts): its lines (not another mod's, not a path holding its
# id), its files and settings, and a row per hook point it asks for with its state from the hooks lines
got=$(ALIASES=core/hookpoints-aliases.json java -cp "$CP" hmgapi.app.ModFacts dmm framework.Gear.state=change framework.ModeManager.currentMode=observe \
    framework.HevService.batteryConditioningSetting=observe launcher.Home.show=observe gpm.receiver.destroy=observe \
    gpm.navigation_status.status=observe btsettings.projection_helper.open_wireless_page=observe \
    bluetoothsettings.ProjectionHelper.deviceConnectionsAvailable=observe command:seat_heat command:hazard=allowed <<'P'
change   /system/app/GPM.apk dmm,wireless -> 0123456789abcdef0123456789abcdef
same     /system/framework/framework.jar hello,dmm
change   /system/app/Other.apk wireless -> 0123456789abcdef0123456789abcdef
change   /data/hmgapi/mods/dmm/x.cfg other -> 0123456789abcdef0123456789abcdef
setting  persist.dmm.mode = 1 [dmm]
same     setting persist.dmm.x = 2 [dmm]
hooks    dmm: optional hook point bluetoothsettings.ProjectionHelper.deviceConnectionsAvailable isn't mapped on this car (no match): the mod loads without that hook
hooks    dmm: hook point bluetoothsettings.ProjectionHelper.openWirelessPage never runs here: its app is not installed on this car; the mod's other hooks load
hooks    dmm: hook point framework.Gear.state allows observe hooks only (other parts of the car act on what it returns): this mod's change hook on it is off, its other hooks load
hooks    dmm: hook point launcher.Home.show never runs here: its app is not installed on this car; the mod's other hooks load
hooks    framework.ModeManager.currentMode: dmm (observe), other (change) share it
P
)
want="hooks: 4 of 8 here
changes: 2 files, 2 settings, hotspot
file: /system/app/GPM.apk  (with the next apply)
file: /system/framework/framework.jar
row: Gear | framework.Gear.state | Change | Off here (watch only)
row: Current mode | framework.ModeManager.currentMode | Watch | Loaded | Shared
row: Battery conditioning setting | framework.HevService.batteryConditioningSetting | Watch | Loaded
row: Home | launcher.Home.show | Watch | Never runs here
row: Receiver destroy | androidauto.Receiver.destroy | Watch | Loaded
row: Navigation status | androidauto.NavigationStatus.status | Watch | Loaded
row: Open wireless page | bluetoothsettings.ProjectionHelper.openWirelessPage | Watch | Never runs here
row: Device connections available | bluetoothsettings.ProjectionHelper.deviceConnectionsAvailable | Watch | Never runs here (optional)
row: Seat heat | command seat_heat | Command | Not allowed yet
row: Hazard | command hazard | Command | Allowed"
if [ "$got" = "$want" ]; then
    echo "ok    a mod's facts from the plan: its own lines only, 4 of 8 hook points (old ids renamed, #566's optional ones), files and settings, a row per point and command with its answer"
else
    echo "FAIL  ModFacts"
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    exit 1
fi

# a line is a mod's only with its id as a whole word among the mods, never inside a path or another id
got=$(java -cp "$CP" hmgapi.app.ModFacts --mine <<'P'
dmm|change   /system/app/GPM.apk dmm -> 1a2b
dmm|update   /system/framework/framework2.jar hello,dmm -> 9f
dmm|setting  persist.dmm.mode = 1 [dmm]
dmm|setting  persist.x = 1 [hello, dmm]
dmm|hooks    dmm: hook point framework.Gear.state never runs here
dmm|change   /system/app/dmm.apk hello -> 1a2b
dmm|change   /system/app/X.apk dmm2,hello -> 1a2b
dmm|change   /system/app/X.apk mydmm -> 1a2b
dmm|setting  persist.dmm.mode = 1 [hello]
P
)
want="yes
yes
yes
yes
no
no
no
no
no"
if [ "$got" = "$want" ]; then
    echo "ok    a plan line is a mod's only with its id as a whole word among the mods (4 that are; 5 that aren't: a path, a longer id, a setting's name, a hooks line, which rows() reads by its prefix)"
else
    echo "FAIL  ModFacts.mine"
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    exit 1
fi

# no anonymous Drawable where Android 4.4 may copy it: a state list or LayerDrawable being mutated
# (a CheckBox ticked) calls getConstantState().newDrawable() on each one, and an anonymous Drawable
# has none (NullPointerException, Settings > Wi-Fi). Every drawable of the app's own is a named class
# with a ConstantState (Ui.TickBox, Ui.Glow, Ui.Snapshot).
anon=$(grep -n 'new Drawable() {' core/app/java/hmgapi/app/*.java || true)
if [ -z "$anon" ]; then
    echo "ok    no anonymous Drawable: drawables in state lists and layers have a ConstantState"
else
    echo "FAIL  an anonymous Drawable: give it a ConstantState (see Ui.TickBox)"
    printf '%s\n' "$anon"
    exit 1
fi
# the glow and the panels are drawn once per size and copied after (software drawing: the
# radial gradient worked every pixel out again on each frame of a scroll)
if grep -q 'return new Glow();' core/app/java/hmgapi/app/Ui.java && grep -q 'return new Snapshot(d);' core/app/java/hmgapi/app/Ui.java; then
    echo "ok    the glow and the panels' backgrounds are pictures drawn once per size, not gradients each frame"
else
    echo "FAIL  Ui.glow() and Ui.panelBack() should return a Glow and a Snapshot (drawn once per size)"
    exit 1
fi

# before the first plan: nothing claims Loaded
got=$(echo none | java -Dfile.encoding=UTF-8 -Dsun.stdout.encoding=UTF-8 -cp "$CP" hmgapi.app.ModFacts dmm framework.Gear.state=change)
want="hooks: Checking…
changes: Checking…
row: Gear | framework.Gear.state | Change | Checking…"
if [ "$got" = "$want" ]; then
    echo "ok    before the first plan a mod's points say Checking…, not Loaded"
else
    echo "FAIL  a mod's facts before the first plan"
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    exit 1
fi

# Settings, Hook map: engine map's line (CarMap.describe) as facts (MapLine)
got=$(java -cp "$CP" hmgapi.app.MapLine \
    "hook map: verified for Test (usa 260507), hooks on, 3 point(s) not mapped (their features and mods are off)" \
    "hook map: probed for Test (usa 260507, mapped on this car), hooks on, 2 point(s) mapped on this car (reads and observe hooks)" \
    "hook map: mismatch, hooks off (framework.jar isn't the map's build)")
want="Hook map: Checked on a car
HMG-API's hooks: On
Points not mapped: 3 points (their features and mods are off)
Hook map: Mapped on this car, checked here
HMG-API's hooks: On
Points mapped on this car: 2 points
Hook map: Doesn't fit this car's software
HMG-API's hooks: Off
Why: framework.jar isn't the map's build"
if [ "$got" = "$want" ]; then
    echo "ok    engine map's line as Hook map facts: the map's state in words, hooks, points mapped here and not, why"
else
    echo "FAIL  MapLine"
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    exit 1
fi

# a mod's car commands: the owner's OK is asked in the app only (at "Apply these changes?" and in
# Mods), never by the vehicle service opening a screen, which could come up while the car is
# driven or over the reverse view
if ! grep -q 'am", "start' core/runtime/java/hmgapi/vehicle/Hub.java \
    && ! grep -q 'AskActivity' core/app/AndroidManifest.xml \
    && grep -q 'CommandOk.pending()' core/app/java/hmgapi/app/MainActivity.java \
    && grep -q 'CommandOk.section(MainActivity.this' core/app/java/hmgapi/app/MainActivity.java \
    && grep -q 'commandSwitch(row' core/app/java/hmgapi/app/ModsTab.java \
    && grep -q 'waiting for your OK' core/app/java/hmgapi/app/ModsTab.java \
    && grep -q 'a.commandsOnly(ask, false)' core/app/java/hmgapi/app/ModsTab.java; then
    echo "ok    car commands are allowed at apply and in Mods (a line there while one waits); the vehicle service opens no screen"
else
    echo "FAIL  the vehicle service must not open a screen for a command's OK: ask at apply (CommandOk) and in Mods"
    exit 1
fi

# a full-screen panel with action buttons (ProgressActivity) and a dialog (Ui.Ask)
# keep the buttons out of the scrolling middle, so a panel taller than the screen can't push the
# restart buttons off it.
# Ui.FitColumn caps the column at the screen height and its weighted child (the scroll) gives up
# the room; the buttons are added to the FitColumn after it, not into the ScrollView's page.
fit=$(grep -c 'class FitColumn' core/app/java/hmgapi/app/Ui.java || true)
if [ "$fit" = 1 ] \
    && grep -q 'new Ui.FitColumn' core/app/java/hmgapi/app/ProgressActivity.java \
    && grep -q 'side.addView(buttons' core/app/java/hmgapi/app/ProgressActivity.java \
    && grep -q 'new FitColumn' core/app/java/hmgapi/app/Ui.java; then
    echo "ok    the panel/dialog buttons are pinned below a FitColumn scroll, not inside it"
else
    echo "FAIL  a full-screen panel's buttons must sit below a Ui.FitColumn scroll (see ProgressActivity), so a tall panel can't clip them"
    exit 1
fi

# the USB port in computer mode and NEMESIS on the unit too (after-nemesis.sh's "result present"):
# banners under the header, not pills (a 1280 px header has no room for those), with a button each,
# in a column of their own: safe mode's and the boot guard's banner empty theirs, and come later
M=core/app/java/hmgapi/app/MainActivity.java
part() { sed -n "/^    $1/,/^    }/p" $M; }   # part <a method's first line, from its start>: the method
n=$(part 'private void notices()') a=$(part 'private void afterNemesisPill()')
r=$(part 'void refreshStatus()') b="$(part 'private void banner(')$(part 'private void guardBanner(')"
why=
printf '%s\n' "$n" | sed -n 2p | grep -q 'notices\.removeAllViews();' || why="$why; notices() must empty its column first"
printf '%s\n' "$n" | grep -q 'alert(notices, "USB port in computer mode",' || why="$why; no USB port banner in notices()"
printf '%s\n' "$n" | grep -q 'usbPort == 2 ? "Set it back" : "What to do"' || why="$why; the USB port banner's button: Set it back only when the engine can"
printf '%s\n' "$n" | grep -q 'alert(notices, "NEMESIS is installed too",.*"What to do"' || why="$why; no NEMESIS banner in notices()"
if grep 'Ui\.pill(' $M | grep -q -e 'computer mode' -e 'NEMESIS is installed too'; then why="$why; one of the two is a pill"; fi
if printf '%s\n' "$b" | grep -q 'notices'; then why="$why; banner() and guardBanner() must leave notices alone"; fi
[ "$(grep -c 'notices\.removeAllViews();' $M)" = 1 ] || why="$why; notices must be emptied in notices() only"
grep -q 'main\.addView(notices);' $M || why="$why; notices isn't on the screen"
printf '%s\n' "$r" | grep -A1 'afterNemesisPill();' | grep -q 'notices();' || why="$why; refreshStatus() must draw them after reading after-nemesis"
p=$(part 'private void planned(')
[ "$(grep -c 'planned(r\.output);' $M)" = 2 ] && printf '%s\n' "$p" | grep -q 'notices();' || why="$why; a new plan (refreshStatus, Apply) must redraw them"
# after Set it back, a check that fails must not bring the banner back from the plan before it
[ "$(grep -c 'PlanLines\.usbPort(' $M)" = 1 ] && printf '%s\n' "$p" | grep -q 'usbPort = PlanLines\.usbPort(out);' \
    && part 'private void resetUsbPort()' | grep -q 'usbPort = 0;' || why="$why; the USB port comes from a new plan only"
if [ -z "$why" ]; then
    echo "ok    the USB port in computer mode, NEMESIS installed too: banners with a button, in a column of their own"
else
    echo "FAIL  MainActivity: ${why#; }"
    exit 1
fi
# NEMESIS's comes from "result present", ahead of the "after removing NEMESIS" pill and its "Hide this"
if printf '%s\n' "$a" | sed -n '/"present"\.equals(result)/,/^        }/p' | grep -q 'nemesisPresent = own' \
    && printf '%s\n' "$a" | sed -n 2p | grep -q 'nemesisPresent = null;' && grep -q '^    publish present ' install/common/after-nemesis.sh; then
    echo "ok    NEMESIS installed next to HMG-API: said while it's there, and it can't be hidden"
else
    echo "FAIL  the app must show after-nemesis.sh's \"result present\" as a banner, with no Hide"
    exit 1
fi
# the USB stick screen, no stick found because of the port: it names that banner as the banner names itself
if grep -q 'the banner \\"USB port in computer mode\\"' core/runtime/java/hmgapi/engine/UsbPort.java; then
    echo "ok    no stick because of the port: the stick screen points to the banner"
else
    echo "FAIL  UsbPort.noStick must point to the app's banner \"USB port in computer mode\""
    exit 1
fi

# hmgapid reboot refuses when the next start would run no zygote (#397): the app's code for it is
# hmgapid's, every restart path says "don't restart" for it, and none says "restart it yourself"
J=core/app/java/hmgapi/app
if grep -q 'return 78;' core/hmgapid/hmgapid.c \
    && grep -q 'static final int LOST = 78;' $J/Park.java \
    && grep -q 'r.code == LOST' $J/Park.java \
    && grep -q 'r.code == Park.LOST' $J/ProgressActivity.java \
    && grep -q 'Park.restartNow(a, false)' $J/UpdatesTab.java \
    && ! grep -q 'Hmgapid.call("reboot")' $J/UpdatesTab.java; then
    echo "ok    a restart hmgapid refuses for #397's window (78) says don't restart, on every restart path"
else
    echo "FAIL  hmgapid's 78 (no zygote next start) must be Park.LOST, and Park, ProgressActivity and UpdatesTab must handle it"
    exit 1
fi

# the engine's apply and hmgapid's reboot refuse while an install or uninstall runs: lib.sh's code
# for it in all of them, and the app's words for it (never "restart the head unit yourself")
if grep -q '^LOCK_HELD=77$' install/common/lib.sh && grep -q 'return 77;' core/hmgapid/hmgapid.c \
    && grep -q 'static final int HELD = 77;' core/runtime/java/hmgapi/engine/InstallLock.java \
    && grep -q 'static final int LOCK_HELD = 77;' $J/UpdatesActivity.java \
    && grep -q 'r.code == UpdatesActivity.LOCK_HELD' $J/Park.java \
    && grep -q 'e == null && r.code == UpdatesActivity.LOCK_HELD' $J/ProgressActivity.java; then
    echo "ok    an apply or a restart refused while an install or uninstall runs (77) has its own words"
else
    echo "FAIL  77 (an install or uninstall is running) must be the same in lib.sh, hmgapid, InstallLock and the app, and Park and ProgressActivity must handle it"
    exit 1
fi

# the progress screen writes its note again at every poll (0.5 s): what Restart now answers goes
# through say(), which show() keeps, or nobody gets to read it
if sed -n '/private void restart() {/,/^    }/p' $J/ProgressActivity.java | grep -q 'say(' \
    && ! sed -n '/private void restart() {/,/^    }/p' $J/ProgressActivity.java | grep -q 'note.setText' \
    && grep -q 'if (said != null) say(said, saidColor);' $J/ProgressActivity.java; then
    echo "ok    the progress screen keeps what Restart now answered"
else
    echo "FAIL  ProgressActivity's restart must say its answer with say(), and show() must keep it: the next poll writes over the note"
    exit 1
fi
