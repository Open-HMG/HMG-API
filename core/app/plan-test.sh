#!/bin/sh
# Off-car test of how the app's Apply dialog groups an engine plan (core/app/java/hmgapi/app/PlanLines.java):
# each kind of line Engine writes lands under its heading, without md5s, and what the owner doesn't
# need (same, wrote, ok, the built-in safety list) is left out.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/PlanLines.java
got=$(java -cp "$CP" hmgapi.app.PlanLines <<'P'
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
held     GPM stay off: an apply didn't finish
safety   process com.hkmc.system.app.rearcamera: the rear camera (no mod, built in)
nothing changed: 1 problem(s)
  eq needs foo
P
)
want="Warnings: /system/etc/audio_effects.conf: eq: crashed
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
Notes: GPM keeps running while /system/app/GPM.apk changes"
if [ "$got" = "$want" ]; then
    echo "ok    an engine plan's $(echo "$want" | wc -l) lines for the owner under their headings, md5s and same/wrote/safety left out"
else
    echo "FAIL  the Apply dialog's groups"
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    exit 1
fi
