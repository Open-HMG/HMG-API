#!/bin/sh
# Off-car test of the engine's safety rules and the change features the
# Wireless mod needs: build.prop guards, boot-critical files, live persist.*
# props, optional changes, delta candidates, the stock odex from a NEMESIS backup.
# Needs a JDK, python3 with bsdiff4, and out/lpatch-host (./build.sh lpatch).
set -e
cd "$(dirname "$0")/../.."
REPO=$PWD
[ -x out/lpatch-host ] || { echo "run ./build.sh lpatch first"; exit 1; }
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP" 2>/dev/null
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
md5() { [ -f "$1" ] && md5sum "$1" | cut -d' ' -f1 || echo absent; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015.012.260507 HMGAPI_ONEBIN=cvev_us \
        HMGAPI_LPATCH=$REPO/out/lpatch-host java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }
mod() {   # mod <id> <patches.json changes>: replaces every mod
    rm -rf $R/data/hmgapi/mods; d=$R/data/hmgapi/mods/$1; mkdir -p $d/patches/ev6
    printf '{"id": "%s", "version": "1.0.0"}\n' "$1" > $d/mod.json
    printf '{"cars": {"CVEV.USA.": "ev6"}, "changes": [%s]}\n' "$2" > $d/patches.json
    printf 'Test.apk %s\nTest.odex %s\nlibx.so %s\n' $STOCK_APK $STOCK_ODEX $STOCK_LIB > $d/patches/ev6/stock
    cp $T/m/* $d/
}
mkdir -p $R/system/lib $R/system/app $R/system/bin $R/system/etc/permissions $R/data/hmgapi/settings $T/m
printf 'ro.build.product=CVEV.USA.0000.V015.012.260507\nro.build.version.release=4.4.2\n# comment\npersist.ium.support=none\n' > $R/system/build.prop
python3 - "$T" "$R" <<'PY'
import sys, random, zipfile
T, R = sys.argv[1], sys.argv[2]
random.seed(11)
with zipfile.ZipFile(R + "/system/app/Test.apk", "w") as z:
    z.writestr("AndroidManifest.xml", b"manifest")
open(R + "/system/app/Test.odex", "wb").write(bytes(random.getrandbits(8) for _ in range(8192)))
open(T + "/other.odex", "wb").write(bytes(random.getrandbits(8) for _ in range(8192)))
open(T + "/classes.dex", "wb").write(b"dex\n035\0" + bytes(random.getrandbits(8) for _ in range(4096)))
open(R + "/system/lib/libx.so", "wb").write(bytes(random.getrandbits(8) for _ in range(4096)))
open(T + "/libx.new", "wb").write(bytes(random.getrandbits(8) for _ in range(4096)))
open(R + "/system/lib/libc.so", "wb").write(b"libc")
PY
STOCK_APK=$(md5 $R/system/app/Test.apk); STOCK_ODEX=$(md5 $R/system/app/Test.odex); STOCK_LIB=$(md5 $R/system/lib/libx.so)
STOCK_PROP=$(md5 $R/system/build.prop)
python3 tools/mkdelta.py $R/system/app/Test.odex $T/classes.dex $T/m/Test.lpd > /dev/null
python3 tools/mkdelta.py $T/other.odex $T/classes.dex $T/m/Other.lpd > /dev/null
python3 tools/mkdelta.py $R/system/lib/libx.so $T/libx.new $T/m/libx.lpd > /dev/null
python3 tools/mkdelta.py $T/other.odex $T/libx.new $T/m/nofit.lpd > /dev/null
echo '<permissions/>' > $T/m/a.xml

# ---- a change's path: a plain /system path only
mod a '{"type": "add", "path": "/system/bin/../bin/app_process", "src": "a.xml"}'
eng plan; has "a path through .. refused (HMG-API's own and critical files are checked by exact path)" "isn't a plain /system file path" "$out"; check "... refusal exit" 3 $rc
mod a '{"type": "add", "path": "/system/app/x;reboot.apk", "src": "a.xml"}'
eng plan; has "shell characters in a path refused" "isn't a plain /system file path" "$out"
mod a '{"type": "add", "path": "/data/local/tmp/x", "src": "a.xml"}'
eng plan; has "a path outside /system refused" "isn't a plain /system file path" "$out"
mod a '{"type": "add", "path": "/system/etc/permissions/x.xml", "src": "a.xml"}'
eng plan; check "a plain /system path accepted" 0 $rc

# ---- build.prop
mod a '{"type": "props", "path": "/system/build.prop", "set": {"ro.build.product": "X"}, "stock": "any"}'
eng plan; has "ro.* key refused" "ro.* properties set how the firmware identifies" "$out"; check "refusal exit" 3 $rc
mod a '{"type": "props", "path": "/system/build.prop", "remove": ["ro.build.version.release"], "stock": "any"}'
eng plan; has "removing an ro.* key refused" "changes ro.build.version.release" "$out"
mod a '{"type": "lines", "path": "/system/build.prop", "remove": ["# comment"], "stock": "any"}'
eng plan; has "lines change on build.prop refused" "build.prop only takes \"props\"" "$out"
mod a '{"type": "add", "path": "/system/build.prop", "src": "a.xml"}'
eng plan; has "replacing build.prop refused" "build.prop only takes \"props\"" "$out"
mod a '{"type": "props", "path": "/system/build.prop", "set": {"persist.x": "a\nro.secure=0"}, "stock": "any"}'
eng plan; has "a value with a line break refused" "a value with a line break" "$out"
check "build.prop untouched by refusals" "$STOCK_PROP" "$(md5 $R/system/build.prop)"
mod a '{"type": "props", "path": "/system/build.prop", "set": {"persist.ium.support": "carplay"}, "stock": "any"}'
eng apply; check "persist.* key in build.prop allowed" 0 $rc
check "every other line kept, in order" "ro.build.product=CVEV.USA.0000.V015.012.260507|ro.build.version.release=4.4.2|# comment|persist.ium.support=carplay" "$(tr '\n' '|' < $R/system/build.prop | sed 's/|$//')"
eng restore; check "build.prop back byte for byte" "$STOCK_PROP" "$(md5 $R/system/build.prop)"
printf '{"overrides": {"allow_critical": ["/system/build.prop:ro.build.version.release"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "props", "path": "/system/build.prop", "set": {"ro.build.version.release": "4.4.4"}, "stock": "any"}'
eng plan; check "ro.* key allowed by override" 0 $rc
rm $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "props", "path": "/system/build.prop", "set": {"dalvik.vm.heapsize": "512m"}, "stock": "any"}'
eng plan; has "dalvik.* key refused" "dalvik.vm.heapsize; dalvik.* and persist.sys.dalvik.* properties set how Dalvik starts" "$out"; check "... refusal exit" 3 $rc
mod a '{"type": "props", "path": "/system/build.prop", "set": {"persist.sys.dalvik.vm.lib": "libart.so"}, "stock": "any"}'
eng plan; has "persist.sys.dalvik.* key in build.prop refused (the runtime switch)" "changes persist.sys.dalvik.vm.lib" "$out"
printf '{"overrides": {"allow_critical": ["/system/build.prop:dalvik.vm.heapsize"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "props", "path": "/system/build.prop", "set": {"dalvik.vm.heapsize": "512m"}, "stock": "any"}'
eng plan; check "dalvik.* key allowed by override" 0 $rc
has "... with a warning" "WARNING: /system/build.prop: dalvik.vm.heapsize can keep the unit from booting" "$out"
rm $R/data/hmgapi/settings/hmgapi.json
check "build.prop still untouched" "$STOCK_PROP" "$(md5 $R/system/build.prop)"

# ---- boot-critical and HMG-API's own files
mod a '{"type": "add", "path": "/system/lib/libc.so", "src": "a.xml", "stock": "any"}'
eng plan; has "boot-critical file refused" "the unit needs this file to boot" "$out"
printf '{"overrides": {"allow_critical": ["/system/lib/libc.so"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
eng plan; has "boot-critical allowed by override, with a warning" "WARNING: /system/lib/libc.so is boot-critical" "$out"
mod a '{"type": "add", "path": "/system/bin/app_process", "src": "a.xml", "stock": "any"}'
eng plan; has "HMG-API's own files refused even with overrides" "belongs to HMG-API's own install" "$out"
rm $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/framework/framework.jar", "src": "a.xml"}'
eng plan; has "boot class path jar refused" "framework.jar: the unit needs this file to boot" "$out"
for p in /system/framework/framework-res.apk /system/lib/libz.so /system/lib/libcrypto.so /system/lib/libicuuc.so \
         /system/usr/icu/icudt51l.dat /system/lib/libgui.so /system/lib/libEGL.so /system/lib/hw/gralloc.tcc803x.so \
         /system/lib/egl/libGLES_mali.so /system/bin/netd /system/bin/mediaserver; do
    mod a '{"type": "add", "path": "'$p'", "src": "a.xml", "stock": "any"}'
    eng plan; has "boot-critical: $p refused" "$p: the unit needs this file to boot" "$out"
done
printf '{"overrides": {"allow_critical": ["/system/lib/hw/gralloc.tcc803x.so"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/lib/hw/gralloc.tcc803x.so", "src": "a.xml", "stock": "any"}'
eng plan; has "a hardware module allowed by override, with a warning" "WARNING: /system/lib/hw/gralloc.tcc803x.so is boot-critical" "$out"
rm $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/lib/hwx/x.so", "src": "a.xml", "stock": "any"}'
eng plan; check "a folder that only starts like hw/ isn't critical" 0 $rc

# ---- the libraries the boot programs link or load (BootLibs), the settings provider, platform.xml
for p in /system/lib/libandroid_servers.so /system/lib/libjavacore.so /system/lib/libsurfaceflinger.so /system/lib/libskia.so \
         /system/lib/libmedia.so /system/lib/libandroidfw.so /system/lib/libhwui.so /system/lib/libsysutils.so \
         /system/lib/libext2fs.so /system/lib/libjavacrypto.so /system/lib/libteec.so /system/priv-app/SettingsProvider.apk \
         /system/priv-app/SettingsProvider.odex /system/etc/permissions/platform.xml; do
    mod a '{"type": "add", "path": "'$p'", "src": "a.xml", "stock": "any"}'
    eng plan; has "boot-critical: $p refused" "$p: the unit needs this file to boot" "$out"
done
# /system/vendor/lib is looked in first: the same files there, new or stock
for p in libssl.so libskia.so libteec.so hw/gralloc.default.so egl/libGLES_mali.so; do
    mod a '{"type": "add", "path": "/system/vendor/lib/'$p'", "src": "a.xml", "stock": "any"}'
    eng plan; has "boot-critical: /system/vendor/lib/$p refused" "/system/vendor/lib/$p: the unit needs this file to boot" "$out"; check "... refusal exit" 3 $rc
done
printf '{"overrides": {"allow_critical": ["/system/vendor/lib/libssl.so"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/vendor/lib/libssl.so", "src": "a.xml", "stock": "any"}'
eng plan; check "... allowed by override" 0 $rc; has "... with a warning" "WARNING: /system/vendor/lib/libssl.so is boot-critical" "$out"
rm $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/vendor/lib/libx.so", "src": "a.xml"}'
eng plan; has "a new vendor library that hides a stock one refused" "Android would use this new file instead of /system/lib/libx.so" "$out"; check "... refusal exit" 3 $rc
mod a '{"type": "add", "path": "/system/vendor/lib/libown.so", "src": "a.xml"}, {"type": "add", "path": "/system/lib/libown2.so", "src": "a.xml"}'
eng apply; check "new libraries with their own names: apply" 0 $rc
eng apply; check "... and again" 0 $rc
mod a '{"type": "add", "path": "/system/vendor/lib/libown.so", "src": "a.xml"}, {"type": "add", "path": "/system/lib/libown.so", "src": "a.xml"}'
eng apply; eng apply; check "a mod's own library in both folders hides nothing stock" 0 $rc
eng restore

# this unit's own links count too (another firmware's libraries): vold -> libfw1 -> libfw2 (only in vendor/lib)
cat > $T/elf.py <<'PY'
import struct, sys
# elf.py <file> <needed>...: a 32-bit ARM shared library with only what DT_NEEDED takes, loaded at 0x10000
names = sys.argv[2:]
strs, off = b"\0", []
for n in names:
    off.append(len(strs)); strs += n.encode() + b"\0"
va, so = 0x10000, 52 + 64
dyn = b"".join(struct.pack("<II", 1, o) for o in off) + struct.pack("<II", 5, va + so) + struct.pack("<II", 0, 0)
end = so + len(strs) + len(dyn)
eh = b"\x7fELF\x01\x01\x01" + b"\0" * 9 + struct.pack("<HHIIIIIHHHHHH", 3, 40, 1, 0, 52, 0, 0, 52, 32, 2, 40, 0, 0)
ph = struct.pack("<8I", 1, 0, va, va, end, end, 5, 4096) + struct.pack("<8I", 2, so + len(strs), va + so + len(strs), 0, len(dyn), len(dyn), 6, 4)
open(sys.argv[1], "wb").write(eh + ph + strs + dyn)
PY
elf() { python3 $T/elf.py "$@"; }
mkdir -p $R/system/vendor/lib
elf $R/system/bin/vold libc.so libfw1.so libgone.so; elf $R/system/lib/libfw1.so libfw2.so libfw1.so
elf $R/system/vendor/lib/libfw2.so libc.so; elf $R/system/lib/libfwapp.so libfw1.so
for p in /system/lib/libfw1.so /system/vendor/lib/libfw2.so; do
    mod a '{"type": "add", "path": "'$p'", "src": "a.xml", "stock": "any"}'
    eng plan; has "a library this unit's vold links refused: $p" "$p: the unit needs this file to boot" "$out"
done
mod a '{"type": "add", "path": "/system/lib/libfwapp.so", "src": "a.xml", "stock": "any"}'
eng plan; check "a library no boot program links: allowed" 0 $rc
# damaged files: no crash, and what can still be read counts
python3 - $R/system <<'PY'
import sys
R = sys.argv[1]
b = open(R + "/lib/libfw1.so", "rb").read()
open(R + "/lib/libfw1.so", "wb").write(b[:60])                                  # cut short
open(R + "/bin/netd", "wb").write(b[:28] + b"\xff" * 24 + b[52:])               # wild header offsets
open(R + "/bin/e2fsck", "wb").write(b[:84] + b"\xff" * 32 + b[116:])            # a wild dynamic section
open(R + "/bin/mediaserver", "wb").close()
PY
eng plan; check "damaged files: the plan still runs" 0 $rc
mod a '{"type": "add", "path": "/system/lib/libfw1.so", "src": "a.xml", "stock": "any"}'
eng plan; has "... and a damaged library vold links is still critical" "/system/lib/libfw1.so: the unit needs this file to boot" "$out"
rm -r $R/system/vendor $R/system/bin/vold $R/system/bin/netd $R/system/bin/e2fsck $R/system/bin/mediaserver $R/system/lib/libfw*.so

# a patch made for the exact stock file of such a library: allowed, with a warning (not for the core ones)
cp $R/system/lib/libx.so $R/system/lib/libmedia.so
mod a '{"type": "delta", "path": "/system/lib/libmedia.so", "delta": "libx.lpd", "stock": "'$STOCK_LIB'"}'
eng plan; check "a delta for the stock library: allowed" 0 $rc
has "... with a warning" "WARNING: /system/lib/libmedia.so is boot-critical; [a] patches the exact stock file" "$out"
mod a '{"type": "delta", "path": "/system/lib/libmedia.so", "delta": "libx.lpd", "stock": "any"}'
eng plan; has "... for any file: refused" "/system/lib/libmedia.so: the unit needs this file to boot" "$out"
mod a '{"type": "delta", "path": "/system/lib/libmedia.so", "delta": "libx.lpd", "stock": "'$STOCK_LIB'", "mode": "600"}'
eng plan; has "... with a mode the media server can't read: refused" "/system/lib/libmedia.so: the unit needs this file to boot" "$out"
mod a '{"type": "delta", "path": "/system/lib/libmedia.so", "delta": "libx.lpd", "stock": "'$STOCK_LIB'", "mode": "644"}'
eng plan; check "... with the usual mode: allowed" 0 $rc
mod a '{"type": "delta", "path": "/system/lib/libc.so", "delta": "libx.lpd", "stock": "'$(md5 $R/system/lib/libc.so)'"}'
eng plan; has "... a core library: refused as before" "/system/lib/libc.so: the unit needs this file to boot" "$out"

# already on the unit from an older HMG-API that didn't check: it stays, with a warning, and doesn't block
# other mods; a new version of it is refused, and it still goes back to stock
printf '{"overrides": {"allow_critical": ["/system/lib/libmedia.so"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/lib/libmedia.so", "src": "a.xml", "stock": "any"}'
eng apply; check "(applied through the override)" 0 $rc
rm $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/lib/libmedia.so", "src": "a.xml", "stock": "any"}, {"type": "add", "path": "/system/etc/permissions/x.xml", "src": "a.xml"}'
eng apply; check "a critical file applied before the check: other changes still apply" 0 $rc
has "... with a warning" "WARNING: /system/lib/libmedia.so is boot-critical; [a]'s change is already on this unit" "$out"
check "... applied" "<permissions/>" "$(cat $R/system/etc/permissions/x.xml)"
echo '<permissions>2</permissions>' > $R/data/hmgapi/mods/a/a.xml
eng plan; has "... a new version of it refused" "/system/lib/libmedia.so: the unit needs this file to boot" "$out"; check "... refusal exit" 3 $rc
eng restore; check "... and stock again on restore" "$STOCK_LIB" "$(md5 $R/system/lib/libmedia.so)"
rm $R/system/lib/libmedia.so

# ---- /system/bin and /system/xbin: a new file must say its mode; a changed one keeps its stock mode, owner
# and label unless its mod gives a mode; restore puts them back
# (off the unit: the file's own mode, owners and labels in $R/meta.txt)
head -c 2048 /dev/urandom > $R/system/bin/racoon; chmod 755 $R/system/bin/racoon
echo "/system/bin/racoon 0 2000 u:object_r:racoon_exec:s0" > $R/meta.txt
NETD=$(md5 $R/system/bin/racoon)
. core/runtime/test-meta.sh
mod a '{"type": "add", "path": "/system/xbin/tool", "src": "a.xml"}'
eng plan; has "a new /system/xbin file with no mode refused" '/system/xbin/tool: a: a new file in /system/bin or /system/xbin needs a "mode"' "$out"; check "... refusal exit" 3 $rc
mod a '{"type": "add", "path": "/system/bin/tool", "src": "a.xml"}'
eng plan; has "... /system/bin too" '/system/bin/tool: a: a new file in /system/bin or /system/xbin needs a "mode"' "$out"
mod a '{"type": "add", "path": "/system/bin/racoon", "src": "a.xml", "stock": "any"}'
eng apply; check "a changed /system/bin file with no mode: applies" 0 $rc
check "... with its stock mode, owner and label" "755 0 2000 u:object_r:racoon_exec:s0" "$(own /system/bin/racoon)"
eng restore; check "... restored" "$NETD" "$(md5 $R/system/bin/racoon)"
mod a '{"type": "add", "path": "/system/bin/racoon", "src": "a.xml", "stock": "any", "mode": "750"}'
eng apply; check "with a mode: applies" 0 $rc
check "... the mod's mode, the stock owner and label" "750 0 2000 u:object_r:racoon_exec:s0" "$(own /system/bin/racoon)"
eng restore
check "restore: stock bytes" "$NETD" "$(md5 $R/system/bin/racoon)"
check "restore: stock mode, owner and label (executable again)" "755 0 2000 u:object_r:racoon_exec:s0" "$(own /system/bin/racoon)"
mod a '{"type": "add", "path": "/system/xbin/tool", "src": "a.xml", "mode": "755"}'
eng apply; check "a new /system/xbin file with a mode" "755 0 2000 -" "$(own /system/xbin/tool)"
eng restore; check "... removed again" absent "$(md5 $R/system/xbin/tool)"
rm -f $R/meta.txt

# ---- live props
mod a '{"type": "prop", "key": "ro.secure", "value": "0"}'
eng plan; has "non-persist prop refused" "only persist.* properties can be set" "$out"
mod a '{"type": "prop", "key": "persist.sys.dalvik.vm.lib", "value": "libart.so"}'
eng plan; has "the runtime switch refused" "prop persist.sys.dalvik.vm.lib: dalvik.* and persist.sys.dalvik.* properties" "$out"
has "... naming the override" "overrides.allow_critical \"prop:persist.sys.dalvik.vm.lib\"" "$out"; check "... refusal exit" 3 $rc
printf '{"overrides": {"allow_critical": ["prop:persist.sys.dalvik.vm.lib"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
eng plan; check "... allowed by override" 0 $rc
has "... with a warning" "WARNING: prop persist.sys.dalvik.vm.lib can keep the unit from booting" "$out"
rm $R/data/hmgapi/settings/hmgapi.json
printf 'prop/persist.sys.iap2.wifi=f\n' > $R/settings.txt
mod a '{"type": "prop", "key": "persist.sys.iap2.wifi", "value": "t"}, {"type": "prop", "key": "persist.iap2.iden.wireless", "value": "t"}'
eng apply; has "persist prop set live" "prop/persist.sys.iap2.wifi=t" "$(cat $R/settings.txt)"
has "unset persist prop set" "prop/persist.iap2.iden.wireless=t" "$(cat $R/settings.txt)"
eng restore; check "props back: old value, and unset again" "prop/persist.sys.iap2.wifi=f" "$(cat $R/settings.txt)"

# ---- what a change restarts: never Android or the unit; another service than adbd only in P
for x in '"restart": "zygote"' '"restart": ["media", "surfaceflinger"]' '"restart": "servicemanager"' \
         '"mirror": "sys.powerctl"' '"mirror": "ctl.restart"' '"mirror": "vold.decrypt"'; do
    mod a '{"type": "prop", "key": "persist.x", "value": "1", '"$x"'}'
    eng plan; has "prop with $x refused" "a: prop persist.x: $(echo "$x" | sed 's/": .*/"/') " "$out"; check "... refusal exit" 3 $rc
done
has "... saying what to do" "Without it the change is used from the next restart of the head unit" "$out"
mod a '{"type": "setting", "namespace": "global", "key": "x", "value": "1", "restart": "zygote"}'
eng plan; has "a setting's restart too" 'a: setting x: "restart" of zygote restarts Android' "$out"
mod a '{"type": "setting", "namespace": "secure", "key": "l", "add": ["1"], "mirror": "sys.powerctl"}'
eng plan; has "... and a list setting's mirror" 'a: setting l: "mirror" to sys.powerctl restarts the head unit' "$out"

printf '#!/bin/sh\n[ "$*" = "vehicle gear.park" ] && cat "%s/gear.out"\nexit 0\n' "$T" > $T/hmgapid; chmod +x $T/hmgapid
export HMGAPI_HMGAPID=$T/hmgapid
ran() { grep '^live/\|^restart ' $R/actions.log 2>/dev/null | tr '\n' '|'; }
echo "gear.park 0" > $T/gear.out; rm -f $R/actions.log
ADB='{"type": "prop", "key": "persist.sys.usb.config", "value": "adb", "mirror": "sys.usb.config"}, {"type": "prop", "key": "persist.adb.tcp.port", "value": "5555", "restart": "adbd"}'
mod a "$ADB"
eng apply; check "out of P: the adb mod's own restart and mirror still go" 0 $rc
check "... both done" "live/sys.usb.config=adb|restart adbd|" "$(ran)"
mod a "$ADB"', {"type": "prop", "key": "persist.x", "value": "1", "restart": "media"}'
rm -f $R/actions.log
eng apply; check "out of P: an apply that restarts another service refused" 75 $rc
has "... naming it" "this apply, which restarts [media], only starts in P" "$out"
check "... nothing set, nothing restarted" "|" "$(grep persist.x $R/settings.txt)|$(ran)"
echo "gear.park -" > $T/gear.out
eng apply; check "no gear reading: refused" 76 $rc
eng apply --gear-unknown-ok; check "... until the owner says go on" 0 $rc
has "... restarted" "restart media" "$(cat $R/actions.log)"
echo "gear.park 0" > $T/gear.out
eng apply; check "nothing left to restart: no gear needed" 0 $rc
mod a "$ADB"
eng apply; check "taking the change out restarts it too: refused out of P" 75 $rc
eng restore; check "... but not the way back to stock" 0 $rc
mod a '{"type": "prop", "key": "persist.x", "value": "1", "restart": "media"}'
echo 'prop/persist.x=1' > $R/settings.txt
eng apply; check "already the wanted value: nothing restarts, no gear needed" 0 $rc
rm -f $R/settings.txt; rm -r $R/data/hmgapi/state
# a record from before these were refused: put back, without the restart
mkdir -p $R/data/hmgapi/state; rm -rf $R/data/hmgapi/mods/a; rm -f $R/actions.log
echo 'global/x=1' > $R/settings.txt
printf '{"files": {}, "settings": {"global/x": {"stock": "0", "value": "1", "mod": "a", "restart": ["zygote"], "mirror": "sys.powerctl"}}}\n' > $R/data/hmgapi/state/files.json
eng restore; check "an older record's zygote restart: the setting still goes back" "0|global/x=0" "$rc|$(cat $R/settings.txt)"
has "... said" 'left out: "restart" of zygote restarts Android' "$out"
check "... and not done" "" "$(ran)"
rm -f $R/settings.txt; rm -r $R/data/hmgapi/state
unset HMGAPI_HMGAPID

# ---- optional changes and delta candidates
mod a '{"type": "delta", "path": "/system/lib/libx.so", "delta": ["nofit.lpd", "libx.lpd"]}'
eng apply; check "second delta candidate used" "$(md5 $T/libx.new)" "$(md5 $R/system/lib/libx.so)"
eng restore
mod a '{"type": "delta", "path": "/system/lib/libx.so", "delta": "nofit.lpd", "optional": true}, {"type": "add", "path": "/system/etc/permissions/a.xml", "src": "a.xml"}'
eng apply; check "optional change that doesn't fit: the rest still applies" 0 $rc
has "skip reported" "skip     /system/lib/libx.so (optional" "$out"
check "skipped file left stock" "$STOCK_LIB" "$(md5 $R/system/lib/libx.so)"
check "other change applied" "<permissions/>" "$(cat $R/system/etc/permissions/a.xml)"
mod a '{"type": "delta", "path": "/system/lib/libx.so", "delta": "nofit.lpd"}'
eng plan; check "the same change not optional: refused" 3 $rc
mod a '{"type": "add", "path": "/system/etc/permissions/b.xml", "src": "a.xml"}'
eng restore

# ---- binds: a binary from the mod's own folder over a stock one
mod a '{"type": "bind", "src": "files/x", "target": "/sbin/adbd", "service": "adbd"}'
eng plan; has "bind: binary missing from the mod" "bind: no files/x in the mod" "$out"
mkdir -p $R/data/hmgapi/mods/a/files; echo bin > $R/data/hmgapi/mods/a/files/x
eng plan; has "bind planned from the mod's folder" "bind     /data/hmgapi/mods/a/files/x over /sbin/adbd (service adbd)" "$out"
eng apply; check "binds.txt for hmgapid" "/data/hmgapi/mods/a/files/x /sbin/adbd adbd" "$(cat $R/data/hmgapi/state/binds.txt)"
has "hmgapid told to do it" "binds" "$(cat $R/actions.log 2>/dev/null)"
mod a '{"type": "bind", "src": "files/x", "target": "/system/bin/linker", "service": "x"}'
mkdir -p $R/data/hmgapi/mods/a/files; echo bin > $R/data/hmgapi/mods/a/files/x
eng plan; has "bind over a boot-critical binary refused" "the unit needs /system/bin/linker to boot" "$out"
mod a '{"type": "bind", "src": "files/x", "target": "/system/bin/netd", "service": "netd"}'
mkdir -p $R/data/hmgapi/mods/a/files; echo bin > $R/data/hmgapi/mods/a/files/x
eng plan; has "bind over a boot daemon refused" "the unit needs /system/bin/netd to boot" "$out"
mod a '{"type": "bind", "src": "files/x", "target": "/system/bin/foo", "service": "zygote"}'
mkdir -p $R/data/hmgapi/mods/a/files; echo bin > $R/data/hmgapi/mods/a/files/x
eng plan; has "bind that would restart the zygote refused" "restarting zygote restarts Android" "$out"
for x in media netd vold installd; do
    mod a '{"type": "bind", "src": "files/x", "target": "/system/bin/foo", "service": "'$x'"}'
    mkdir -p $R/data/hmgapi/mods/a/files; echo bin > $R/data/hmgapi/mods/a/files/x
    eng plan; has "bind that restarts $x at every start refused" "restarting $x at every start can hang Android" "$out"; check "... refusal exit" 3 $rc
done
has "... naming the override" "overrides.allow_critical lists /system/bin/foo" "$out"
printf '{"overrides": {"allow_critical": ["/system/bin/foo"]}}\n' > $R/data/hmgapi/settings/hmgapi.json
eng plan; check "... allowed by override" 0 $rc
rm $R/data/hmgapi/settings/hmgapi.json
mod a '{"type": "add", "path": "/system/etc/permissions/b.xml", "src": "a.xml"}'
eng apply; has "binds dropped with the mod: unbind planned" "binds" "$(cat $R/actions.log)"
check "binds.txt empty again" "" "$(cat $R/data/hmgapi/state/binds.txt)"
eng restore

# ---- whole-file replacements: allowed, and the plan says other mods can't share the file
mod a '{"type": "delta", "path": "/system/lib/libx.so", "delta": "libx.lpd"}'
eng plan; has "ownership note" "note     a replaces whole files (delta), so no other mod can change those files" "$out"

# ---- app from a NEMESIS backup (the live apk and odex already changed by a NEMESIS package)
mkdir -p $R/data/nemesis/backup/projection.tbt $R/data/nemesis/backup/other
cp $R/system/app/Test.apk $R/system/app/Test.odex $R/data/nemesis/backup/projection.tbt/
head -c 8192 /dev/urandom > $R/data/nemesis/backup/other/Test.odex   # some other package's copy: no delta fits it
echo modified >> $R/system/app/Test.apk; echo modified >> $R/system/app/Test.odex   # NEMESIS's build on /system
mod a '{"type": "app", "path": "/system/app/Test.apk", "delta": ["Other.lpd", "Test.lpd"]}'
eng apply; check "app built from NEMESIS's stock copies" 0 $rc
has "NEMESIS baseline reported" "using the stock copy NEMESIS kept" "$out"
check "stock odex backed up (not the live one)" "$STOCK_ODEX" "$(md5 $R/data/hmgapi/stock/system/app/Test.odex)"
check "stock apk backed up" "$STOCK_APK" "$(md5 $R/data/hmgapi/stock/system/app/Test.apk)"
eng restore
check "restore: stock apk" "$STOCK_APK" "$(md5 $R/system/app/Test.apk)"
check "restore: stock odex" "$STOCK_ODEX" "$(md5 $R/system/app/Test.odex)"
exit $fail
