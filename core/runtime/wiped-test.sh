#!/bin/sh
# Off-car test of the engine after a factory reset (#625): /data is wiped, and with it HMG-API's
# record and stock copies, while what it and mods changed stays on /system. install.sh finds that
# (install/common/lib.sh, hmgapi_record_lost: install-test.sh) and leaves state/record-lost; here
# it's made by hand. Needs a JDK, python3 and out/lpatch-host (./build.sh lpatch).
set -e
cd "$(dirname "$0")/../.."
REPO=$PWD
[ -x out/lpatch-host ] || { echo "run ./build.sh lpatch first"; exit 1; }
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root; D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
md5() { [ -f "$1" ] && md5sum "$1" | cut -d' ' -f1 || echo absent; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
        HMGAPI_LPATCH=$REPO/out/lpatch-host java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }
line() { printf '%s\n' "$out" | grep -F -- "$1" || true; }   # the output's lines with this in them

PM=/system/etc/permissions
HS=$PM/com.hkmc.software.wifihotspot.xml; CL=$PM/android.hardware.wifi.xml; CFG=/system/onebin/cvev_us/featurexml.cfg
EV=$PM/com.hkmc.hardware.ev.xml
own() { printf '<permissions>\n    <feature name="%s" />\n</permissions>\n' "$1"; }   # the bytes HMG-API writes
unit() {   # a stock head unit with Wi-Fi and no hotspot file; the base state is on by default
    rm -rf $R
    mkdir -p $R$PM $R/system/onebin/cvev_us $R/system/wifi $R/system/bin $R/system/lib $D/mods $D/settings
    printf 'ro.build.product=CVEV.USA.0000.V015\n' > $R/system/build.prop
    printf '%s\n' "-$HS" "-$PM/x.xml" > $R$CFG
    printf ko > $R/system/wifi/bcmdhd.ko; printf fw > $R/system/wifi/fw_bcmdhd.bin; printf hostapd > $R/system/bin/hostapd
    printf '<permissions>\n<feature name="com.hkmc.software.wifi.module"/>\n</permissions>\n' > $R$PM/com.hkmc.software.wifi.module.xml
    printf 'stock library' > $R/system/lib/liba.so; LIB=$(md5 $R/system/lib/liba.so)
    own com.hkmc.hardware.ev > $R$EV   # stock builds ship this one with the bytes HMG-API writes
    CFGSTOCK=$(md5 $R$CFG); EVSTOCK=$(md5 $R$EV)
}
wipe() { rm -rf $R/data; mkdir -p $D/state $D/mods $D/settings; }   # a factory reset, and HMG-API's folder new
lost() { echo found > $D/state/record-lost; }                      # what install.sh leaves then
wifimod() { mkdir -p $D/mods/$1; printf '{"id": "%s", "version": "1.0.0", "wifi": {"hotspot": true, "client": true}}\n' "$1" > $D/mods/$1/mod.json; }

# ---- the base state alone: its feature files are known by their bytes, featurexml.cfg isn't vouched for
unit
eng apply
check "base state: applies" 0 $rc
CFGEDIT=$(md5 $R$CFG)
wipe; lost
eng apply
check "wiped, applied again: applies" 0 $rc
has "... the hotspot file is known as HMG-API's own" "note     $HS: HMG-API's own feature file from before /data was wiped" "$out"
has "... featurexml.cfg: warned" "WARNING: $CFG: /data was wiped while HMG-API was on /system, so this file may still have changes from before" "$out"
has "... saying what puts it back" "installing the head unit's own firmware again (the same version, by USB) puts every /system file back" "$(line "WARNING: $CFG")"
eng status
has "... status: the feature file's stock is that it isn't there" "$HS [hmgapi] stock absent" "$out"
has "... status: featurexml.cfg as found, maybe not stock" "$CFG [hmgapi] stock $CFGEDIT (as found, maybe not stock)" "$out"
wifimod hw
eng apply
check "... a mod asking the same: applies, shared" 0 $rc
eng apply
hasnt "... said once, not at every apply" "WARNING: $CFG" "$out"
rm -rf $D/mods/hw; eng apply
eng restore
check "... restore: goes on" 0 $rc
check "... HMG-API's own feature files are gone" "absent absent" "$(md5 $R$HS) $(md5 $R$CL)"
hasnt "... never says featurexml.cfg is stock" "restore  $CFG (stock)" "$out"
has "... but as found" "restore  $CFG (as found, maybe not stock: installing the head unit's own firmware again" "$out"
check "... and it's as found" "$CFGEDIT" "$(md5 $R$CFG)"

# ---- a stock feature file with the very bytes HMG-API writes: never HMG-API's, wiped or not
evmod() { mkdir -p $D/mods/ev; printf '{"id": "ev", "version": "1.0.0", "feature_flags": ["com.hkmc.hardware.ev"]}\n' > $D/mods/ev/mod.json; }
unit; evmod
eng apply
check "a mod asking a feature the car has: applies" 0 $rc
rm -rf $D/mods/ev; eng restore
has "... restore: the car's file is stock" "restore  $EV (stock)" "$out"
check "... and stays" "$EVSTOCK" "$(md5 $R$EV)"
unit; eng apply; wipe; lost; evmod
eng apply
check "wiped, a mod asking a feature the car has: applies" 0 $rc
hasnt "... the car's file isn't taken for HMG-API's" "note     $EV" "$out"
rm -rf $D/mods/ev; eng restore
check "... restore: the car's file stays" "0 $EVSTOCK" "$rc $(md5 $R$EV)"
has "... as found" "restore  $EV (as found, maybe not stock" "$out"

# ---- the same bytes with no sign that HMG-API was here before: the firmware's, for all it knows, so they stay
unit
own com.hkmc.software.wifihotspot > $R$HS; OWN=$(md5 $R$HS)
eng apply
check "firmware with the very same hotspot file: applies" 0 $rc
eng status
has "... it's the stock file" "$HS [hmgapi] stock $OWN," "$out"
# engine-7: two that ask the same feature, over a file that was there: shared, not a conflict
wifimod hw; wifimod hx
eng apply
check "... two mods asking the same: no conflict" 0 $rc
hasnt "... said nowhere" "conflict" "$out"
rm -rf $D/mods/hw $D/mods/hx
eng restore
check "... restore: goes on" 0 $rc
check "... the file stays, never deleted" "$OWN" "$(md5 $R$HS)"
hasnt "... and isn't called stock" "restore  $HS (stock)" "$out"
check "... featurexml.cfg is stock" "$CFGSTOCK" "$(md5 $R$CFG)"
has "... and called so" "restore  $CFG (stock)" "$out"

# ---- adds over a stock file that differ still conflict
unit
printf 'stock\n' > $R/system/etc/a.cfg
for m in ma mb; do
    mkdir -p $D/mods/$m; printf '{"id": "%s", "version": "1.0.0"}\n' $m > $D/mods/$m/mod.json
    printf '{"changes": [{"type": "add", "path": "/system/etc/a.cfg", "src": "a.cfg", "stock": "any"}]}\n' > $D/mods/$m/patches.json
    printf 'new\n' > $D/mods/$m/a.cfg
done
eng apply
check "two mods replacing a stock file with the same bytes: shared" "0 new" "$rc $(cat $R/system/etc/a.cfg)"
printf 'other\n' > $D/mods/mb/a.cfg
eng apply
check "... with other bytes: refused" 3 $rc
has "... a conflict" "conflict: /system/etc/a.cfg" "$out"
check "... nothing changed" new "$(cat $R/system/etc/a.cfg)"
rm -rf $D/mods/ma $D/mods/mb; eng restore
check "... restore: stock" "0 stock" "$rc $(cat $R/system/etc/a.cfg)"

# ---- a mod's own files from before the wipe: refused, saying why and what helps, never taken for stock
unit
mkmod() {
    mkdir -p $D/mods/mc; printf '{"id": "mc", "version": "1.0.0"}\n' > $D/mods/mc/mod.json
    printf '{"changes": [{"type": "add", "path": "/system/lib/libmc.so", "src": "mc.so", "mode": "644"}, {"type": "add", "path": "/system/lib/liba.so", "src": "a.so", "stock": "%s"}]}\n' "$LIB" > $D/mods/mc/patches.json
    printf 'mc' > $D/mods/mc/mc.so; printf 'changed library' > $D/mods/mc/a.so
}
mkmod
eng apply
check "a mod with a new file and a changed one: applies" 0 $rc
wipe; lost; mkmod
eng apply
check "wiped, the mod again: refused" 3 $rc
has "... the added file: the wipe named" "/system/lib/libmc.so: already on the head unit" "$(line "/data was wiped (a factory reset?) while HMG-API was on /system")"
has "... the changed file too" "/system/lib/liba.so: already on the head unit" "$(line "/data was wiped (a factory reset?) while HMG-API was on /system")"
has "... and what puts it right" "puts every /system file back, then install HMG-API again" "$out"
hasnt "... not blamed on NEMESIS" "NEMESIS" "$out"
hasnt "... nor offered as stock" "accept_baseline" "$out"
# ... with the stock file back it's vouched for: the mod says which md5 is stock
rm -f $R/system/lib/libmc.so; printf 'stock library' > $R/system/lib/liba.so
eng apply
check "... stock files back: applies" 0 $rc
eng status
has "... a stock the mod names is vouched for" "/system/lib/liba.so [mc] stock $LIB, expected" "$out"
rm -rf $D/mods/mc; eng restore
has "... and goes back as stock" "restore  /system/lib/liba.so (stock)" "$out"
exit $fail
