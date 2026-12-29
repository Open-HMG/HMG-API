#!/bin/sh
# Off-car test of the patch engine (hmgapi.engine) on a desktop JVM, against a
# fake head unit in a temp folder: real recipes/deltas (tools/mkrecipe.py,
# mkdelta.py) applied by lpatch-host. Needs a JDK, python3 with bsdiff4, and
# out/lpatch-host (./build.sh lpatch).
set -e
cd "$(dirname "$0")/../.."
REPO=$PWD
[ -x out/lpatch-host ] || { echo "run ./build.sh lpatch first"; exit 1; }
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
md5() { [ -f "$1" ] && md5sum "$1" | cut -d' ' -f1 || echo absent; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
        HMGAPI_LPATCH=$REPO/out/lpatch-host java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }

# ---- a fake head unit
mkdir -p $R/system/lib $R/system/app $R/system/onebin/cvev_us $R/system/etc/permissions $R/data/hmgapi/mods $R/data/hmgapi/settings
printf 'ro.build.product=CVEV.USA.0000.V015\npersist.ium.support=none\nro.other=1\n' > $R/system/build.prop
printf '%s\n' "-/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml" "-/system/etc/permissions/x.xml" > $R/system/onebin/cvev_us/featurexml.cfg
python3 - "$T" "$R" <<'PY'
import os, sys, random, zipfile
T, R = sys.argv[1], sys.argv[2]
random.seed(7)
stock = bytearray(random.getrandbits(8) for _ in range(65536))
open(R + "/system/lib/libtest.so", "wb").write(stock)
a = bytearray(stock); a[0x1000:0x1004] = b"\x01\x02\x03\x04"; open(T + "/lib.a", "wb").write(a)
b = bytearray(stock); b[0x3000:0x3004] = b"\x05\x06\x07\x08"; open(T + "/lib.b", "wb").write(b)
c = bytearray(stock); c[0x1002:0x1006] = b"\x09\x09\x09\x09"; open(T + "/lib.c", "wb").write(c)
ab = bytearray(a); ab[0x3000:0x3004] = b"\x05\x06\x07\x08"; open(T + "/lib.ab", "wb").write(ab)
with zipfile.ZipFile(R + "/system/app/Test.apk", "w") as z:
    z.writestr("AndroidManifest.xml", b"manifest"); z.writestr("resources.arsc", b"res")
open(R + "/system/app/Test.odex", "wb").write(bytes(random.getrandbits(8) for _ in range(8192)))
open(T + "/classes.dex", "wb").write(b"dex\n035\0" + bytes(random.getrandbits(8) for _ in range(4096)))
PY
STOCK_PROP=$(md5 $R/system/build.prop); STOCK_CFG=$(md5 $R/system/onebin/cvev_us/featurexml.cfg)
STOCK_LIB=$(md5 $R/system/lib/libtest.so); STOCK_APK=$(md5 $R/system/app/Test.apk); STOCK_ODEX=$(md5 $R/system/app/Test.odex)

mod() {   # mod <id> <version> <mod.json extra> <patches.json changes>
    d=$R/data/hmgapi/mods/$1; mkdir -p $d/patches/ev6
    printf '{"id": "%s", "version": "%s"%s}\n' "$1" "$2" "$3" > $d/mod.json
    printf '{"cars": {"CVEV.USA.": "ev6"}, "changes": [%s]}\n' "$4" > $d/patches.json
    printf 'libtest.so %s\nTest.odex %s\nTest.apk %s\n' $STOCK_LIB $STOCK_ODEX $STOCK_APK > $d/patches/ev6/stock
}
mkdir -p $T/m
python3 tools/mkrecipe.py ra /system/lib/libtest.so $R/system/lib/libtest.so $T/lib.a > $T/m/ra.recipe
python3 tools/mkrecipe.py rb /system/lib/libtest.so $R/system/lib/libtest.so $T/lib.b > $T/m/rb.recipe
python3 tools/mkrecipe.py rc /system/lib/libtest.so $R/system/lib/libtest.so $T/lib.c > $T/m/rc.recipe
python3 tools/mkdelta.py $R/system/app/Test.odex $T/classes.dex $T/m/Test.lpd > /dev/null
echo '<permissions/>' > $T/m/a.xml

mod moda 1.0.0 ', "parts": [{"id": "main"}, {"id": "extra", "when": "settings.extra"}]' '
  {"type": "props", "path": "/system/build.prop", "set": {"persist.ium.support": "carplay"}, "stock": "any"},
  {"type": "lines", "path": "/system/onebin/{onebin}/featurexml.cfg", "comment": ["-/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml"], "stock": "any"},
  {"type": "recipe", "path": "/system/lib/libtest.so", "recipe": "ra.recipe"},
  {"type": "add", "path": "/system/etc/permissions/a.xml", "src": "a.xml"},
  {"type": "app", "path": "/system/app/Test.apk", "delta": "Test.lpd"},
  {"type": "setting", "namespace": "global", "key": "wifi_on", "value": "1"},
  {"type": "props", "path": "/system/build.prop", "set": {"persist.wifi.state": "3"}, "stock": "any", "part": "extra"}'
cp $T/m/ra.recipe $T/m/a.xml $T/m/Test.lpd $R/data/hmgapi/mods/moda/
printf '{"settings": [{"key": "extra", "type": "toggle", "default": false}]}\n' > $R/data/hmgapi/mods/moda/settings.json
mod modb 2.1.0 ', "requires": ["moda >=1.0 <2"]' '
  {"type": "recipe", "path": "/system/lib/libtest.so", "recipe": "rb.recipe"},
  {"type": "props", "path": "/system/build.prop", "set": {"persist.modb": "yes"}, "stock": "any"}'
cp $T/m/rb.recipe $R/data/hmgapi/mods/modb/

# ---- plan and apply
eng plan
check "plan exit" 0 $rc
has "plan lists the library" "change   /system/lib/libtest.so [moda, modb]" "$out"
has "plan says restart" "restart the head unit" "$out"
check "plan writes nothing" "$STOCK_LIB" "$(md5 $R/system/lib/libtest.so)"
eng apply
check "apply exit" 0 $rc
check "two recipes combined" "$(md5 $T/lib.ab)" "$(md5 $R/system/lib/libtest.so)"
has "props set" "persist.ium.support=carplay" "$(cat $R/system/build.prop)"
has "props from second mod" "persist.modb=yes" "$(cat $R/system/build.prop)"
has "other props kept" "ro.other=1" "$(cat $R/system/build.prop)"
check "part off by default" "" "$(grep persist.wifi.state $R/system/build.prop || true)"
has "line commented" "#-/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml" "$(cat $R/system/onebin/cvev_us/featurexml.cfg)"
has "other line kept" "-/system/etc/permissions/x.xml" "$(cat $R/system/onebin/cvev_us/featurexml.cfg)"
check "new file added" "<permissions/>" "$(cat $R/system/etc/permissions/a.xml)"
check "app rebuilt with classes.dex" "$(md5 $T/classes.dex)" "$(unzip -p $R/system/app/Test.apk classes.dex | md5sum | cut -d' ' -f1)"
check "setting written" "global/wifi_on=1" "$(cat $R/settings.txt)"
check "stock backup taken" "$STOCK_LIB" "$(md5 $R/data/hmgapi/stock/system/lib/libtest.so)"
check "odex backed up" "$STOCK_ODEX" "$(md5 $R/data/hmgapi/stock/system/app/Test.odex)"
check "no journal left" "no" "$([ -e $R/data/hmgapi/state/journal.json ] && echo yes || echo no)"
eng status
check "status ok" 0 $rc
eng apply
has "second apply has nothing to do" "nothing to do" "$out"

# ---- refusals: nothing changes
LIB_NOW=$(md5 $R/system/lib/libtest.so)
mod modc 1.0.0 '' '{"type": "recipe", "path": "/system/lib/libtest.so", "recipe": "rc.recipe"}'
cp $T/m/rc.recipe $R/data/hmgapi/mods/modc/
eng apply
check "overlapping recipe refused" 3 $rc
has "conflict named" "conflict: /system/lib/libtest.so" "$out"
check "refused apply wrote nothing" "$LIB_NOW" "$(md5 $R/system/lib/libtest.so)"
rm -r $R/data/hmgapi/mods/modc
mod modd 1.0.0 ', "requires": ["moda >=2"]' ''
eng plan
has "version requirement" "modd: requires moda >=2, but moda 1.0.0 is installed" "$out"
rm -r $R/data/hmgapi/mods/modd
mod mode 1.0.0 ', "conflicts": ["moda <1.5"]' ''
eng plan
has "conflicts list" "conflict: mode 1.0.0 can't be used with moda 1.0.0" "$out"
rm -r $R/data/hmgapi/mods/mode
mod modf 1.0.0 ', "hmgapi": ">=3.0"' ''
eng plan
has "needs newer HMG-API" "modf 1.0.0: needs HMG-API >=3.0" "$out"
rm -r $R/data/hmgapi/mods/modf
mod modg 1.0.0 ', "requires": [{"id": "modb", "version": "^2.0"}]' ''
eng plan
check "object-form requires met" 0 $rc
rm -r $R/data/hmgapi/mods/modg
mod modh 1.0.0 ', "requires": [{"id": "nothere", "optional": true, "adds": "more"}, {"id": "moda", "version": ">=5", "optional": true}]' ''
eng plan
check "optional requires missing or out of range: no problem" 0 $rc
has "... the plan says what it runs without" "optional modh runs without nothere (adds: more): isn't installed and turned on" "$out"
has "... and which version it works with" "optional modh runs without moda: moda 1.0.0 is installed, it works with moda >=5" "$out"
rm -r $R/data/hmgapi/mods/modh
mod modi 1.0.0 ', "requires": [{"id": "modj", "optional": true}]' ''
mod modj 1.0.0 ', "requires": [{"id": "modi", "optional": true}]' ''
eng plan
check "two mods that optionally require each other: no problem" 0 $rc
hasnt "... no requires loop" "requires loop" "$out"
rm -r $R/data/hmgapi/mods/modi $R/data/hmgapi/mods/modj

# ---- a file changed outside HMG-API
cp $R/system/build.prop $T/bp.keep; echo "x=1" >> $R/system/build.prop
eng apply
check "outside change stops apply" 3 $rc
has "outside change reported" "/system/build.prop: changed outside HMG-API" "$out"
cp $T/bp.keep $R/system/build.prop

# ---- mod off: rebuilt from stock without it
touch $R/data/hmgapi/mods/modb/.disabled
eng apply
check "disable modb" 0 $rc
check "library without modb" "$(md5 $T/lib.a)" "$(md5 $R/system/lib/libtest.so)"
check "modb's prop gone" "" "$(grep persist.modb $R/system/build.prop || true)"

# ---- only in P (ParkGate): a change to /system starts only with the car in P; no reading: the owner's go-ahead
printf '#!/bin/sh\n[ "$*" = "vehicle gear.park" ] || exit 0\ncat "%s/gear.out"\ncase "$(cat "%s/gear.out")" in gear.park*) exit 0 ;; esac\nexit 69\n' "$T" "$T" > $T/hmgapid
chmod +x $T/hmgapid
export HMGAPI_HMGAPID=$T/hmgapid
rm $R/data/hmgapi/mods/modb/.disabled
LIB_NOW=$(md5 $R/system/lib/libtest.so)
echo "gear.park 0" > $T/gear.out
eng apply
check "not in P: apply refused" 75 $rc
has "... saying why" "refused: the car isn't in P, and the apply only starts in P" "$out"
check "... nothing changed" "$LIB_NOW" "$(md5 $R/system/lib/libtest.so)"
check "... no journal" no "$([ -e $R/data/hmgapi/state/journal.json ] && echo yes || echo no)"
eng apply --gear-unknown-ok
check "not in P: refused even with the override" 75 $rc
eng plan
check "a plan needs no P" 0 $rc
echo "the vehicle service isn't running (yet)" > $T/gear.out
eng apply
check "no gear reading: apply refused" 76 $rc
has "... naming the owner's go-ahead" "then go on anyway (--gear-unknown-ok)" "$out"
check "... nothing changed" "$LIB_NOW" "$(md5 $R/system/lib/libtest.so)"
echo "gear.park -" > $T/gear.out
eng apply
check "the car didn't answer: refused the same" 76 $rc
eng apply --gear-unknown-ok
check "no gear reading, with the owner's go-ahead: applied" 0 $rc
has "... with the warning" "warning: the gear can't be read on this car" "$out"
check "... modb back in" "$(md5 $T/lib.ab)" "$(md5 $R/system/lib/libtest.so)"
touch $R/data/hmgapi/mods/modb/.disabled
echo "gear.park 1" > $T/gear.out
eng apply
check "in P: applied" 0 $rc
has "... the owner told to stay in P" "keep the car in P until the apply is done" "$out"
check "... modb out again" "$(md5 $T/lib.a)" "$(md5 $R/system/lib/libtest.so)"
echo "gear.park 0" > $T/gear.out
eng apply
check "nothing to change on /system: no gear needed" "0" "$rc"
unset HMGAPI_HMGAPID

# ---- trial: undone by recover, or kept
echo '{"extra": true}' > $R/data/hmgapi/settings/moda.json
BP_BEFORE=$(md5 $R/system/build.prop)
eng apply --trial
check "trial apply" 0 $rc
has "trial applied the part" "persist.wifi.state=3" "$(cat $R/system/build.prop)"
eng apply
check "another apply waits for keep/recover" 1 $rc
eng recover
check "recover" 0 $rc
check "trial undone" "$BP_BEFORE" "$(md5 $R/system/build.prop)"
eng apply --trial
eng keep
check "keep" 0 $rc
has "kept trial stays" "persist.wifi.state=3" "$(cat $R/system/build.prop)"
eng status
check "status after keep" 0 $rc

# ---- a firmware update put /system back to stock under HMG-API (install.sh runs engine firmware-reset)
echo '{"extra": false}' > $R/data/hmgapi/settings/moda.json
eng apply --trial
check "a trial waiting when the update comes" yes "$([ -f $R/data/hmgapi/state/journal.json ] && echo yes)"
S=$R/data/hmgapi/stock/system
for f in lib/libtest.so app/Test.apk app/Test.odex onebin/cvev_us/featurexml.cfg; do cp $S/$f $R/system/$f; done
printf 'ro.build.product=CVEV.USA.0000.V015\npersist.ium.support=none\nro.other=1\nro.newer=1\n' > $R/system/build.prop
rm -f $R/system/etc/permissions/a.xml
NEWPROP=$(md5 $R/system/build.prop)
eng firmware-reset
check "firmware-reset" 0 $rc
has "the trial dropped, not rolled back (that would write the old firmware's files)" "dropped an unfinished apply or trial" "$out"
check "... no journal" no "$([ -f $R/data/hmgapi/state/journal.json ] && echo yes || echo no)"
check "... the new build.prop untouched" "$NEWPROP" "$(md5 $R/system/build.prop)"
has "each replaced file said" "firmware  /system/build.prop: replaced by the update" "$out"
hasnt "... no file record left" "/system/" "$(python3 -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))["files"]))' $R/data/hmgapi/state/files.json)"
check "... their backups gone" "" "$(find $R/data/hmgapi/stock -type f)"
has "... settings still recorded (an update keeps them)" "global/wifi_on" "$(cat $R/data/hmgapi/state/files.json)"
eng apply
check "the next apply builds on the new files" 0 $rc
has "... the mods' props on the new build.prop" "ro.newer=1" "$(cat $R/system/build.prop)"
has "... and their change" "persist.ium.support=carplay" "$(cat $R/system/build.prop)"
check "... the added file back" yes "$([ -f $R/system/etc/permissions/a.xml ] && echo yes)"
eng firmware-reset
has "firmware-reset with nothing replaced: nothing dropped" "no file HMG-API changed needed dropping" "$out"
STOCK_PROP=$NEWPROP   # the update's build.prop is stock from here on

# ---- restore everything. Back to stock (uninstall's first half) goes on out of P, with a
# warning: a car whose map reads P wrong is never kept from stock
rm -f $R/data/hmgapi/mods/modb/.disabled
export HMGAPI_HMGAPID=$T/hmgapid
echo "gear.park 0" > $T/gear.out
eng restore
unset HMGAPI_HMGAPID
check "restore exit (the car not in P: on all the same)" 0 $rc
has "... with the warning" "warning: the car doesn't read as in P; going on, since the restore goes back to stock" "$out"
check "build.prop stock" "$STOCK_PROP" "$(md5 $R/system/build.prop)"
check "featurexml stock" "$STOCK_CFG" "$(md5 $R/system/onebin/cvev_us/featurexml.cfg)"
check "library stock" "$STOCK_LIB" "$(md5 $R/system/lib/libtest.so)"
check "apk stock" "$STOCK_APK" "$(md5 $R/system/app/Test.apk)"
check "odex stock" "$STOCK_ODEX" "$(md5 $R/system/app/Test.odex)"
check "added file removed" "absent" "$(md5 $R/system/etc/permissions/a.xml)"
check "setting back to unset" "" "$(cat $R/settings.txt)"

# ---- baselines: not stock, override, NEMESIS backup
rm -r $R/data/hmgapi/mods/moda $R/data/hmgapi/state
mod modh 1.0.0 '' '{"type": "recipe", "path": "/system/lib/libtest.so", "recipe": "ra.recipe"}'
cp $T/m/ra.recipe $R/data/hmgapi/mods/modh/
rm -r $R/data/hmgapi/mods/modb
cp $T/lib.b $R/system/lib/libtest.so
eng plan
has "non-stock refused" "not the stock file [modh] expect" "$out"
mkdir -p $R/data/nemesis/backup/oldpkg/lib && cp $R/data/hmgapi/stock/system/lib/libtest.so $R/data/nemesis/backup/oldpkg/lib/libtest.so
eng apply
check "NEMESIS stock copy used" 0 $rc
has "NEMESIS note" "using the stock copy NEMESIS kept (lib)" "$out"
check "built from the NEMESIS copy" "$(md5 $T/lib.a)" "$(md5 $R/system/lib/libtest.so)"
eng restore
check "restore to stock bytes from the NEMESIS copy" "$STOCK_LIB" "$(md5 $R/system/lib/libtest.so)"
rm -r $R/data/nemesis $R/data/hmgapi/state $R/data/hmgapi/stock
cp $T/lib.b $R/system/lib/libtest.so
printf '{"overrides": {"accept_baseline": [{"path": "/system/lib/libtest.so", "md5": "%s"}]}}\n' "$(md5 $T/lib.b)" > $R/data/hmgapi/settings/hmgapi.json
eng apply
check "override accepts it" 0 $rc
has "override reported" "override /system/lib/libtest.so" "$out"
check "override: both changes" "$(md5 $T/lib.ab)" "$(md5 $R/system/lib/libtest.so)"
eng restore
check "restore to the owner's file" "$(md5 $T/lib.b)" "$(md5 $R/system/lib/libtest.so)"

# ---- feature flags: shared between mods, kept while any mod wants them
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock $R/data/hmgapi/settings/hmgapi.json
CFG=$(md5 $R/system/onebin/cvev_us/featurexml.cfg)
for m in fa fb; do
    mkdir -p $R/data/hmgapi/mods/$m
    printf '{"id": "%s", "version": "1.0.0", "feature_flags": ["com.hkmc.software.connectivity.carplay_wireless"]}\n' $m > $R/data/hmgapi/mods/$m/mod.json
done
eng apply
check "two mods, one feature: applies" 0 $rc
has "the feature file" '<feature name="com.hkmc.software.connectivity.carplay_wireless" />' "$(cat $R/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml 2>/dev/null)"
has "its featurexml line commented" "#-/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml" "$(cat $R/system/onebin/cvev_us/featurexml.cfg)"
export HMGAPI_PROPS="persist.service.adb.tcp.enable=1"; eng plan
has "the car's ADB TCP switch on with wireless projection: warned" "WARNING: the car's ADB TCP switch is on" "$out"
export HMGAPI_PROPS="persist.service.adb.tcp.enable=0"; eng plan
hasnt "... off: no warning" "ADB TCP switch" "$out"
# the switch off again, its address still on eth0 (#453): what ip prints on the unit
export HMGAPI_TEST_ETH0="3: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc pfifo_fast state UP qlen 1000
    link/ether 02:00:00:00:00:01 brd ff:ff:ff:ff:ff:ff
    inet 192.168.0.123/24 brd 192.168.0.255 scope global eth0"
eng plan
has "ADB TCP off, its address still on eth0: warned" "WARNING: the internal eth0 has the address 192.168.0.123, in the hotspot's range" "$out"
has "... with the way to clear it" "ip addr del 192.168.0.123/24 dev eth0" "$out"
eng status
has "... engine status says it too" "WARNING: the internal eth0 has the address 192.168.0.123" "$out"
export HMGAPI_PROPS="persist.service.adb.tcp.enable=1"; eng plan
check "... the switch on as well: one warning, the switch's" 1 "$(echo "$out" | grep -c "in the hotspot's range")"
export HMGAPI_PROPS="persist.service.adb.tcp.enable=0"
mkdir -p $R/data/hmgapi/mods/adb; echo '{"id": "adb", "version": "1.0.0"}' > $R/data/hmgapi/mods/adb/mod.json; eng plan
has "... the adb mod on: still said, it doesn't clear eth0" "WARNING: the internal eth0" "$out"
rm -r $R/data/hmgapi/mods/adb
export HMGAPI_TEST_ETH0="    inet 10.0.5.2/24 brd 10.0.5.255 scope global eth0"; eng plan
hasnt "eth0 on another network: no warning" "the internal eth0" "$out"
export HMGAPI_TEST_ETH0="    inet 192.168.0.123/24 brd 192.168.0.255 scope global eth0"
touch $R/data/hmgapi/mods/fa/.disabled $R/data/hmgapi/mods/fb/.disabled; eng plan
hasnt "no mod for wireless projection on: no warning" "the internal eth0" "$out"
mkdir -p $R/data/hmgapi/mods/fc; echo '{"id": "fc", "version": "1.0.0", "wifi": {"projection": true}}' > $R/data/hmgapi/mods/fc/mod.json; eng plan
has "a mod that only asks for the projection hotspot: warned" "WARNING: the internal eth0" "$out"
# ap2 mode this boot (#661): the hotspot is on its own interface (tether) on a subnet clear of eth0's: no warning; from an earlier boot: warned
mkdir -p $R/proc/sys/kernel/random $R/data/hmgapi/public; echo boot-e1 > $R/proc/sys/kernel/random/boot_id
echo '{"mode": "on", "boot": "boot-e1", "state": 13, "iface": "tether", "channel": 36, "gen": 1, "apmode": 2, "ready": true}' > $R/data/hmgapi/public/ap2.json; eng plan
hasnt "ap2 mode this boot (the hotspot on tether): no eth0 warning" "the internal eth0" "$out"
echo boot-e2 > $R/proc/sys/kernel/random/boot_id; eng plan
has "... ap2.json from an earlier boot: warned again" "WARNING: the internal eth0" "$out"
rm -f $R/data/hmgapi/public/ap2.json
rm -r $R/data/hmgapi/mods/fc $R/data/hmgapi/mods/fa/.disabled $R/data/hmgapi/mods/fb/.disabled
unset HMGAPI_PROPS HMGAPI_TEST_ETH0
unset HMGAPI_PROPS
# the USB port left in computer mode (persist.sys.usb.config=adb): no stick and no phone is read
UP=prop/persist.sys.usb.config
port() { grep -v "^$UP=" $R/settings.txt > $T/s 2>/dev/null || true; [ -z "$1" ] || echo "$UP=$1" >> $T/s; cp $T/s $R/settings.txt; }
cp $R/settings.txt $T/settings.before 2>/dev/null || : > $T/settings.before
printf 'ro.secure=1\npersist.sys.usb.config=host,adb\n' > $R/default.prop
W="WARNING: the USB port is in computer mode"
for v in host,adb host ""; do
    port "$v"; eng plan; hasnt "USB port at '$v': plan says nothing" "USB port" "$out"
done
port adb; eng plan
check "USB port left at adb: the plan is still fine" 0 $rc
has "... and says the port reads nothing" "$W (persist.sys.usb.config=adb" "$out"
has "... with the way back" '`engine usb-port reset` puts the car'"'"'s own setting back (host,adb)' "$out"
eng status; has "... status says it too" "$W" "$out"
eng usb-port; has "engine usb-port: the setting and the car's own" "usb port setting: adb
usb port now: unset
usb port stock: host,adb
usb port reads_sticks_and_phones: false" "$out"
rm -f $R/default.prop; eng plan
has "the car's own value unknown: still said" "$W" "$out"
hasnt "... with no way back offered" "usb-port reset" "$out"
has "... but where to turn it off, and to ask for help if neither has it" "(NEMESIS Manager or Engineering Mode). If neither has it, make a Car Report" "$out"
eng usb-port reset; check "... and the reset changes nothing" "1 $UP=adb" "$rc $(grep "^$UP=" $R/settings.txt)"
printf 'persist.sys.usb.config=adb\n' > $R/default.prop; eng plan
hasnt "a unit whose own value is adb: nothing said" "$W" "$out"
printf 'persist.sys.usb.config=host,adb\n' > $R/default.prop
# the ADB mod on (its patches.json's USB part): the port is its choice, in safe mode too
mkdir -p $R/data/hmgapi/mods/adb
printf '{"id": "adb", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/adb/mod.json
printf '{"changes": [{"type": "prop", "key": "persist.sys.usb.config", "value": "adb", "mirror": "sys.usb.config"}]}\n' > $R/data/hmgapi/mods/adb/patches.json
eng plan; hasnt "the ADB mod on: nothing said" "$W" "$out"
port host,adb; eng apply; check "... applied: adb" "$UP=adb" "$(grep "^$UP=" $R/settings.txt)"
eng status; hasnt "... nothing said" "$W" "$out"
touch $R/data/hmgapi/SAFE; eng status; hasnt "... nor in safe mode" "$W" "$out"; rm $R/data/hmgapi/SAFE
eng usb-port reset; check "... the reset leaves the mod's setting alone" "1 $UP=adb" "$rc $(grep "^$UP=" $R/settings.txt)"
has "... and names the mod" "refused: the adb mod has the USB port in computer mode" "$out"
# its adb over USB off (host,adb applied), then something else sets adb: an apply sees no change, so the reset is the way back
sed -i.bak 's/"value": "adb"/"value": "host,adb"/' $R/data/hmgapi/mods/adb/patches.json; eng apply
check "the ADB mod's USB part off: host,adb" "$UP=host,adb" "$(grep "^$UP=" $R/settings.txt)"
port adb; eng plan; has "... then set to adb by something else: said, with the way back" '`engine usb-port reset` puts' "$out"
eng usb-port reset; check "... and put back" "0 $UP=host,adb" "$rc $(grep "^$UP=" $R/settings.txt)"
rm -r $R/data/hmgapi/mods/adb; eng apply; check "... the mod removed: back as it was" "$UP=host,adb" "$(grep "^$UP=" $R/settings.txt)"
port adb; : > $R/actions.log
eng usb-port reset; check "engine usb-port reset: host,adb" "0 $UP=host,adb" "$rc $(grep "^$UP=" $R/settings.txt)"
check "... the live port too" "live/sys.usb.config=host,adb" "$(cat $R/actions.log)"
eng plan; hasnt "... nothing said any more" "$W" "$out"
: > $R/actions.log; eng usb-port reset; check "... again: nothing to do, the port not touched" "0 " "$rc $(cat $R/actions.log)"
port host; eng usb-port reset; check "... nor from host (Engineering Mode's off)" "0 $UP=host" "$rc $(grep "^$UP=" $R/settings.txt)"
eng usb-port on; check "... another word: refused" 2 $rc
# the port's mode now (sys.usb.config) goes before the saved setting
port host,adb; export HMGAPI_PROPS="sys.usb.config=adb"; eng plan
has "USB port at adb now, host,adb saved: said" "$W (sys.usb.config=adb, adb over USB)" "$out"
has "... with the way back" '`engine usb-port reset` puts' "$out"
eng usb-port; has "... engine usb-port says it reads nothing" "usb port reads_sticks_and_phones: false" "$out"
eng usb-scan; has "... and a stick's scan points to it" "The USB port is in computer mode" "$out"
: > $R/actions.log; eng usb-port reset; check "... the reset sets the live port" "0 live/sys.usb.config=host,adb" "$rc $(cat $R/actions.log)"
has "... and says so" "reset: the USB port goes back to host,adb" "$out"
hasnt "... without the mode from before it" "reads_sticks_and_phones: false" "$out"
port adb; export HMGAPI_PROPS="sys.usb.config=host,adb"; eng plan
hasnt "host,adb now, adb saved: nothing said" "$W" "$out"
eng usb-port reset; check "... the reset still puts the saved one back" "0 $UP=host,adb" "$rc $(grep "^$UP=" $R/settings.txt)"
port adb   # saved, so that only the live mode keeps it quiet
for v in carplay carplay_connect digital_audio carplay_w_ea digital_audio_w_ea; do
    export HMGAPI_PROPS="sys.usb.config=$v"; eng plan; hasnt "wired CarPlay ($v): nothing said" "$W" "$out"
done
for v in none ""; do
    export HMGAPI_PROPS="sys.usb.config=$v"; eng plan; has "live mode '$v': the saved setting counts" "$W (persist.sys.usb.config=adb" "$out"
done
unset HMGAPI_PROPS
cp $T/settings.before $R/settings.txt; rm -f $R/default.prop $R/actions.log
touch $R/data/hmgapi/mods/fa/.disabled
eng apply
check "one mod off: the other still has it" yes "$([ -f $R/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml ] && echo yes || echo no)"
touch $R/data/hmgapi/mods/fb/.disabled
eng apply
check "both off: the file goes" no "$([ -f $R/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml ] && echo yes || echo no)"
check "... and featurexml.cfg is stock again" "$CFG" "$(md5 $R/system/onebin/cvev_us/featurexml.cfg)"
rm -r $R/data/hmgapi/mods/fa $R/data/hmgapi/mods/fb
mkdir -p $R/data/hmgapi/mods/fc
printf '{"id": "fc", "version": "1.0.0", "feature_flags": ["rm -rf"]}\n' > $R/data/hmgapi/mods/fc/mod.json
eng plan
has "odd feature names refused" 'feature "rm -rf": a com.hkmc.*' "$out"

# ---- media_codecs.xml: edits by codec name, merged between mods
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
cat > $R/system/etc/media_codecs.xml <<'X'
<MediaCodecs>
    <Include href="media_codecs_google_audio.xml" />
    <Decoders>
        <MediaCodec name="OMX.TCC.avcdec" type="video/avc" />
        <MediaCodec name="OMX.TCC.hevcdec" type="video/hevc">
            <Quirk name="requires-allocate-on-input-ports" />
        </MediaCodec>
        <!-- <MediaCodec name="OMX.google.h264.decoder" type="video/avc" /> -->
        <MediaCodec name="OMX.google.h264.decoder" type="video/avc" />
    </Decoders>
    <Encoders>
        <MediaCodec name="OMX.TCC.avcenc" type="video/avc" />
    </Encoders>
</MediaCodecs>
X
CODECS=$(md5 $R/system/etc/media_codecs.xml)
mkdir -p $R/data/hmgapi/mods/ca $R/data/hmgapi/mods/cb
printf '{"id": "ca", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/ca/mod.json
printf '{"id": "cb", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/cb/mod.json
printf '{"changes": [{"type": "codecs", "path": "/system/etc/media_codecs.xml", "stock": "any", "remove": ["OMX.google.h264.decoder"], "add": [{"name": "OMX.google.vp9.decoder", "type": "video/x-vnd.on2.vp9"}]}]}\n' > $R/data/hmgapi/mods/ca/patches.json
printf '{"changes": [{"type": "codecs", "path": "/system/etc/media_codecs.xml", "stock": "any", "remove": ["OMX.TCC.hevcdec"]}]}\n' > $R/data/hmgapi/mods/cb/patches.json
eng apply
check "two mods' codec edits: applied" 0 $rc
x=$(cat $R/system/etc/media_codecs.xml)
hasnt "a removed codec is gone" '    <MediaCodec name="OMX.google.h264.decoder" type="video/avc" />
    </Decoders>' "$x"
has "... the commented-out one is untouched" '<!-- <MediaCodec name="OMX.google.h264.decoder" type="video/avc" /> -->' "$x"
hasnt "the other mod's removal, with its quirks" "OMX.TCC.hevcdec" "$x"
has "an added codec goes last in Decoders" '        <MediaCodec name="OMX.google.vp9.decoder" type="video/x-vnd.on2.vp9" />
    </Decoders>' "$x"
has "encoders untouched" '<MediaCodec name="OMX.TCC.avcenc" type="video/avc" />' "$x"
mkdir -p $R/data/hmgapi/mods/cc
printf '{"id": "cc", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/cc/mod.json
printf '{"changes": [{"type": "codecs", "path": "/system/etc/media_codecs.xml", "stock": "any", "add": [{"name": "OMX.google.h264.decoder", "type": "video/avc"}]}]}\n' > $R/data/hmgapi/mods/cc/patches.json
eng plan
has "adding what another mod removes: conflict" "conflict: /system/etc/media_codecs.xml: codec OMX.google.h264.decoder: ca removes it, cc adds it" "$out"
rm -r $R/data/hmgapi/mods/cc
eng restore
check "restore: stock bytes" "$CODECS" "$(md5 $R/system/etc/media_codecs.xml)"

# ---- a mod's install-time probe (Codec Patch: decided on the unit)
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
mkdir -p $R/data/hmgapi/mods/probe/lib
printf '{"id": "probe", "version": "1.0.0", "probe": {"script": "probe.sh"}}\n' > $R/data/hmgapi/mods/probe/mod.json
echo soft > $R/data/hmgapi/mods/probe/lib/libsoft.so
cat > $R/data/hmgapi/mods/probe/probe.sh <<'P'
echo "probe ran" >> "$HMGAPI_MOD_DIR/runs"
echo "looking at codecs" >&2
echo '{"changes": [{"type": "codecs", "path": "/system/etc/media_codecs.xml", "stock": "any", "remove": ["OMX.TCC.hevcdec"]},'
echo '             {"type": "add", "path": "/system/lib/libsoft.so", "src": "lib/libsoft.so", "mode": "644", "stock": "absent"}]}'
P
eng apply
check "probe's changes applied" 0 $rc
has "probe reported in the plan" "probe    probe: 2 change(s) from its look at this unit" "$out"
hasnt "... codec removed" "OMX.TCC.hevcdec" "$(cat $R/system/etc/media_codecs.xml)"
check "... file added" soft "$(cat $R/system/lib/libsoft.so 2>/dev/null)"
has "its stderr in its log" "looking at codecs" "$(cat $R/data/hmgapi/logs/probe/probe.log 2>/dev/null)"
eng plan
check "the answer is kept: not run again" 1 "$(grep -c ran $R/data/hmgapi/mods/probe/runs)"
check "... and the plan stays the same" 0 $rc
eng probe probe
eng plan
check "engine probe <mod>: runs again" 2 "$(grep -c ran $R/data/hmgapi/mods/probe/runs)"
eng restore
cat > $R/data/hmgapi/mods/probe/probe.sh <<'P'
echo '{"changes": [{"type": "add", "path": "/system/bin/sh", "src": "../../../../system/bin/x"}]}'
P
eng probe probe
eng plan
has "probe: only codecs and the mod's own files" "probe: only" "$out"
printf 'exit 3\n' > $R/data/hmgapi/mods/probe/probe.sh
eng probe probe
eng plan
has "a failing probe: reported, nothing from it" "probe failed (exit 3" "$out"

# ---- list settings (KeyBORD: enabled keyboards), merged per entry
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
echo "secure/enabled_input_methods=com.android.inputmethod.latin/.LatinIME" > $R/settings.txt
for m in ka kb; do mkdir -p $R/data/hmgapi/mods/$m; printf '{"id": "%s", "version": "1.0.0"}\n' $m > $R/data/hmgapi/mods/$m/mod.json; done
printf '{"changes": [{"type": "setting", "namespace": "secure", "key": "enabled_input_methods", "add": ["org.pocketworkstation.pckeyboard/.LatinIME"]},
  {"type": "setting", "namespace": "secure", "key": "default_input_method", "value": "org.pocketworkstation.pckeyboard/.LatinIME"}]}\n' > $R/data/hmgapi/mods/ka/patches.json
printf '{"changes": [{"type": "setting", "namespace": "secure", "key": "enabled_input_methods", "add": ["dev.example/.Ime", "com.android.inputmethod.latin/.LatinIME"]}]}\n' > $R/data/hmgapi/mods/kb/patches.json
eng apply
check "list setting: applies" 0 $rc
has "stock entry kept, both mods' added once each" "secure/enabled_input_methods=com.android.inputmethod.latin/.LatinIME:org.pocketworkstation.pckeyboard/.LatinIME:dev.example/.Ime" "$(cat $R/settings.txt)"
touch $R/data/hmgapi/mods/kb/.disabled
eng apply
check "one mod off: its entry goes" "secure/enabled_input_methods=com.android.inputmethod.latin/.LatinIME:org.pocketworkstation.pckeyboard/.LatinIME" "$(grep enabled_input $R/settings.txt)"
touch $R/data/hmgapi/mods/ka/.disabled
eng apply
check "both off: the stock list" "secure/enabled_input_methods=com.android.inputmethod.latin/.LatinIME" "$(grep enabled_input $R/settings.txt)"
check "... and the default keyboard back to stock (unset)" "" "$(grep default_input $R/settings.txt)"
rm $R/data/hmgapi/mods/ka/.disabled $R/data/hmgapi/mods/kb/.disabled
printf '{"changes": [{"type": "setting", "namespace": "secure", "key": "enabled_input_methods", "value": "only/.This"}]}\n' > $R/data/hmgapi/mods/kb/patches.json
eng plan
has "a value and a list edit on one key: conflict" "conflict: setting secure/enabled_input_methods: ka adds to it, kb sets it to only/.This" "$out"

# ---- Wi-Fi client: the same two changes for every mod that asks
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
for m in wa wb; do mkdir -p $R/data/hmgapi/mods/$m; printf '{"id": "%s", "version": "1.0.0", "wifi": {"client": true}}\n' $m > $R/data/hmgapi/mods/$m/mod.json; done
eng apply
check "two mods ask for the Wi-Fi client: applies" 0 $rc
has "the client feature" '<feature name="android.hardware.wifi" />' "$(cat $R/system/etc/permissions/android.hardware.wifi.xml 2>/dev/null)"
check "persist.wifi.state=3" "prop/persist.wifi.state=3" "$(grep persist.wifi.state $R/settings.txt)"
touch $R/data/hmgapi/mods/wa/.disabled $R/data/hmgapi/mods/wb/.disabled
eng apply
check "both off: feature gone" no "$([ -f $R/system/etc/permissions/android.hardware.wifi.xml ] && echo yes || echo no)"
check "... state back" "" "$(grep persist.wifi.state $R/settings.txt)"

# ---- Wi-Fi hotspot: the stock hotspot feature, which makes the unit power its Wi-Fi chip
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
HS=$R/system/etc/permissions/com.hkmc.software.wifihotspot.xml
printf '%s\n' "-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "-/system/etc/permissions/x.xml" > $R/system/onebin/cvev_us/featurexml.cfg
CFG=$(md5 $R/system/onebin/cvev_us/featurexml.cfg)
for m in ha hb; do mkdir -p $R/data/hmgapi/mods/$m; printf '{"id": "%s", "version": "1.0.0", "wifi": {"hotspot": true}}\n' $m > $R/data/hmgapi/mods/$m/mod.json; done
eng apply
check "no hotspot file (Korean units): two mods ask, applies" 0 $rc
check "... HMG-API's feature file" '<permissions>
    <feature name="com.hkmc.software.wifihotspot" />
</permissions>' "$(cat $HS 2>/dev/null)"
has "... its featurexml line commented" "#-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "$(cat $R/system/onebin/cvev_us/featurexml.cfg)"
eng apply
has "... applied again: nothing to do" "nothing to do" "$out"
touch $R/data/hmgapi/mods/ha/.disabled $R/data/hmgapi/mods/hb/.disabled
eng apply
check "both off: the file goes" absent "$(md5 $HS)"
check "... featurexml.cfg stock again" "$CFG" "$(md5 $R/system/onebin/cvev_us/featurexml.cfg)"
# a car whose stock software has the file (deleted at boot by its featurexml line, or not)
printf '<?xml version="1.0" encoding="utf-8"?>\n<permissions>\n<feature name="com.hkmc.software.wifihotspot"/>\n</permissions>\n' > $HS
HSM=$(md5 $HS)
rm $R/data/hmgapi/mods/ha/.disabled
eng apply
check "stock hotspot file: applies" 0 $rc
check "... the stock file stays as it is" "$HSM" "$(md5 $HS)"
has "... only its featurexml line commented" "#-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "$(cat $R/system/onebin/cvev_us/featurexml.cfg)"
touch $R/data/hmgapi/mods/ha/.disabled
eng apply
check "... off: featurexml.cfg stock again" "$CFG" "$(md5 $R/system/onebin/cvev_us/featurexml.cfg)"
check "... and the stock file still there" "$HSM" "$(md5 $HS)"
rm -f $HS
rm -rf $R/data/hmgapi/mods/*
mkdir -p $R/data/hmgapi/mods/hc; printf '{"id": "hc", "version": "1.0.0", "wifi": {"hotspot": "yes"}}\n' > $R/data/hmgapi/mods/hc/mod.json
eng plan
has "\"wifi\" with another value: refused, with the form" '"wifi": {"client": true}, {"hotspot": true}, {"projection": true} and/or {"home": true}' "$out"
has "bad Wi-Fi declaration reported against its mod" 'hc: "wifi":' "$out"
hasnt "bad Wi-Fi declaration doesn't crash plan" 'engine error:' "$out"
rm -rf $R/data/hmgapi/mods/hc

# ---- base state (#528): the hotspot and the client available on every unit with Wi-Fi, no mod needed
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
HS=$R/system/etc/permissions/com.hkmc.software.wifihotspot.xml
CL=$R/system/etc/permissions/android.hardware.wifi.xml
CFG=$(md5 $R/system/onebin/cvev_us/featurexml.cfg)
eng plan
has "no Wi-Fi driver in /system: base state leaves Wi-Fi alone" "base state: no Wi-Fi driver" "$out"
check "... nothing added" absent "$(md5 $HS)"
# the unit's Wi-Fi pieces: driver, firmware, hostapd; the wifi.module feature and no stock hotspot (Korean units, the older generic builds)
mkdir -p $R/system/wifi $R/system/bin
printf 'ko' > $R/system/wifi/bcmdhd.ko; printf 'fw' > $R/system/wifi/fw_bcmdhd.bin; printf 'hostapd' > $R/system/bin/hostapd
# without the wifi.module feature the stock Wi-Fi service treats the unit as having no Wi-Fi: left alone
eng plan
has "driver, firmware and hostapd but no wifi.module: base state leaves Wi-Fi alone" "or no com.hkmc.software.wifi.module feature" "$out"
check "... nothing added" absent "$(md5 $HS)"
# the feature declared in another file, with others: found there too (as SystemCheck reads features)
printf '<permissions>\n<feature name="com.hkmc.software.other" />\n<feature name="com.hkmc.software.wifi.module" />\n</permissions>\n' > $R/system/etc/permissions/hkmc-features-test.xml
eng plan
hasnt "wifi.module declared in another file: base state applies" "base state: no Wi-Fi driver" "$out"
rm -f $R/system/etc/permissions/hkmc-features-test.xml
printf '<permissions>\n<feature name="com.hkmc.software.wifi.module"/>\n</permissions>\n' > $R/system/etc/permissions/com.hkmc.software.wifi.module.xml
eng plan
hasnt "... with it: no note" "base state: no Wi-Fi driver" "$out"
eng apply
check "base state, no mods: applies" 0 $rc
check "... HMG-API's hotspot file" '<permissions>
    <feature name="com.hkmc.software.wifihotspot" />
</permissions>' "$(cat $HS 2>/dev/null)"
has "... its featurexml line commented" "#-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "$(cat $R/system/onebin/cvev_us/featurexml.cfg)"
has "... the client feature" '<feature name="android.hardware.wifi" />' "$(cat $CL 2>/dev/null)"
check "... persist.wifi.state=3" "prop/persist.wifi.state=3" "$(grep persist.wifi.state $R/settings.txt)"
HSB=$(md5 $HS)
# a fresh install, no mods: the owner switches home Wi-Fi on. The base state has its client feature in, so there's
# nothing to apply, and only the published state starts the keeper (hmgapid allow home_wifi publishes it)
mkdir -p $R/data/hmgapi/settings/allow
hasnt "fresh install, no mods: no home Wi-Fi keeper" "hmgapi wifi " "$(cat $R/data/hmgapi/state/services.txt)"
touch $R/data/hmgapi/settings/allow/home_wifi
eng plan
hasnt "home Wi-Fi switched on: no file to change" "change   " "$out"
hasnt "... no setting either" "setting  " "$out"
eng publish-state
has "... the published state alone has its keeper" "hmgapi wifi root boot yes script /data/hmgapi/state/wifi.sh" "$(cat $R/data/hmgapi/state/services.txt)"
check "... asked for by the owner's switch" home "$(cat $R/data/hmgapi/state/wifi.txt)"
rm -f $R/data/hmgapi/settings/allow/home_wifi
eng plan
hasnt "... off again: no file to change" "change   " "$out"
eng publish-state
hasnt "... the keeper's line gone, so hmgapid stops it" "hmgapi wifi " "$(cat $R/data/hmgapi/state/services.txt)"
# a mod asking the same: shared, nothing new
mkdir -p $R/data/hmgapi/mods/hw; printf '{"id": "hw", "version": "1.0.0", "wifi": {"hotspot": true, "client": true}}\n' > $R/data/hmgapi/mods/hw/mod.json
eng apply
check "a mod asking the same: applies" 0 $rc
check "... the same hotspot file" "$HSB" "$(md5 $HS)"
check "... one featurexml line" 1 "$(grep -c 'wifihotspot' $R/system/onebin/cvev_us/featurexml.cfg)"
rm -rf $R/data/hmgapi/mods/hw
# a mod that needs Wi-Fi and doesn't ask for it: the base state makes the chip available, so it installs
mkdir -p $R/data/hmgapi/mods/nw; printf '{"id": "nw", "version": "1.0.0", "system": {"features": ["hmgapi.wifi"]}, "feature_flags": ["com.hkmc.x.nw"]}\n' > $R/data/hmgapi/mods/nw/mod.json
eng plan
hasnt "a mod needing hmgapi.wifi on an unpowered unit: met by the base state" "nw: needs hmgapi.wifi" "$out"
# the owner turns it off (hmgapi.json): warned, back to stock
printf '{"base": false}\n' > $R/data/hmgapi/settings/hmgapi.json
eng plan
has "base off: warned" "WARNING: base state off" "$out"
has "... the mod needing Wi-Fi refused" "nw: needs hmgapi.wifi" "$out"
mkdir -p $R/data/hmgapi/mods/pw; printf '{"id": "pw", "version": "1.0.0", "system": {"features": ["hmgapi.wifi"]}, "wifi": {"projection": true}}\n' > $R/data/hmgapi/mods/pw/mod.json
eng plan
hasnt "... a mod asking only for the projection AP: not refused (the hotspot comes with it)" "pw: needs hmgapi.wifi" "$out"
rm -rf $R/data/hmgapi/mods/pw
rm -rf $R/data/hmgapi/mods/nw
eng apply
check "base off: applies" 0 $rc
check "... hotspot file gone" absent "$(md5 $HS)"
check "... client feature gone" absent "$(md5 $CL)"
check "... featurexml.cfg stock again" "$CFG" "$(md5 $R/system/onebin/cvev_us/featurexml.cfg)"
check "... state back" "" "$(grep persist.wifi.state $R/settings.txt)"
# with the base state off, home Wi-Fi's client feature comes and goes with its switch: an apply (and a restart)
touch $R/data/hmgapi/settings/allow/home_wifi
eng plan
has "base off, home Wi-Fi switched on: its client feature waits for Apply" "change   /system/etc/permissions/android.hardware.wifi.xml" "$out"
eng apply
has "... applied" '<feature name="android.hardware.wifi" />' "$(cat $CL 2>/dev/null)"
has "... with its keeper" "hmgapi wifi " "$(cat $R/data/hmgapi/state/services.txt)"
rm -f $R/data/hmgapi/settings/allow/home_wifi
eng apply
check "... off: the client feature gone again" absent "$(md5 $CL)"
rm -f $R/data/hmgapi/settings/hmgapi.json
# or the app's switch (hmgapid allow no_base_state)
mkdir -p $R/data/hmgapi/settings/allow; touch $R/data/hmgapi/settings/allow/no_base_state
eng plan
has "base off (app switch): warned" "WARNING: base state off" "$out"
rm -f $R/data/hmgapi/settings/allow/no_base_state
# a first install's apply with no gear reading (#626): refused before anything is published; the
# installer then publishes, so the vehicle service is there from the next start, and says the base
# state waits when its own lines are in the plan (install.sh reads them: keep the two alike)
printf '#!/bin/sh\nexit 69\n' > $T/hmgapid; chmod +x $T/hmgapid; export HMGAPI_HMGAPID=$T/hmgapid
rm -f $R/data/hmgapi/state/services.txt
eng apply
check "base state, no gear reading: refused" "76 absent" "$rc $(md5 $HS)"
has "... its own file in the plan" "change   /system/etc/permissions/com.hkmc.software.wifihotspot.xml [hmgapi] -> " "$out"
has "... its setting too" "setting  prop/persist.wifi.state = 3 [hmgapi]" "$out"
check "... nothing published" no "$([ -e $R/data/hmgapi/state/services.txt ] && echo yes || echo no)"
eng publish-state
check "... engine publish-state after it: works" 0 $rc
has "... the vehicle service listed" "hmgapi vehicle " "$(cat $R/data/hmgapi/state/services.txt)"
unset HMGAPI_HMGAPID
eng apply
check "base back on: applies" 0 $rc
check "... the same hotspot file again" "$HSB" "$(md5 $HS)"
# a car with the stock hotspot file (US builds): the file stays as it is, only its line is commented
eng restore
printf '<?xml version="1.0" encoding="utf-8"?>\n<permissions>\n<feature name="com.hkmc.software.wifihotspot"/>\n</permissions>\n' > $HS
HSM=$(md5 $HS)
eng apply
check "stock hotspot file: base applies" 0 $rc
check "... the stock file stays as it is" "$HSM" "$(md5 $HS)"
has "... the client feature" '<feature name="android.hardware.wifi" />' "$(cat $CL 2>/dev/null)"
# apply --own (an update's install): HMG-API's own change set only; the owner's pending mod changes
# (a new file, a live prop such as a USB configuration) wait for their Apply, said in one line
eng restore
mkdir -p $R/data/hmgapi/mods/pm1
printf '{"id": "pm1", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/pm1/mod.json
printf 'pm1 file\n' > $R/data/hmgapi/mods/pm1/p.txt
printf '{"changes": [{"type": "add", "path": "/system/etc/pm1.txt", "src": "p.txt", "stock": "absent"}, {"type": "prop", "key": "persist.pm1.usb", "value": "mtp"}]}\n' > $R/data/hmgapi/mods/pm1/patches.json
eng plan --own
check "plan --own: works" 0 $rc
has "... HMG-API's own change set in it" "[hmgapi]" "$out"
hasnt "... the mod's file not in it" "change   /system/etc/pm1.txt" "$out"
hasnt "... nor its prop" "setting  prop/persist.pm1.usb" "$out"
has "... each change that waits on a line" "waits    /system/etc/pm1.txt [pm1]" "$out"
has "... says what waits, in one line, and whose" "pending  2 changes to your mods wait for Apply in the HMG-API app: pm1" "$out"
eng apply --own
check "apply --own: applies" 0 $rc
has "... the base state in" '<feature name="android.hardware.wifi" />' "$(cat $CL 2>/dev/null)"
check "... the mod's file not written" absent "$(md5 $R/system/etc/pm1.txt)"
check "... nor its prop set" "" "$(grep persist.pm1.usb $R/settings.txt || true)"
has "... the pending line" "pending  2 changes to your mods wait for Apply" "$out"
eng plan
has "... the owner's Apply has them" "/system/etc/pm1.txt [pm1]" "$out"
has "... and the prop" "persist.pm1.usb = mtp [pm1]" "$out"
hasnt "... the base state applied already" "change   /system/etc/permissions/android.hardware.wifi.xml" "$out"
eng apply --own
has "nothing of HMG-API's own left: nothing to do" "nothing to do" "$out"
eng apply
check "the owner's Apply: the mod's changes" "$(md5 $R/data/hmgapi/mods/pm1/p.txt) persist.pm1.usb=mtp" "$(md5 $R/system/etc/pm1.txt) $(grep -o 'persist.pm1.usb=mtp' $R/settings.txt)"
eng apply --own
check "nothing pending: no pending line" "" "$(printf '%s\n' "$out" | grep '^pending' || true)"
# the mod removed: giving its changes back is the owner's Apply too
rm -rf $R/data/hmgapi/mods/pm1
eng apply --own
has "a removed mod: apply --own leaves its file" "pm1 file" "$(cat $R/system/etc/pm1.txt 2>/dev/null)"
has "... said as pending" "pending  2 changes to your mods wait" "$out"
eng apply
check "... the owner's Apply gives it back" absent "$(md5 $R/system/etc/pm1.txt)"
# a mod applied, then left out by the new engine (its "hmgapi" range): the file it shares with
# HMG-API's own (featurexml.cfg) is built from its changes as last applied, so its feature line stays
# commented out (the car would delete its permissions file at the next start); the line says why
FX=$R/system/onebin/cvev_us/featurexml.cfg
FXL='-/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml'
eng restore
printf '%s\n' "-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "$FXL" "-/system/etc/permissions/x.xml" > $FX
mkdir -p $R/data/hmgapi/mods/fx
printf '{"id": "fx", "version": "1.0.0", "feature_flags": ["com.hkmc.software.connectivity.carplay_wireless"]}\n' > $R/data/hmgapi/mods/fx/mod.json
eng apply
check "a mod with a feature flag: applies" 0 $rc
check "... its featurexml line commented" 1 "$(grep -cx "#$FXL" $FX)"
FXM=$(md5 $FX)
printf '{"id": "fx", "version": "1.0.0", "hmgapi": ">=9.0.0", "feature_flags": ["com.hkmc.software.connectivity.carplay_wireless"]}\n' > $R/data/hmgapi/mods/fx/mod.json
eng apply
check "... the new engine leaves it out: a full apply stops" 3 $rc
eng apply --own
check "... apply --own goes on" 0 $rc
check "... and keeps its featurexml line commented" 1 "$(grep -cx "#$FXL" $FX)"
check "... featurexml.cfg as it was" "$FXM" "$(md5 $FX)"
has "... names the mod and why" "wait for Apply in the HMG-API app: fx (can't apply now: needs HMG-API >=9.0.0" "$out"
hasnt "... its problem doesn't stop it" "nothing changed" "$out"
# turned off but not applied: the same
printf '{"id": "fx", "version": "1.0.0", "feature_flags": ["com.hkmc.software.connectivity.carplay_wireless"]}\n' > $R/data/hmgapi/mods/fx/mod.json
: > $R/data/hmgapi/mods/fx/.disabled
eng apply --own
check "a mod turned off, not applied: apply --own keeps its featurexml line" "0 $FXM" "$rc $(md5 $FX)"
has "... and says it waits" "waits    /system/onebin/cvev_us/featurexml.cfg [fx]" "$out"
has "... with the mod named" "wait for Apply in the HMG-API app: fx" "$out"
# a record from an older release (no "changes"): the same mods, built as now; another mod: the file waits whole
python3 -c "
import json,sys; p=sys.argv[1]; s=json.load(open(p))
for f in s['files'].values(): f.pop('changes', None)
json.dump(s, open(p,'w'))" $R/data/hmgapi/state/files.json
eng apply --own
check "an older record, a mod left out since: apply --own goes on" 0 $rc
check "... featurexml.cfg waits as it is" "$FXM" "$(md5 $FX)"
has "... said" "featurexml.cfg (recorded by an older release" "$out"
rm -f $R/data/hmgapi/mods/fx/.disabled
eng apply
check "... the owner's Apply: back as before" "0 $FXM" "$rc $(md5 $FX)"
rm -rf $R/data/hmgapi/mods/fx
eng apply
check "... removed and applied: its line live again" 1 "$(grep -cxe "$FXL" $FX)"
# a pending mod with a problem that names hmgapi.json (a refused prop) or can't be read at all (a
# missing src, a malformed change): its own problem, it waits; it never stops HMG-API's own
mkdir -p $R/data/hmgapi/mods/pp
printf '{"id": "pp", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/pp/mod.json
printf '{"changes": [{"type": "prop", "key": "persist.sys.dalvik.vm.lib", "value": "x"}]}\n' > $R/data/hmgapi/mods/pp/patches.json
printf '{"base": false}\n' > $R/data/hmgapi/settings/hmgapi.json
eng apply
printf '{}\n' > $R/data/hmgapi/settings/hmgapi.json
eng apply --own
check "a pending mod's refused prop (its text names hmgapi.json): apply --own goes on" 0 $rc
check "... the base state in" "$HSM present" "$(md5 $HS) $([ -f $CL ] && echo present)"
has "... names the mod and why" "pp (can't apply now: prop persist.sys.dalvik.vm.lib" "$out"
printf '{"changes": [{"type": "add", "path": "/system/etc/pp.txt", "src": "gone.txt", "stock": "absent"}]}\n' > $R/data/hmgapi/mods/pp/patches.json
eng apply --own
check "a pending mod's missing file: apply --own goes on" 0 $rc
has "... names it" "pp (can't apply now: " "$out"
check "... nothing of it written" absent "$(md5 $R/system/etc/pp.txt)"
printf '{"changes": ["not a change"]}\n' > $R/data/hmgapi/mods/pp/patches.json
eng apply --own
check "a pending mod's malformed change: apply --own goes on" 0 $rc
has "... names it" "pp (can't apply now: a change can't be read" "$out"
rm -rf $R/data/hmgapi/mods/pp
# a pending bind: left as it is, said as waiting, never "[applied now ...]"
mkdir -p $R/data/hmgapi/mods/pb/files
printf '{"id": "pb", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/pb/mod.json
printf 'x' > $R/data/hmgapi/mods/pb/files/x
printf '{"changes": [{"type": "bind", "src": "files/x", "target": "/sbin/adbd", "service": "adbd"}]}\n' > $R/data/hmgapi/mods/pb/patches.json
eng apply --own
check "a pending bind: apply --own goes on" 0 $rc
check "... the binds as they were" "" "$(cat $R/data/hmgapi/state/binds.txt 2>/dev/null)"
has "... said as waiting" "waits    bind /data/hmgapi/mods/pb/files/x over /sbin/adbd (service adbd) [pb]" "$out"
hasnt "... not as applied now" "applied now" "$out"
has "... counted" "pending  1 change to your mods waits for Apply in the HMG-API app: pb" "$out"
eng apply
check "... the owner's Apply binds it" "/data/hmgapi/mods/pb/files/x /sbin/adbd adbd" "$(cat $R/data/hmgapi/state/binds.txt)"
rm -rf $R/data/hmgapi/mods/pb
eng apply --own
has "... removed: the unbind waits" "waits    unbind /sbin/adbd [pb]" "$out"
check "... still bound" "/data/hmgapi/mods/pb/files/x /sbin/adbd adbd" "$(cat $R/data/hmgapi/state/binds.txt)"
eng apply
# HMG-API's own change set turned off since its last apply (base state off): what it had goes back
printf '{"base": false}\n' > $R/data/hmgapi/settings/hmgapi.json
eng apply --own
check "the base state turned off: apply --own gives HMG-API's own back" "0 absent" "$rc $(md5 $CL)"
printf '{}\n' > $R/data/hmgapi/settings/hmgapi.json
eng apply
# a mod's file changed outside HMG-API: taken as found and built again from the mod's changes as
# applied, so its record follows; an edit to the mod since then waits
printf 'stock line\n' > $R/system/etc/rb.conf
mkdir -p $R/data/hmgapi/mods/rb
printf '{"id": "rb", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/rb/mod.json
printf '{"changes": [{"type": "lines", "path": "/system/etc/rb.conf", "stock": "any", "add": ["rb one"]}]}\n' > $R/data/hmgapi/mods/rb/patches.json
eng apply
check "a mod's merge: applied" "stock line
rb one" "$(cat $R/system/etc/rb.conf)"
printf 'outside\n' >> $R/system/etc/rb.conf
printf '{"changes": [{"type": "lines", "path": "/system/etc/rb.conf", "stock": "any", "add": ["rb one", "rb two"]}]}\n' > $R/data/hmgapi/mods/rb/patches.json
eng apply --own
check "changed outside, the mod edited since: apply --own goes on" 0 $rc
hasnt "... the edit isn't in" "rb two" "$(cat $R/system/etc/rb.conf)"
has "... the outside change kept" "outside" "$(cat $R/system/etc/rb.conf)"
has "... the edit waits, named" "waits    /system/etc/rb.conf [rb]" "$out"
eng plan
hasnt "... the file settled: no rebase next time" "rebase   /system/etc/rb.conf" "$out"
has "... the owner's Apply has the edit" "update   /system/etc/rb.conf [rb]" "$out"
eng apply
has "... and makes it" "rb two" "$(cat $R/system/etc/rb.conf)"
rm -rf $R/data/hmgapi/mods/rb
eng apply
rm -f $R/system/etc/rb.conf
# a staged update (the automatic check's pending/): stays staged, named
mkdir -p $R/data/hmgapi/mods/su $R/data/hmgapi/pending/su
printf '{"id": "su", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/su/mod.json
printf '{"id": "su", "version": "1.1.0"}\n' > $R/data/hmgapi/pending/su/mod.json
eng apply --own
check "a staged update: apply --own leaves it staged" "0 1.0.0 1.1.0" "$rc $(grep -o '1\.[01]\.0' $R/data/hmgapi/mods/su/mod.json) $(grep -o '1\.[01]\.0' $R/data/hmgapi/pending/su/mod.json 2>/dev/null)"
has "... said" "waits    the update to su 1.1.0 [su]" "$out"
has "... counted" "pending  1 change to your mods waits for Apply in the HMG-API app: su" "$out"
rm -rf $R/data/hmgapi/mods/su $R/data/hmgapi/pending/su
# a waiting mod whose problem is on a file HMG-API's own change set builds too (a different client
# feature file): apply --own builds that file from HMG-API's changes as last applied, so the
# problem waits with the mod; a full apply stops on it
CLM=$(md5 $CL)
mkdir -p $R/data/hmgapi/mods/bw
printf '{"id": "bw", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/bw/mod.json
printf '<other/>\n' > $R/data/hmgapi/mods/bw/w.xml
printf '{"changes": [{"type": "add", "path": "/system/etc/permissions/android.hardware.wifi.xml", "src": "w.xml", "stock": "absent"}]}\n' > $R/data/hmgapi/mods/bw/patches.json
eng apply
check "a mod adding another client feature file: a full apply stops" 3 $rc
eng apply --own
check "... apply --own goes on, HMG-API's file as it was" "0 $CLM" "$rc $(md5 $CL)"
has "... the file waits, named" "waits    /system/etc/permissions/android.hardware.wifi.xml [bw]" "$out"
has "... the pending line says why" "bw (can't apply now: " "$(printf '%s\n' "$out" | grep '^pending')"
rm -rf $R/data/hmgapi/mods/bw
# HMG-API's own problem (its file changed outside, and can't be taken as found): apply --own stops
cp $CL $T/cl.keep
printf 'edited\n' > $CL
eng apply --own
check "HMG-API's own file changed outside: apply --own stops" 3 $rc
has "... saying why" "android.hardware.wifi.xml: changed outside HMG-API" "$out"
cp $T/cl.keep $CL
# a problem with the change it's about: counted once; a line break in its text doesn't cut the line
mkdir -p $R/data/hmgapi/mods/pc
printf '{"id": "pc", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/pc/mod.json
printf '{"changes": [{"type": "add", "path": "/system/etc/pc.txt", "src": "gone.txt", "stock": "absent"}]}\n' > $R/data/hmgapi/mods/pc/patches.json
eng apply --own
has "a pending mod's missing file and its problem: one change" "pending  1 change to your mods waits for Apply in the HMG-API app: pc (can't apply now: " "$out"
printf '{"changes": [{"type": "prop", "key": "persist.pc\\nx", "value": "1"}]}\n' > $R/data/hmgapi/mods/pc/patches.json
eng apply --own
has "a problem's text with a line break: on the pending line whole" "pc (can't apply now: prop persist.pc x: only persist.* properties" "$(printf '%s\n' "$out" | grep '^pending' || true)"
has "... and on its waits line" "waits    problem: pc: prop persist.pc x: only persist.*" "$out"
rm -rf $R/data/hmgapi/mods/pc
# a mod's prop given back to stock is the owner's Apply too (the settings HMG-API's own change set never had)
mkdir -p $R/data/hmgapi/mods/sr
printf '{"id": "sr", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/sr/mod.json
printf '{"changes": [{"type": "prop", "key": "persist.sr.x", "value": "on"}]}\n' > $R/data/hmgapi/mods/sr/patches.json
eng apply
rm -rf $R/data/hmgapi/mods/sr
eng apply --own
check "a removed mod's prop: apply --own leaves it set" "0 persist.sr.x=on" "$rc $(grep -o 'persist.sr.x=on' $R/settings.txt)"
has "... said as waiting" "waits    setting prop/persist.sr.x back to stock [sr]" "$out"
eng apply
check "... the owner's Apply gives it back" "" "$(grep -o 'persist.sr.x=on' $R/settings.txt || true)"
# a mod asking for what the base state gives (the client feature): the file stays the same, and its
# record names the mod, in an apply that changes something else and in one with nothing to do, so
# Apply settles it, and HMG-API's own change set turned off keeps the mod's file
WR() { python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))['files']['/system/etc/permissions/android.hardware.wifi.xml']['mods']))" $R/data/hmgapi/state/files.json; }
mkdir -p $R/data/hmgapi/mods/wc $R/data/hmgapi/mods/wd
printf '{"id": "wc", "version": "1.0.0", "wifi": {"client": true}}\n' > $R/data/hmgapi/mods/wc/mod.json
printf '{"changes": [{"type": "prop", "key": "persist.wc.x", "value": "1"}]}\n' > $R/data/hmgapi/mods/wc/patches.json
eng apply
check "a mod asking for the base state's client feature (and a prop): applies" "0 $CLM" "$rc $(md5 $CL)"
check "... the file's record names the mod" "wc hmgapi" "$(WR)"
printf '{"id": "wd", "version": "1.0.0", "wifi": {"client": true}}\n' > $R/data/hmgapi/mods/wd/mod.json
eng apply
has "another one, nothing else: nothing to do" "nothing to do" "$out"
check "... the record names it too" "wc wd hmgapi" "$(WR)"
eng apply --own
check "... then an update: nothing waits" "" "$(printf '%s\n' "$out" | grep -e '^pending' -e '^waits' || true)"
printf '{"base": false}\n' > $R/data/hmgapi/settings/hmgapi.json
eng apply --own
check "... the base state off, not applied: apply --own keeps the mods' file" "0 $CLM" "$rc $(md5 $CL)"
printf '{}\n' > $R/data/hmgapi/settings/hmgapi.json
rm -rf $R/data/hmgapi/mods/wc $R/data/hmgapi/mods/wd
eng apply
# the same mod never applied: the app's plan has only "same" lines, so it says there's nothing to
# change and runs no apply. An update's apply --own then takes the file as it is: nothing waits,
# and the record names the mod, with the base state on, turned off, and from an older record
# (alpha.1's: "mods" HMG-API's only, no "changes")
OLDREC() { python3 -c "
import json,sys; p=sys.argv[1]; s=json.load(open(p))
f=s['files']['/system/etc/permissions/android.hardware.wifi.xml']; f['mods']=['hmgapi']
if sys.argv[2]=='old': f.pop('changes', None)
json.dump(s, open(p,'w'))" $R/data/hmgapi/state/files.json $1; }
mkdir -p $R/data/hmgapi/mods/wn
printf '{"id": "wn", "version": "1.0.0", "wifi": {"client": true}}\n' > $R/data/hmgapi/mods/wn/mod.json
eng plan
hasnt "a mod asking only for the base state's file: the plan changes nothing" "change   " "$out"
eng apply --own
check "... then an update, no Apply between: nothing waits" "0 " "$rc $(printf '%s\n' "$out" | grep -e '^pending' -e '^waits' || true)"
check "... the record names the mod" "wn hmgapi" "$(WR)"
OLDREC new
printf '{"base": false}\n' > $R/data/hmgapi/settings/hmgapi.json
eng apply --own
check "... the base state turned off since: apply --own keeps the mod's file" "0 $CLM" "$rc $(md5 $CL)"
check "... nothing waits" "" "$(printf '%s\n' "$out" | grep -e '^pending' -e '^waits' || true)"
check "... the record names the mod alone" "wn" "$(WR)"
printf '{}\n' > $R/data/hmgapi/settings/hmgapi.json
OLDREC old
eng apply --own
check "... an older record: apply --own keeps the file, nothing waits" "0 $CLM " "$rc $(md5 $CL) $(printf '%s\n' "$out" | grep -e '^pending' -e '^waits' || true)"
check "... the record names the mod" "wn hmgapi" "$(WR)"
rm -rf $R/data/hmgapi/mods/wn
eng apply
# install.sh's mark (a full apply owed): only a full apply that goes through drops it
OWED=$R/data/hmgapi/state/full-apply-owed
: > $OWED
eng apply --own
check "the full-apply mark: kept by apply --own" "0 yes" "$rc $([ -f $OWED ] && echo yes)"
eng apply --trial
check "... and by apply --trial" "0 yes" "$rc $([ -f $OWED ] && echo yes)"
eng apply
check "... a full apply drops it" "0 no" "$rc $([ -f $OWED ] && echo yes || echo no)"
# what running apps see (state.json's mods): each change publishes it when it's made, so apply
# --own publishes the same again, a pending install and a mod turned off included
mkdir -p $R/data/hmgapi/mods/ls1 $R/data/hmgapi/mods/ls2
printf '{"id": "ls1", "version": "1.0.0", "apps": [{"package": "x.ls1"}]}\n' > $R/data/hmgapi/mods/ls1/mod.json
printf '{"id": "ls2", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/ls2/mod.json
printf '{"changes": [{"type": "prop", "key": "persist.ls2.x", "value": "1"}]}\n' > $R/data/hmgapi/mods/ls2/patches.json
eng apply
: > $R/data/hmgapi/mods/ls2/.disabled
mkdir -p $R/data/hmgapi/mods/ls3; printf '{"id": "ls3", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/ls3/mod.json
eng publish-state
STM() { python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1]))['mods'], sort_keys=True))" $R/data/hmgapi/public/state.json; }
BEFORE=$(STM)
eng apply --own
check "apply --own: the mods' part of state.json as before" "$BEFORE" "$(STM)"
rm -rf $R/data/hmgapi/mods/ls1 $R/data/hmgapi/mods/ls2 $R/data/hmgapi/mods/ls3
eng restore
printf '%s\n' "-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "-/system/etc/permissions/x.xml" > $FX
# uninstall: everything back to stock
eng restore
check "restore: hotspot file stock" "$HSM" "$(md5 $HS)"
check "... client feature gone" absent "$(md5 $CL)"
check "... featurexml.cfg stock" "$CFG" "$(md5 $R/system/onebin/cvev_us/featurexml.cfg)"
check "... state back" "" "$(grep persist.wifi.state $R/settings.txt)"
# leave the unit as the later tests expect: no Wi-Fi pieces, no base state
rm -rf $R/system/wifi $R/system/bin/hostapd $HS $R/system/etc/permissions/com.hkmc.software.wifi.module.xml $R/data/hmgapi/state $R/data/hmgapi/stock

# ---- one engine run at a time (rc.5: the app's two plans after a USB install raced on .features/*.tmp)
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
mkdir -p $R/data/hmgapi/mods/wa $R/data/hmgapi/state
printf '{"id": "wa", "version": "1.0.0", "wifi": {"client": true}}\n' > $R/data/hmgapi/mods/wa/mod.json
python3 -c '
import fcntl, os, sys, time
f = open(sys.argv[1], "a+"); fcntl.lockf(f, fcntl.LOCK_EX); f.truncate(0); f.write("apply 999\n"); f.flush()
open(sys.argv[2], "w").close(); time.sleep(60)' $R/data/hmgapi/state/engine.lock $T/held &
holder=$!
while [ ! -f $T/held ]; do sleep 0.1; done
export HMGAPI_LOCK_WAIT=1
eng plan
check "lock held elsewhere: the run gives up" 4 $rc
has "... saying who holds it" "busy: another engine run (apply 999)" "$out"
eng status
hasnt "status doesn't wait for the lock" "busy:" "$out"
export HMGAPI_ENGINE_LOCKED=1
eng plan
check "a child of the holder's run passes through" 0 $rc
unset HMGAPI_ENGINE_LOCKED HMGAPI_LOCK_WAIT
kill $holder; wait $holder 2>/dev/null || true
for i in 1 2 3; do
    rm -rf $R/data/hmgapi/mods/wa/.features
    for j in 1 2 3; do
        (HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
            HMGAPI_LPATCH=$REPO/out/lpatch-host java -cp "$CP" hmgapi.engine.Engine plan > $T/race.$j 2>&1; echo $? >> $T/race.$j) &
    done
    wait
    for j in 1 2 3; do
        r=$(cat $T/race.$j)
        case "$r" in *"engine error"*|*busy:*) echo "FAIL  three plans at once on a fresh mod (round $i): $r"; fail=1 ;; esac
    done
done
echo "ok    three plans at once on a fresh mod, three rounds"
check "... the feature file written once, no .tmp left" "android.hardware.wifi.xml" "$(ls -A $R/data/hmgapi/mods/wa/.features)"

# ---- no apply while an HMG-API install or uninstall runs (install/common/lib.sh, install_lock):
# /dev/.hmgapi-install names it. $R/proc: the processes there are; self is this engine run, whose
# parent is 70
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
printf '{"base": false}\n' > $R/data/hmgapi/settings/hmgapi.json
mod lk 1.0.0 '' '{"type": "props", "path": "/system/build.prop", "set": {"persist.ium.support": "lk"}, "stock": "any"}'
L=$R/dev/.hmgapi-install; P=$R/proc
proc() { mkdir -p "$P/$1"; printf "$3" > "$P/$1/cmdline"; echo "$1 ($4) S $2 1 1 0" > "$P/$1/stat"; }   # <pid> <ppid> <cmdline> <name>
mkdir -p $L; echo 4242 > $L/pid
proc self 70 'app_process\0/system/bin\0hmgapi.engine.Engine\0apply\0' 'main) S 4242 ('
proc 70 1 '/system/bin/hmgapid\0daemon\0' hmgapid
proc 1 0 '/init\0' init
proc 4242 1 '/system/bin/sh\0/data/hmgapi/uninstall.sh\0--purge\0' sh
BP=$(md5 $R/system/build.prop)
eng apply
check "an uninstall running: apply refused" 77 $rc
has "... saying so" "refused: an HMG-API install or uninstall is running (pid 4242)" "$out"
has "... and what to do" "Nothing was changed. Wait for it to finish, then apply again." "$out"
check "... nothing changed" "$BP" "$(md5 $R/system/build.prop)"
eng apply --gear-unknown-ok --force
check "... no argument gets past it" 77 $rc
eng plan
check "... plan still answers" 0 $rc
proc 4242 1 'sh\0/data/local/tmp/hmgapi-usb/install.sh\0/data/local/tmp/hmgapi-usb\0' sh
eng apply
check "an install running: refused too" 77 $rc
# what holds nothing up: a lock whose holder has ended, whose pid is another process, or with no pid
rm -r $P/4242; eng apply
check "a lock whose holder has ended: applies" "0 persist.ium.support=lk" "$rc $(grep persist.ium.support $R/system/build.prop)"
eng restore
proc 4242 1 '/system/bin/surfaceflinger\0' surfaceflinger; eng apply
check "... whose pid is another process now: applies" "0 persist.ium.support=lk" "$rc $(grep persist.ium.support $R/system/build.prop)"
eng restore
rm $L/pid; eng apply
check "... with no pid (cut off right after it was taken): applies" "0 persist.ium.support=lk" "$rc $(grep persist.ium.support $R/system/build.prop)"
# the uninstall's own restore runs through hmgapid's daemon, so it doesn't descend from it
echo 4242 > $L/pid; proc 4242 1 '/system/bin/sh\0/data/hmgapi/uninstall.sh\0' sh
eng restore
check "an uninstall running: its restore goes through" "0 $BP" "$rc $(md5 $R/system/build.prop)"
# install.sh's own apply, started by the install itself (through a subshell)
proc 70 71 '/system/bin/sh\0/data/x/install.sh\0' sh; proc 71 4242 '/system/bin/sh\0/data/x/install.sh\0' 'a b) S 1 ('
eng apply
check "the install's own apply goes through" "0 persist.ium.support=lk" "$rc $(grep persist.ium.support $R/system/build.prop)"
eng restore
proc 70 1 '/system/bin/hmgapid\0daemon\0' hmgapid
# an apply that waited for the uninstall's restore (state/engine.lock) sees it once it has the lock
rm -r $L; rm -f $T/held
python3 -c '
import fcntl, os, sys, time
f = open(sys.argv[1], "a+"); fcntl.lockf(f, fcntl.LOCK_EX)
open(sys.argv[2], "w").close(); time.sleep(3); os.mkdir(sys.argv[3]); open(sys.argv[3] + "/pid", "w").write("4242\n")' $R/data/hmgapi/state/engine.lock $T/held $L &
holder=$!
while [ ! -f $T/held ]; do sleep 0.1; done
HMGAPI_LOCK_WAIT=60; export HMGAPI_LOCK_WAIT; eng apply; unset HMGAPI_LOCK_WAIT
wait $holder || true
check "an apply that waited for another run's lock: refused if an uninstall runs by then" "77 $BP" "$rc $(md5 $R/system/build.prop)"
# one that started while the apply was planning (here: while it asked for the gear, right before it changes files)
rm -r $L
printf '#!/bin/sh\nmkdir -p "%s"; echo 4242 > "%s/pid"; echo "gear.park 1"\n' "$L" "$L" > $T/hm-lock; chmod +x $T/hm-lock
HMGAPI_HMGAPID=$T/hm-lock; export HMGAPI_HMGAPID; eng apply; unset HMGAPI_HMGAPID
check "an install that started while the apply planned: refused before any change" "77 $BP" "$rc $(md5 $R/system/build.prop)"
rm -rf $L $P $T/hm-lock
# the real thing, where there's a /proc: a script named install.sh that holds the lock
if [ -r /proc/self/stat ]; then
    ln -s /proc $P; mkdir -p $T/inst
    cat > $T/inst/install.sh <<EOF
mkdir -p $L; echo \$\$ > $L/pid
if [ "\$1" = own ]; then r=\$("\$2" 2>&1); echo "\$?"; rm -r $L; else sleep 60 > /dev/null 2>&1; fi
EOF
    cat > $T/inst/apply <<EOF
#!/bin/sh
HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us HMGAPI_LPATCH=$REPO/out/lpatch-host java -cp $CP hmgapi.engine.Engine apply
EOF
    chmod +x $T/inst/apply
    check "real processes: an install's own apply goes through" 0 "$(sh $T/inst/install.sh own $T/inst/apply)"
    eng restore
    sh $T/inst/install.sh wait & holder=$!
    while [ ! -s $L/pid ]; do sleep 0.1; done
    eng apply
    check "... another's is refused" 77 $rc
    kill -9 $holder; wait $holder 2>/dev/null || true
    eng apply
    check "... and applies once that one was killed, its lock left" 0 $rc
    eng restore; rm -rf $L; rm -f $P
else
    echo "skip  no apply during an install, with real processes (no /proc here)"
fi
rm -f $R/data/hmgapi/settings/hmgapi.json

# ---- a failed apply: rolled back in the same run; a cut-off one: by recover. Apps held while
# their files change are journaled first and always started again; modes, owners, labels kept.
# Off the unit, owners and labels live in $R/meta.txt (FileMeta), the mode is the file's own.
rm -rf $R/data/hmgapi/mods/* $R/data/hmgapi/state $R/data/hmgapi/stock
check "app stock before" "$STOCK_APK $STOCK_ODEX" "$(md5 $R/system/app/Test.apk) $(md5 $R/system/app/Test.odex)"
mkdir -p $R/system/bin $R/system/framework $R/data/system
# framework-res.apk is boot-critical: the owner's override lets this test change it (Android is never stopped)
printf '{"overrides": {"allow_critical": ["/system/framework/framework-res.apk"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
. core/runtime/test-meta.sh
for f in lib/a.so lib/z.so bin/racoon framework/framework-res.apk app/Pers.apk app/Off.apk app/Two.apk; do
    head -c 4096 /dev/urandom > $R/system/$f; head -c 4096 /dev/urandom > $T/m/$(basename $f).new
done
chmod 640 $R/system/lib/a.so; chmod 644 $R/system/lib/z.so; chmod 755 $R/system/bin/racoon
printf '%s\n' "/system/lib/a.so 1000 1000 u:object_r:system_file:s0" "/system/bin/racoon 0 2000 u:object_r:racoon_exec:s0" > $R/meta.txt
cp -p $R/meta.txt $T/meta.stock
OWN_A=$(own /system/lib/a.so); OWN_Z=$(own /system/lib/z.so); OWN_N=$(own /system/bin/racoon)
check "stock modes and owners set up" "640 1000 1000 u:object_r:system_file:s0|644 0 0 -|755 0 2000 u:object_r:racoon_exec:s0" "$OWN_A|$OWN_Z|$OWN_N"
sums() { for f in lib/a.so lib/z.so bin/racoon app/Test.apk app/Test.odex framework/framework-res.apk app/Pers.apk app/Off.apk app/Two.apk; do md5 $R/system/$f; done | tr '\n' ' '; }
STOCK_ALL=$(sums)
# a package manager: Test.apk's and Two.apk's apps run (PM_REFUSE names one it won't stop), Off.apk's is off already, Pers.apk's is persistent, framework-res is android
cat > $T/pm <<EOF
#!/bin/sh
echo "\$*" >> $T/pm.calls
case "\$1 \$2" in
    "list packages") if [ "\$3" = -f ]; then cat $T/pm.pkgs; else sed 's/^/package:/' $T/pm.off; fi ;;
    "disable "*) if [ "\$2" = "\$PM_REFUSE" ]; then echo "Error: refused"; exit 1; fi
                 echo "\$2" >> $T/pm.off; echo "Package \$2 new state: disabled" ;;
    "enable "*) grep -vx "\$2" $T/pm.off > $T/pm.off.n || true; mv $T/pm.off.n $T/pm.off; echo "Package \$2 new state: enabled" ;;
esac
EOF
chmod +x $T/pm
printf 'package:%s\n' /system/app/Test.apk=com.test.app /system/app/Two.apk=com.test.two /system/app/Off.apk=com.test.off /system/app/Pers.apk=com.test.pers \
    /system/framework/framework-res.apk=android > $T/pm.pkgs
cat > $R/data/system/packages.xml <<'X'
<packages>
<package name="android" codePath="/system/framework/framework-res.apk" nativeLibraryPath="/data/app-lib/framework-res" flags="573005" ft="1" version="19" sharedUserId="1000">
<package name="com.test.app" codePath="/system/app/Test.apk" nativeLibraryPath="/data/app-lib/Test" flags="572997" ft="1" version="1" userId="10010">
<package name="com.test.two" codePath="/system/app/Two.apk" flags="572997" ft="1" version="1" userId="10013">
<package name="com.test.off" codePath="/system/app/Off.apk" flags="572997" ft="1" version="1" userId="10011">
<package name="com.test.pers" codePath="/system/app/Pers.apk" flags="573005" ft="1" version="1" userId="10012">
<updated-package name="com.test.app" codePath="/system/app/Test.apk" flags="8" ft="1" version="1" />
</packages>
X
pmreset() { echo com.test.off > $T/pm.off; rm -f $T/pm.calls; }
# engf "<step>:<path> ...": eng with those steps failing (Engine.testFail); exported and unset again, since
# sh keeps a variable put before a function call
engf() { HMGAPI_TEST_FAIL=$1; export HMGAPI_TEST_FAIL; shift; eng "$@"; unset HMGAPI_TEST_FAIL; }
pmreset
export HMGAPI_PM=$T/pm HMGAPI_PROPS="sys.boot_completed=1"
mod rb 1.0.0 '' '
  {"type": "add", "path": "/system/lib/a.so", "src": "a.so.new", "stock": "any"},
  {"type": "add", "path": "/system/lib/z.so", "src": "z.so.new", "stock": "any"},
  {"type": "add", "path": "/system/bin/racoon", "src": "racoon.new", "stock": "any", "mode": "755"},
  {"type": "app", "path": "/system/app/Test.apk", "delta": "Test.lpd"},
  {"type": "add", "path": "/system/framework/framework-res.apk", "src": "framework-res.apk.new", "stock": "any"},
  {"type": "add", "path": "/system/app/Pers.apk", "src": "Pers.apk.new", "stock": "any"},
  {"type": "add", "path": "/system/app/Off.apk", "src": "Off.apk.new", "stock": "any"},
  {"type": "add", "path": "/system/app/Two.apk", "src": "Two.apk.new", "stock": "any"}'
cp $T/m/*.new $T/m/Test.lpd $R/data/hmgapi/mods/rb/
J=$R/data/hmgapi/state/journal.json; HELD=$R/data/hmgapi/state/held.txt
left() { find $R/system -name '*.hmgapi-new' | tr '\n' ' '; }
allstock() {   # allstock <what>: every file, mode, owner and label as before, nothing left over, apps as before
    check "$1: every file as it was" "$STOCK_ALL" "$(sums)"
    check "$1: modes, owners, labels as they were" "$OWN_A|$OWN_Z|$OWN_N" "$(own /system/lib/a.so)|$(own /system/lib/z.so)|$(own /system/bin/racoon)"
    check "$1: no journal, no prev/, no held list, no temp files" "no no no " "$([ -f $J ] && echo yes || echo no) $([ -d $R/data/hmgapi/state/prev ] && echo yes || echo no) $([ -f $HELD ] && echo yes || echo no) $(left)"
    check "$1: the apps it held started again; the one off before still off" "com.test.off" "$(cat $T/pm.off)"
}

engf "swap:/system/lib/z.so" apply
check "a swap failing part-way (a.so written, z.so not): the apply fails" 1 $rc
has "... saying why" "apply failed: java.io.IOException: test: swap fails at /system/lib/z.so" "$out"
has "... rolled back in the same run, last written first" "rolled back /system/lib/a.so" "$out"
has "... all of it" "rolled back: every file is as it was before this apply" "$out"
allstock "swap failure"
has "... the app was stopped first, then started again" "disable com.test.app|" "$(tr '\n' '|' < $T/pm.calls)"
hasnt "... Android itself (framework-res.apk) never stopped" "disable android" "$(cat $T/pm.calls)"
hasnt "... nor a persistent app" "disable com.test.pers" "$(cat $T/pm.calls)"
hasnt "... nor one that was off already (or started)" "com.test.off" "$(grep -v '^list' $T/pm.calls)"
has "... said" "note     com.test.pers keeps running while /system/app/Pers.apk changes (persistent)" "$out"
check "... no record of the failed apply" "" "$(grep -o 'a\.so' $R/data/hmgapi/state/files.json 2>/dev/null || true)"
eng plan
check "... other commands aren't refused after it" 0 $rc

pmreset
engf "dexopt:/system/app/Test.apk" apply
check "dexopt failing (the odex deleted already): the apply fails" 1 $rc
allstock "dexopt failure"
check "... the odex back" "$STOCK_ODEX" "$(md5 $R/system/app/Test.odex)"

pmreset
engf "put:/system/lib/z.so" apply
check "a copy failing: the apply fails" 1 $rc
allstock "copy failure (its temp file deleted)"

pmreset
engf "remount:rw" apply
check "remount rw failing: the apply fails" 1 $rc
allstock "remount failure"
hasnt "... nothing had changed, so nothing rolled back" "rolled back /system" "$out"

# pm throwing at the second app it stops: the first, off already, is still started again
pmreset
engf "disable:com.test.two" apply
check "pm failing at the second app: the apply fails" 1 $rc
has "... saying why" "apply failed: java.io.IOException: test: disable fails at com.test.two" "$out"
allstock "pm failing mid-hold"
has "... the first app stopped, then started again" "disable com.test.app|enable com.test.app|" "$(grep -v '^list' $T/pm.calls | tr '\n' '|')"

# pm refusing to stop an app: it keeps running (as before), isn't listed as held, isn't started "again"
pmreset
PM_REFUSE=com.test.two; export PM_REFUSE
engf "swap:/system/lib/z.so" apply
unset PM_REFUSE
check "pm refusing one app (then a swap failing): the apply fails" 1 $rc
has "... the refusal said" "WARNING: couldn't stop com.test.two (Error: refused); it keeps running while its files change" "$out"
has "... only the app that stopped listed" "stopped  [com.test.app] while their files change" "$out"
hasnt "... nor started again" "enable com.test.two" "$(cat $T/pm.calls)"
allstock "pm refusing an app"

# pm failing as an app starts again: the apply's own failure is what's said, the other app starts,
# the one that didn't stays in held.txt for release-held
pmreset
engf "swap:/system/lib/z.so enable:com.test.app" apply
check "pm failing at release: the apply fails" 1 $rc
has "... with its own reason" "apply failed: java.io.IOException: test: swap fails at /system/lib/z.so" "$out"
has "... rolled back" "rolled back: every file is as it was before this apply" "$out"
has "... the other app started" "started  [com.test.two] again" "$out"
check "... the one that didn't: in held.txt, still off" "com.test.app|com.test.app com.test.off" "$(cat $HELD)|$(sort $T/pm.off | tr '\n' ' ' | sed 's/ $//')"
eng release-held
check "... release-held starts it" 0 $rc
allstock "pm failing at release, then release-held"

# a power cut (or a killed engine) in the middle: a.so new, z.so stock, the app off
pmreset
engf "halt:/system/lib/z.so" apply
check "cut off mid-swap: the journal stays" yes "$([ -f $J ] && echo yes)"
check "... a.so new, z.so stock" "$(md5 $T/m/a.so.new) $(md5 $R/data/hmgapi/state/prev/_system_lib_z.so)" "$(md5 $R/system/lib/a.so) $(md5 $R/system/lib/z.so)"
check "... the held apps journaled before they were stopped, and still off" "com.test.app com.test.two|com.test.app com.test.two" "$(tr '\n' ' ' < $HELD | sed 's/ $//')|$(python3 -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))["held"]))' $J)"
has "... (off in the package manager)" "com.test.app" "$(cat $T/pm.off)"
eng plan
check "... other commands wait for recover" 1 $rc
eng status
has "... status names the held apps" "held     [com.test.app, com.test.two]" "$out"
export HMGAPI_PROPS=""   # recover at boot runs before Android is up
eng recover
check "recover before Android is up" 0 $rc
has "... rolled back" "unfinished apply rolled back" "$out"
check "... files, modes, owners back" "$STOCK_ALL|$OWN_A|$OWN_Z|$OWN_N" "$(sums)|$(own /system/lib/a.so)|$(own /system/lib/z.so)|$(own /system/bin/racoon)"
has "... the app left for boot.sh" "start again once Android is up (boot.sh: engine release-held)" "$out"
check "... still in held.txt" "com.test.app com.test.two" "$(tr '\n' ' ' < $HELD | sed 's/ $//')"
eng release-held
check "release-held with Android not up: waits" 1 $rc
export HMGAPI_PROPS="sys.boot_completed=1"
eng release-held
check "release-held once Android is up" 0 $rc
allstock "power cut, then recover and release-held"

# the rollback fails too: the journal stays, the apps stay off with their files half-changed, recover finishes later
pmreset
engf "swap:/system/lib/z.so rollback:/system/lib/a.so" apply
check "a rollback that fails too: the apply fails" 1 $rc
has "... said" "NOT rolled back: [/system/lib/a.so (test: rollback fails at /system/lib/a.so)]" "$out"
check "... the journal kept" yes "$([ -f $J ] && echo yes)"
has "... the app stays off" "com.test.app" "$(cat $T/pm.off)"
eng release-held
check "... release-held won't start it over half-changed files" 1 $rc
eng recover
check "... recover finishes it" 0 $rc
allstock "failed rollback, then recover"

# a good apply: modes and owners kept, a mod's mode used, stock ones recorded; restore puts them back
pmreset
eng apply
check "apply" 0 $rc
check "a file with no mode keeps its stock mode, owner and label" "$OWN_A" "$(own /system/lib/a.so)"
check "racoon: the mod's mode, the stock owner and label" "$OWN_N" "$(own /system/bin/racoon)"
check "the held app started again" "com.test.off" "$(cat $T/pm.off)"
check "no held list left" no "$([ -f $HELD ] && echo yes || echo no)"
check "stock modes recorded" "640 1000 1000 u:object_r:system_file:s0" "$(python3 -c 'import json, sys; m = json.load(open(sys.argv[1]))["files"]["/system/lib/a.so"]["stockMeta"]["/system/lib/a.so"]; print(m["mode"], m["uid"], m["gid"], m["context"])' $R/data/hmgapi/state/files.json)"
eng restore
check "restore" 0 $rc
check "restore: files, modes, owners, labels stock" "$STOCK_ALL|$OWN_A|$OWN_Z|$OWN_N" "$(sums)|$(own /system/lib/a.so)|$(own /system/lib/z.so)|$(own /system/bin/racoon)"
# a record from before modes were kept, and racoon as that HMG-API wrote it (644 0:0): restore uses /system/bin's 755 0:2000
eng apply
python3 - $R/data/hmgapi/state/files.json <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
for f in s["files"].values(): f.pop("stockMeta", None)
json.dump(s, open(sys.argv[1], "w"))
PY
chmod 644 $R/system/bin/racoon; sed -i.bak '/^\/system\/bin\/racoon /d' $R/meta.txt
eng restore
check "restore of an old record: /system/bin's defaults" "755 0 2000 -" "$(own /system/bin/racoon)"
unset HMGAPI_PM HMGAPI_PROPS
exit $fail
