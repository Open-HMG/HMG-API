#!/bin/sh
# EH: a printf format for the smallest ARM ELF32 binary in one piece (lib.sh is_runnable): the
# 52-byte header and one 84-byte loaded segment. The stand-ins' own text follows it.
EH='\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000\001\000\000\000\000\000\000\000\064\000\000\000\000\000\000\000\000\000\000\000\064\000\040\000\001\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\124\000\000\000\005\000\000\000\000\020\000\000'
# Off-car test of the USB stick installer (troubleShooter, as the DSP OTA runs it) on a
# fake head unit: install, update, uninstall from the stick; and an older release's NEMESIS
# listing uninstalled in NEMESIS Manager (HMG-API's uninstall runs).
# /system must come back byte-identical. Builds out/dist (tools/mkinstallers.sh) if it isn't there.
set -e
cd "$(dirname "$0")/../.."
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent   # a reboot that misses its stand-in can't restart this machine (test-all.sh)
SH=${UNIT_SH:-sh}
V=$(cat out/payload/VERSION 2>/dev/null)
UZ=$PWD/out/dist/hmgapi-$V-usb.zip
# made again when the build is newer than it (an old download would test old packaging)
EZ=$PWD/out/dist/hmgapi-$V.tar.xz   # the USB-entry stick, as files: the image has the same ones (tools/mkstick.py)
XZ=$PWD/out/dist/hmgapi-$V-uninstall.tar.xz   # the uninstall stick
[ -f "$UZ" ] && [ -f "$EZ" ] && [ -f "$XZ" ] && [ ! out/payload/BUILD -nt "$UZ" ] || tools/mkinstallers.sh >/dev/null
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/root; S=$T/stick
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
# the downloads, as NEMESIS's USB handler reads a stick (native/usb.c): NEMESIS.data at the root with
# a type= and relative paths (no leading /, no .., no shell characters) to package zips,
# whose own NEMESIS.data names them
ini() { unzip -p "$1" "$2" | grep "^$3=" | head -1 | cut -d= -f2-; }
relok() { case "$1" in ''|/*|*..*|*[\;\|\&\`\$\'\"\(\)\<\>]*) echo no ;; *) echo yes ;; esac; }
# the USB stick: the DSP OTA route only. NEMESIS reading a NEMESIS.data on it would offer the same
# package while the DSP route runs: two installs at once
n=${UZ##*/}
check "$n: no NEMESIS.data (NEMESIS doesn't offer a second install)" "" "$(unzip -Z1 "$UZ" | grep -x NEMESIS.data || true)"
check "$n: no NEMESIS package on it" "" "$(unzip -Z1 "$UZ" | grep -x HMGAPI/install/hmgapi.zip || true)"
check "$n: the DSP OTA entry and the payload" "HMGAPI/install/payload/install.sh ota_package.tar" "$(unzip -Z1 "$UZ" | grep -x -e ota_package.tar -e HMGAPI/install/payload/install.sh | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
# every download unzips the same on a FAT/exFAT stick, Windows and macOS: no two names that differ
# only in case (payload/MAPS next to payload/maps lost one of them there), nothing FAT can't name
names() {   # names <download>: what's wrong with its names, nothing if all is well
    list "$1" | python3 -c '
import sys
seen = {}
for n in (l.rstrip("\n") for l in sys.stdin):
    parts = n.rstrip("/").split("/")
    for i in range(1, len(parts) + 1):
        p = "/".join(parts[:i])
        if seen.setdefault(p.lower(), p) != p:
            print("case clash: %s / %s" % (seen[p.lower()], p))
        if any(c in parts[i - 1] for c in "<>:\"\\|?*") or parts[i - 1].endswith((".", " ")):
            print("not a FAT name: " + p)
' | sort -u
}
# a stick's .tar.xz, read once: its names, and its files but the packages (260 of them, 1.7 MB each)
for z in "$EZ" "$XZ"; do
    mkdir -p "$T/${z##*/}.d"
    python3 - "$z" "$T/${z##*/}" <<'PY'
import sys, tarfile
with tarfile.open(sys.argv[1]) as t, open(sys.argv[2] + ".names", "w") as names:
    for m in t:
        names.write(m.name + "\n")
        if not m.name.startswith("new_system_package_"):
            t.extract(m, sys.argv[2] + ".d")
PY
done
list() { case $1 in *.zip) unzip -Z1 "$1" ;; *) cat "$T/${1##*/}.names" ;; esac; }
show() { case $1 in *.zip) unzip -p "$1" "$2" ;; *) cat "$T/${1##*/}.d/$2" ;; esac; }
for z in "$EZ" "$XZ"; do
    check "${z##*/}: all 260 packages" 260 "$(list "$z" | grep -c '^new_system_package_.*\.tar$')"
    i=${z%.tar.xz}.img.xz
    check "${i##*/}: there, and small, as the files are (not 260 copies)" yes "$([ -s "$i" ] && [ "$(($(wc -c < "$i") + $(wc -c < "$z")))" -lt 20000000 ] && echo yes || echo no)"
done
check "no .zip of a stick any more" "" "$(ls out/dist/ | grep -x -e "hmgapi-$V.zip" -e "hmgapi-$V-uninstall.zip" || true)"
check "no NEMESIS downloads any more" "" "$(ls out/dist/ | grep -i nemesis || true)"
for z in "$EZ" "$XZ" "$UZ" "$PWD/out/dist/hmgapi-$V-adb.zip"; do
    check "${z##*/}: every name fits a FAT stick, any case" "" "$(names "$z")"
done
check "${XZ##*/}: no HMGAPI/updates (it isn't for updating)" "" "$(list "$XZ" | grep '^HMGAPI/' || true)"
check "${XZ##*/}: its README is the uninstall one" yes "$(show "$XZ" README.txt | grep -q 'uninstalling with a USB stick' && echo yes || echo no)"
check "... and the install stick's isn't" no "$(show "$EZ" README.txt | grep -q 'uninstalling with a USB stick' && echo yes || echo no)"
# no stick carries mods (2.0); HMGAPI/updates holds HMG-API's signed release and nothing else (none
# when the release key isn't here), the same file on both, so the app finds the update on either
for z in "$EZ" "$UZ"; do
    check "${z##*/}: HMGAPI/updates has no mods, only HMG-API's release" "" "$(list "$z" | grep '^HMGAPI/updates/.' | grep -vx "HMGAPI/updates/hmgapi-$V-update.zip" || true)"
done
# named as the release attaches it (hmgapi-<v>-update.zip), never as the stick's own download is
rel() { show "$1" "HMGAPI/updates/hmgapi-$V-update.zip" 2>/dev/null | md5sum | cut -c1-32; }
check "... the same signed release on both sticks" "$(rel "$UZ")" "$(rel "$EZ")"
if [ -f "out/releases/hmgapi-$V.zip" ] && list "$EZ" | grep -qx "HMGAPI/updates/hmgapi-$V-update.zip"; then
    check "... byte for byte the release's -update.zip" "$(md5sum < "out/releases/hmgapi-$V.zip" | cut -c1-32)" "$(rel "$EZ")"
fi

mkdir -p $T/bin
cat > $T/bin/md5 <<'MD5'
#!/bin/sh
# the unit's toolbox md5: any number of files, "<md5>  <path>" each (two spaces, toolbox/md5.c, as
# md5sum), an error on stderr and no line for one it can't read
exec md5sum "$@"
MD5
printf '#!/bin/sh\nexit 0\n' > $T/bin/chown
chmod +x $T/bin/*
run() { set +e; out=$(cd ${CWD:-$T} && env PATH="$T/bin:$PATH" ROOT=$R CAPCHECK=0 HMGAPI_USB_DIRS="$T/none $S" $SH "$@" 2>&1); rc=$?; set -e; }
tree() { (cd $R/system && find . -type f | sort | while read f; do echo "$(md5sum < "$f" | cut -c1-32) $f"; done) }
installed() { [ -f $R/system/bin/hmgapid ] && [ -f $R/system/bin/app_process.hmgapi-stock ] && echo yes || echo no; }

mkdir -p $R/system/bin $R/system/lib $R/system/framework $R/system/etc $R/data/dalvik-cache $R/data/local/tmp
# a car's own app_process when tools/cars.py runs this on its stock tree (HMGAPI_CAR, docs/car-trees.md)
STOCK=${HMGAPI_CAR:+$HMGAPI_CAR/bin/app_process}
if [ -f "$STOCK" ]; then cp $STOCK $R/system/bin/app_process; else { printf "$EH"''; head -c 9000 /dev/urandom; } > $R/system/bin/app_process; fi
chmod 755 $R/system/bin/app_process
printf 'echo qb stock\n' > $R/system/etc/qb_runtime.sh
BEFORE=$(tree)
# the stick, as tools/mkinstallers.sh lays it out, with this tree's scripts
mkdir -p $S/HMGAPI/install
P=$S/HMGAPI/install/payload; mkdir -p "${P%/*}"; cp -r out/payload $P
cp install/common/install.sh install/common/uninstall.sh install/common/lib.sh install/common/stock.txt install/common/app-pending.sh install/common/app-open.sh install/common/hook-check.sh install/common/after-nemesis.sh install/common/boot.sh $P/
[ -f "$STOCK" ] || echo "$(md5sum < $R/system/bin/app_process | cut -c1-32) test stock" > $P/stock.txt
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)
TS=$PWD/install/usb/troubleShooter

mv $S/HMGAPI $S/X
run $TS
has "no HMGAPI folder: says so" "no HMGAPI folder on the USB stick. Nothing was changed" "$out"
check "... and fails" 1 $rc
mv $S/X $S/HMGAPI

# NEMESIS installed (its binary), HMG-API not: refused, nothing changed, the toast says why
mkdir -p $R/system/xbin; : > $R/system/xbin/nemesis; NB4=$(tree)
run $TS
has "NEMESIS installed: the stick's install is refused, saying to uninstall NEMESIS first" "Uninstall NEMESIS first (NEMESIS Manager: Wipe NEMESIS)" "$out"
check "... nothing changed, HMG-API not in" "yes no" "$([ "$(tree)" = "$NB4" ] && echo yes || echo no) $(installed)"
# ... with an older HMG-API's install record: the toast says 1.1.0 before the wipe (#397); with
# 1.1.0's, the plain one
mkdir -p $R/data/hmgapi; echo "version 1.0.2" > $R/data/hmgapi/installed.txt
run $TS
has "NEMESIS and HMG-API 1.0.2: the toast says to update to 1.1.0 before the wipe" "Update HMG-API to 1.1.0 before you wipe NEMESIS (an older HMG-API's uninstall can stop Android starting)" "$out"
echo "version 1.1.0" > $R/data/hmgapi/installed.txt
run $TS
has "NEMESIS and HMG-API 1.1.0: the plain toast" "Uninstall NEMESIS first (NEMESIS Manager: Wipe NEMESIS)" "$out"
check "... no word of updating first" "" "$(echo "$out" | grep 'before you wipe' || true)"
# ... with #397's window (an older uninstall ran under NEMESIS: the wrapper, no stock copy): don't restart
echo "version 1.0.2" > $R/data/hmgapi/installed.txt
cp $R/system/bin/app_process $T/ap.keep; printf "$EH"'wrapper app_process.hmgapi-stock' > $R/system/bin/app_process; NB4=$(tree)
run $TS
has "NEMESIS, an older wrapper with no stock copy: the toast says don't restart, 1.1.0 now" "HMG-API: don't restart the head unit. Android may not start again: install HMG-API 1.1.0 now" "$out"
check "... nothing changed" "yes" "$([ "$(tree)" = "$NB4" ] && echo yes || echo no)"
restarted() { case "$out" in *"(restart)"*) echo yes ;; *) echo no ;; esac; }
check "... and the stick doesn't restart it (that restart is #397)" "1 no" "$rc $(restarted)"
check "... no word of wiping NEMESIS or restarting first" "" "$(echo "$out" | grep -e 'Wipe NEMESIS, restart' -e 'Uninstall NEMESIS first' || true)"
has "... the stick's log says why" "not restarting: /system/bin/app_process is HMG-API's wrapper with no stock app_process it can run" "$(cat $S/HMGAPI/install.log)"
# ... out of P: install.sh stops at the gear before it gets to NEMESIS, and "not in P" restarted
# the unit as soon as the car was in P
printf '#!/bin/sh\necho gear.park 0\n' > $T/bin/gear0; chmod +x $T/bin/gear0
export HMGAPI_HMGAPID=$T/bin/gear0; run $TS; unset HMGAPI_HMGAPID
check "... out of P: refused (75), no restart" "75 no" "$rc $(restarted)"
has "... says don't restart, 1.1.0 now" "don't restart the head unit. Android may not start again: install HMG-API 1.1.0 now" "$out"
check "... not \"shift to P and start again\"" "" "$(echo "$out" | grep 'start the install again' || true)"
# ... the stick's early ways out (no payload on it) restart too: not this unit
mv $P $T/payload.keep; run $TS; mv $T/payload.keep $P
check "... no payload on the stick: says so, no restart" "1 no" "$rc $(restarted)"
has "... and says don't restart" "don't restart the head unit" "$out"
# ... the UNINSTALL stick on it: nothing of 1.x's to run (its uninstall already ran), no restart
: > $S/HMGAPI/UNINSTALL; run $TS; rm $S/HMGAPI/UNINSTALL
check "... UNINSTALL with nothing to uninstall: no restart" "no" "$(restarted)"
has "... and says don't restart" "don't restart the head unit" "$out"
rm $R/system/xbin/nemesis
# the same wrapper with NEMESIS gone (a Wipe NEMESIS after the older uninstall moved .real back)
# and no stock backup to repair from: install.sh refuses, and the stick mustn't restart either
NB4=$(tree); run $TS
check "no NEMESIS, the wrapper with no stock copy and no backup: refused, no restart" "1 no" "$rc $(restarted)"
has "... the generic don't-restart toast (no 1.1.0 or NEMESIS advice)" "HMG-API: don't restart the head unit. Android may not start again as /system is now" "$out"
check "... nothing changed" "yes" "$([ "$(tree)" = "$NB4" ] && echo yes || echo no)"
mv $T/ap.keep $R/system/bin/app_process; rm $R/data/hmgapi/installed.txt
# only NEMESIS's LivePatch script left at app_process: refused, its own toast
mv $R/system/bin/app_process $T/ap.keep; printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec /system/bin/app_process.real "$@"\n' > $R/system/bin/app_process
cp $T/ap.keep $R/system/bin/app_process.real; NB4=$(tree)
run $TS
has "only the LivePatch script left: refused, naming it" "NEMESIS's LivePatch script is still on this unit" "$out"
check "... nothing changed" "yes no" "$([ "$(tree)" = "$NB4" ] && echo yes || echo no) $(installed)"
rm $R/system/bin/app_process.real; mv $T/ap.keep $R/system/bin/app_process
# NEMESIS gone, but what its removal changes on /system left (a removal that didn't finish):
# refused, the leftovers' toast, not "uninstall NEMESIS first"
mkdir -p $R/system/lib; ln -s /data/nemesis/livepatch/stock/system/lib/libc.so $R/system/lib/libm.so; NB4=$(tree)
run $TS
has "LivePatch's links into /data left: refused, the leftovers' toast" "something NEMESIS's removal leaves is still on this unit" "$out"
check "... not the toast to uninstall NEMESIS" "" "$(echo "$out" | grep 'Uninstall NEMESIS first' || true)"
check "... nothing changed" "yes no" "$([ "$(tree)" = "$NB4" ] && echo yes || echo no) $(installed)"
rm $R/system/lib/libm.so

run $TS
has "stick install: done" "HMG-API installed, restarting" "$out"
check "stick install: exit 0" 0 $rc
check "stick install: HMG-API is in" yes "$(installed)"
has "install log on the stick" "installed. Restart the head unit" "$(cat $S/HMGAPI/install.log)"
check "staging cleaned up" no "$([ -e $R/data/local/tmp/hmgapi-usb ] && echo yes || echo no)"
check "rescue stick: the unit's stock app_process in HMGAPI-RESCUE/" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)" "$(md5sum < $S/HMGAPI-RESCUE/app_process 2>/dev/null)"
has "... logged" "rescue stick: HMGAPI-RESCUE/app_process is this unit's stock app_process" "$(cat $S/HMGAPI/install.log)"
check "... no partial file left" no "$([ -e $S/HMGAPI-RESCUE/app_process.new ] && echo yes || echo no)"
pv() { while IFS="=" read -r k v; do [ "$k" = "$1" ] && { echo "$v"; return; }; done < $R/data/hmgapi/public/progress; }
check "stick install: the progress file says done, from the stick, the unit restarts by itself" "done usb auto" "$(pv state) $(pv source) $(pv restart)"
# the progress screen shown (Android up, the app there, in P: stand-ins): it says the result, no toast on top
printf '#!/bin/sh\necho 1\n' > $T/bin/getprop; printf '#!/bin/sh\necho "Result: Parcel(00000000 00000001 \x27........\x27)"\n' > $T/bin/service
printf '#!/bin/sh\necho "am $*" >> %s/am.log\n' "$T" > $T/bin/am; chmod 755 $T/bin/getprop $T/bin/service $T/bin/am; mkdir -p $R/data/data/hmgapi.app
# a framework whose gear transaction is checked (lib.sh GEAR_BUILDS), so the stock reading is asked
mkdir -p $R/system/framework; echo "a checked build's framework" > $R/system/framework/automotive.odex
GEAR_BUILDS=$(md5sum < $R/system/framework/automotive.odex | cut -c1-32)
HMGAPI_TEST_SHOW=1; export HMGAPI_TEST_SHOW GEAR_BUILDS; run $TS; unset HMGAPI_TEST_SHOW GEAR_BUILDS
rm $R/system/framework/automotive.odex   # not part of the stock tree the later checks compare with
check "stick update with the progress screen up: done, the screen started" "0 yes" "$rc $(grep -q ProgressActivity $T/am.log && echo yes)"
hasnt "... and no success toast on top of it" "HMG-API installed, restarting" "$out"
rm -f $T/bin/getprop $T/bin/service $T/bin/am $T/am.log; rmdir $R/data/data/hmgapi.app
run $TS
has "stick again: update over itself" "HMG-API's wrapper is in place" "$(cat $S/HMGAPI/install.log)"
check "... the rescue file is still the stock one" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)" "$(md5sum < $S/HMGAPI-RESCUE/app_process 2>/dev/null)"
rm -r $S/HMGAPI-RESCUE
has "... and restarts" "(restart)" "$out"

# another install or uninstall has the lock (an app or adb one, or another stick's): the stick
# stops with no restart and leaves the staging folder alone (isaacwisdom on #478)
if [ -d /proc/$$ ]; then
    sh -c 'sleep 60; :' x-install.sh & HOLDER=$!
    mkdir -p $R/dev/.hmgapi-install; echo $HOLDER > $R/dev/.hmgapi-install/pid
    mkdir -p $R/data/local/tmp/hmgapi-usb; echo theirs > $R/data/local/tmp/hmgapi-usb/install.sh
    LB4=$(tree)
    run $TS
    has "another install running: the stick says so" "another install or uninstall is running on this unit. Nothing was changed" "$out"
    check "... exits 77, no restart, nothing changed" "77 no yes" "$rc $(case "$out" in (*"(restart)"*) echo yes ;; (*) echo no ;; esac) $([ "$(tree)" = "$LB4" ] && echo yes || echo no)"
    check "... the running one's staging folder left alone" theirs "$(cat $R/data/local/tmp/hmgapi-usb/install.sh)"
    : > $S/HMGAPI/UNINSTALL
    run $TS
    check "UNINSTALL while another runs: 77, no restart, still installed" "77 no yes" "$rc $(case "$out" in (*"(restart)"*) echo yes ;; (*) echo no ;; esac) $(installed)"
    rm $S/HMGAPI/UNINSTALL
    kill $HOLDER; wait $HOLDER 2>/dev/null || :
    rm -rf $R/dev/.hmgapi-install $R/data/local/tmp/hmgapi-usb
else
    echo "skip  another install running (no /proc here)"
fi
# a lock with no pid (a run cut off right after taking it, or one slow to write it): the stick
# counts it as held before staging (install_lock refuses it too), with no restart
mkdir -p $R/dev/.hmgapi-install; LB4=$(tree)
run $TS
check "lock with no pid: refused (77), no restart, nothing changed" "77 no yes" "$rc $(case "$out" in (*"(restart)"*) echo yes ;; (*) echo no ;; esac) $([ "$(tree)" = "$LB4" ] && echo yes || echo no)"
has "... the stick says so" "another install or uninstall is running on this unit" "$out"
rmdir $R/dev/.hmgapi-install
# the lock taken between the stick's look and install.sh's: install.sh's 77 stops it the same way
cp $P/install.sh $T/install.real; printf 'echo "FAIL: another HMG-API install or uninstall is running"\nexit 77\n' > $P/install.sh; LB4=$(tree)
run $TS
check "install.sh refused by the lock (77): no restart, nothing changed" "77 no yes" "$rc $(case "$out" in (*"(restart)"*) echo yes ;; (*) echo no ;; esac) $([ "$(tree)" = "$LB4" ] && echo yes || echo no)"
has "... the stick says so" "another install or uninstall is running on this unit" "$out"
mv $T/install.real $P/install.sh
# the restart after it all (the script finish leaves in /data): not while another install or
# uninstall runs, one from the app that started while it waited for P, say. Its paths under $F.
# Its reboot, sleep and sync run the stand-ins by path, not through PATH: mksh's sleep is a
# builtin (PATH's never ran: the wait never ended), and with PATH a finish.sh that outlived the
# test (it ignores TERM) ran this machine's own reboot once rm -rf $T took the stand-ins away.
F=$T/fin; mkdir -p $F/dev/.hmgapi-install $F/proc/4242 $F/data/local/tmp $F/system/bin $F/storage/upgrade $F/bin
sed -n "/^    cat > .*hmgapi-ota-finish.sh << 'END'\$/,/^END\$/p" $TS | sed -e 1d -e '$d' \
    -e "s#/dev/\.hmgapi#$F&#g" -e "s#/proc/#$F&#g" -e "s#/data/#$F&#g" -e "s#/system/bin/hmgapid#$F&#g" -e "s#/storage/#$F&#g" \
    -e "s#^reboot\$#$F/bin/reboot#" -e "s#^sync\$#$F/bin/sync#" -e "s#^sleep #$F/bin/sleep #" -e "s#do sleep #do $F/bin/sleep #" > $F/finish.sh
# a reboot, sleep or sync the lines above missed (finish.sh changed): stop before running it
if grep -n -E '(^|[;&|({]|do |then |else )[[:space:]]*(reboot|sleep|sync)([[:space:];]|$)' $F/finish.sh; then
    echo "FAIL  finish.sh runs reboot, sleep or sync by name (above): this test would run the real one"
    exit 1
fi
printf '#!/bin/sh\necho restarted >> %s/calls\n' $F > $F/bin/reboot
# each sleep is a step: at the third the other run ends, its lock left behind (killed)
printf '#!/bin/sh\necho "sleep $1" >> %s/calls\n[ "$(grep -c sleep %s/calls)" -lt 3 ] || rm -f %s/proc/4242/cmdline\n' $F $F $F > $F/bin/sleep
printf '#!/bin/sh\n' > $F/bin/sync; chmod +x $F/bin/*
fin() { rm -f $F/calls; env PATH="$F/bin:$PATH" $SH $F/finish.sh; tr '\n' '|' < $F/calls; }
echo 4242 > $F/dev/.hmgapi-install/pid; printf 'sh\0/data/hmgapi/uninstall.sh\0' > $F/proc/4242/cmdline
check "the stick's restart waits for an uninstall that's running, then comes" "sleep 8|sleep 5|sleep 5|restarted|" "$(fin)"
printf '/system/bin/surfaceflinger\0' > $F/proc/4242/cmdline
check "... a lock whose pid is another process now doesn't hold it up" "sleep 8|restarted|" "$(fin)"
rm -r $F/dev/.hmgapi-install
check "... nor does no lock" "sleep 8|restarted|" "$(fin)"
printf '#!/bin/sh\n[ "$(grep -c sleep %s/calls)" -lt 3 ] && echo "gear.park 0" || echo "gear.park 1"\n' $F > $F/system/bin/hmgapid; chmod +x $F/system/bin/hmgapid
check "... and out of P it still waits for P" "sleep 8|sleep 5|sleep 5|restarted|" "$(fin)"
# one that starts while the gear is being read (its answer can take seconds): not cut off either
printf '#!/bin/sh\n[ -e %s/once ] || { : > %s/once; mkdir -p %s/dev/.hmgapi-install; echo 4242 > %s/dev/.hmgapi-install/pid; printf "sh /data/hmgapi/uninstall.sh" > %s/proc/4242/cmdline; }\necho "gear.park 1"\n' $F $F $F $F $F > $F/system/bin/hmgapid
check "... nor does it cut off an uninstall that started while the gear was read" "sleep 8|sleep 5|sleep 5|restarted|" "$(fin)"
check "... (it did start then)" yes "$([ -e $F/once ] && echo yes || echo no)"
# a success that leaves a unit which wouldn't start again: the don't-restart toast alone, never
# "installed, restarting" before it (AwsomeFox on #590)
cp $P/install.sh $T/install.real; cp $R/system/bin/app_process $T/ap.keep
printf ': > "$ROOT/system/bin/app_process"\necho "HMG-API installed"\nexit 0\n' > $P/install.sh
run $TS
check "install done, but the next start runs no zygote: exit 0, no restart" "0 no" "$rc $(restarted)"
has "... the don't-restart toast" "HMG-API: don't restart the head unit. Android may not start again as /system is now" "$out"
hasnt "... and no success toast before it" "HMG-API installed, restarting" "$out"
has "... the stick's log says why" "not restarting: /system/bin/app_process isn't a binary" "$(cat $S/HMGAPI/install.log)"
mv $T/install.real $P/install.sh; cp $T/ap.keep $R/system/bin/app_process
cp $P/uninstall.sh $T/uninstall.real   # the stick's own copy: the same release's, so the one it runs
printf ': > "$ROOT/system/bin/app_process"\necho "HMG-API uninstalled"\nexit 0\n' > $P/uninstall.sh
: > $S/HMGAPI/UNINSTALL
run $TS
check "uninstall done, but the next start runs no zygote: exit 0, no restart" "0 no" "$rc $(restarted)"
has "... the don't-restart toast" "HMG-API: don't restart the head unit. Android may not start again as /system is now" "$out"
hasnt "... and no success toast before it" "HMG-API uninstalled, restarting" "$out"
rm $S/HMGAPI/UNINSTALL; mv $T/uninstall.real $P/uninstall.sh; mv $T/ap.keep $R/system/bin/app_process

: > $S/HMGAPI/UNINSTALL
run $TS
has "UNINSTALL on the stick: uninstalled" "HMG-API uninstalled, restarting" "$out"
check "/system byte-identical to stock" "$BEFORE" "$(tree)"
has "uninstall log on the stick" "HMG-API uninstalled" "$(cat $S/HMGAPI/install.log)"
# out of P: the uninstall goes on (back to stock is never refused), the restart doesn't
rm $S/HMGAPI/UNINSTALL
run $TS
check "stick install again: HMG-API is in" yes "$(installed)"
printf '#!/bin/sh\n[ "$*" = "vehicle gear.park" ] && echo "gear.park 0"\n' > $T/gear0; chmod 755 $T/gear0
# an install out of P: install.sh's gear_gate exits 75, which the stick says as "not in P", not as
# the lock's 77 (AwsomeFox on #478)
export HMGAPI_HMGAPID=$T/gear0; run $TS; unset HMGAPI_HMGAPID
check "install, the car not in P: 75, the P toast, not the lock's" "75 yes no" "$rc $(case "$out" in (*"isn't in P"*) echo yes ;; (*) echo no ;; esac) $(case "$out" in (*"another install or uninstall"*) echo yes ;; (*) echo no ;; esac)"
: > $S/HMGAPI/UNINSTALL
export HMGAPI_HMGAPID=$T/gear0; run $TS; unset HMGAPI_HMGAPID
check "UNINSTALL, the car not in P: uninstalled all the same" "0|no" "$rc|$(installed)"
has "... saying it isn't restarting" "the head unit isn't restarting: with the car in P, restart it to finish" "$out"
has "... and the log warns" "warning: the car doesn't read as in P; going on, since the uninstall goes back to stock" "$(cat $S/HMGAPI/install.log)"
check "... /system byte-identical to stock" "$BEFORE" "$(tree)"
# HMG-API gone, its data kept over a cut-off apply's damaged record: KEEP-NOTHING is the way past it
mv $S/HMGAPI/UNINSTALL $S/HMGAPI/UNINSTALL-PURGE; mkdir -p $R/data/hmgapi/state; echo '{"trial": fal' > $R/data/hmgapi/state/journal.bad.json
run $TS
check "UNINSTALL-PURGE, a damaged apply record: the data stays" "0 yes" "$rc $([ -e $R/data/hmgapi ] && echo yes || echo no)"
has "... and the log names the way out" "uninstall with --purge --keep-nothing" "$(cat $S/HMGAPI/install.log)"
: > $S/HMGAPI/KEEP-NOTHING; run $TS; rm $S/HMGAPI/KEEP-NOTHING
check "... with KEEP-NOTHING next to it: gone" "0 no" "$rc $([ -e $R/data/hmgapi ] && echo yes || echo no)"
mv $S/HMGAPI/UNINSTALL-PURGE $S/HMGAPI/UNINSTALL; rm -rf $R/data/hmgapi
run $TS
has "UNINSTALL with nothing installed: says so" "HMG-API isn't installed. Nothing was changed" "$out"
rm $S/HMGAPI/UNINSTALL

# another car's app_process: refused, and HMGAPI/FORCE on the stick doesn't change that (off for now)
cp $R/system/bin/app_process $R/../app_process.mine
echo "another car" >> $R/system/bin/app_process
OTHER=$(tree)
rm -rf $S/HMGAPI-RESCUE   # an earlier install in this test left one; the check is that this run writes none
run $TS
has "unknown app_process: refused, asks for an issue" "isn't a known stock build, so nothing was changed. HMG-API only takes app_process builds it has checked, and this one isn't checked yet. Please open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose" "$(cat $S/HMGAPI/install.log)"
has "... the toast says what happened and what to send" "HMG-API hasn't checked your car's software build yet, so nothing was changed. Please open an issue at github.com/Open-HMG/HMG-API with HMGAPI/install.log from this stick." "$out"
check "... and no rescue file written" no "$([ -e $S/HMGAPI-RESCUE ] && echo yes || echo no)"
check "... and names no way to force it" "" "$(grep -i 'FORCE' $S/HMGAPI/install.log || true)"
check "... nothing changed" "$OTHER" "$(tree)"
: > $S/HMGAPI/FORCE
run $TS
has "HMGAPI/FORCE on the stick: still refused (off for now)" "isn't a known stock build, so nothing was changed" "$(cat $S/HMGAPI/install.log)"
check "... nothing changed" "$OTHER" "$(tree)"
rm $S/HMGAPI/FORCE
# installed on that build by the maintainers' override (the environment, as over adb): the stick's
# uninstall refuses its backup, and the toast says why and what to send
HMGAPI_FORCE=1 run $TS; unset HMGAPI_FORCE
check "maintainers' override: installs on the unknown build" yes "$(installed)"
: > $S/HMGAPI/UNINSTALL
run $TS
has "... the stick's uninstall refuses, HMG-API stays" "isn't a known stock build, so nothing was changed and HMG-API is still installed" "$(cat $S/HMGAPI/install.log)"
has "... the toast says the same in short" "HMG-API hasn't checked your car's software build yet, so nothing was changed." "$out"
check "... still installed" yes "$(installed)"
HMGAPI_FORCE=1 run $TS; unset HMGAPI_FORCE
check "... with the override: back to that car's own bytes" "$OTHER" "$(tree)"
rm $S/HMGAPI/UNINSTALL
rm -rf $R/data/hmgapi
mv $R/../app_process.mine $R/system/bin/app_process

# an older release's NEMESIS listing of HMG-API (install/nemesis/README.md), its hook kept current
# by engine nemesis-sync: the owner uninstalling it in NEMESIS Manager uninstalls HMG-API
run $TS
check "installed from the stick again" yes "$(installed)"
A=$R/data/nemesis/apps/hmgapi
mkdir -p $A/scripts; printf '[nemesis]\nid=hmgapi\npackage-version=1.0.0\n' > $A/NEMESIS.data
cp install/nemesis/scripts/preuninstall.sh $A/scripts/
# CWD set, then cleared: CWD=x run (a function) would leave it set after it in bash 3.2's sh (macOS)
CWD=$A; run scripts/preuninstall.sh; CWD=
has "the listing uninstalled in NEMESIS Manager: HMG-API uninstalled" "HMG-API uninstalled" "$out"
check "/system byte-identical to stock again" "$BEFORE" "$(tree)"
# #477: USB recovery must work without installed.txt or the on-unit uninstaller.
NLP='#!/system/bin/sh
# NEMESIS LivePatch: apply patches before the zygote starts, then run the real binary.
exec /system/bin/app_process.real "$@"'
cp $R/system/bin/app_process $R/system/bin/app_process.real
printf '%s\n' "$NLP" > $R/system/bin/app_process
rm -rf $R/data/hmgapi
mkdir -p $R/data/hmgapi/stock/system/bin $R/data/hmgapi/hook
cp $R/system/bin/app_process.real $R/data/hmgapi/stock/system/bin/app_process
cp $P/hmgapid $R/system/bin/hmgapid; cp $P/lpatch $R/system/bin/lpatch
: > $S/HMGAPI/UNINSTALL
run $TS
check "partial install: USB uninstall succeeds" 0 $rc
has "... recovery log copied to the stick" "HMG-API uninstalled" "$(cat $S/HMGAPI/install.log)"
check "... daemon and patcher removed" no "$([ -e $R/system/bin/hmgapid ] || [ -e $R/system/bin/lpatch ] && echo yes || echo no)"
check "... NEMESIS script preserved" "$NLP" "$(cat $R/system/bin/app_process)"
check "... stock .real preserved" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
check "... recovery staging removed" no "$([ -e $R/data/local/tmp/hmgapi-usb ] && echo yes || echo no)"
cp $P/hmgapid $R/system/bin/hmgapid
rm $R/data/hmgapi/stock/system/bin/app_process
B4=$(tree); run $TS
check "partial install without backup: USB recovery fails" 1 $rc
check "... /system unchanged" "$B4" "$(tree)"
mv $P $P.away
run $TS
check "partial install without recovery payload: refuses" 1 $rc
has "... asks for the full download" "recovery payload is missing" "$out"
check "... /system unchanged" "$B4" "$(tree)"
mv $P.away $P
# A complete newer install keeps its on-unit uninstaller even with older
# recovery media. Equal/newer media use their own recovery script.
cp $P/uninstall.sh $T/uninstall.real; cp $P/VERSION $T/version.real
printf '#!/system/bin/sh\necho payload-uninstaller\n' > $P/uninstall.sh
printf '#!/system/bin/sh\necho on-unit-uninstaller\n' > $R/data/hmgapi/uninstall.sh
for installed in 1.0.2 1.1.0 2.0.0 unknown; do
    echo 1.1.0 > $P/VERSION
    echo "version $installed" > $R/data/hmgapi/installed.txt
    case $installed in 1.0.2|1.1.0) want=payload-uninstaller ;; *) want=on-unit-uninstaller ;; esac
    run $TS
    check "USB 1.1.0, installed $installed: uninstaller selection" "$want" "$(cat $S/HMGAPI/install.log)"
    check "... succeeds" 0 $rc
done
rm $R/data/hmgapi/uninstall.sh
run $TS
check "USB with missing on-unit script: payload recovery selected" payload-uninstaller "$(cat $S/HMGAPI/install.log)"
mv $T/uninstall.real $P/uninstall.sh; mv $T/version.real $P/VERSION

# zygote_lost: lib.sh's rule and troubleShooter's own copy (it goes alone into the DSP tar), on the
# same trees: whether the next start runs a zygote, which decides every restart the sticks make.
# 1.x's wrapper names the stock copy only; 2.0's also names the /data backup it falls back to.
Z=$T/zl; ZB=$Z/system/bin; ZK=$Z/data/hmgapi/stock/system/bin
sed -n '/^# ts_elf FILE/,/^# no_restart_toast/p' "$TS" > $T/ts-zygote.sh
# hd as the unit's toolbox prints it (AOSP system/core/toolbox/hd.c): "%08x: ", "%02x " per byte,
# "s %x" (the line's sum) every 16 bytes and at the end, then "sum %x". The units have no od, so
# the copies read the bytes with hd there: HMGAPI_TEST_HD=1 makes them use this one.
mkdir -p $T/hdbin
cat > $T/hdbin/hd <<'HD'
#!/bin/sh
b=0 c=0
while getopts b:c:r: o; do case $o in b) b=$OPTARG ;; c) c=$OPTARG ;; esac; done
shift $((OPTIND - 1))
i=0 l= ls=0 sum=0
for x in $(od -An -tx1 -v -j "$b" -N "$c" "$1" 2>/dev/null); do
    [ $((i % 16)) = 0 ] && l=$(printf '%08x: ' $((b + i)))
    l="$l$x "; ls=$((ls + 0x$x)); sum=$((sum + 0x$x)); i=$((i + 1))
    [ $((i % 16)) = 0 ] && { printf '%ss %x\n' "$l" $ls; l= ls=0; }
done
[ -n "$l" ] && printf '%ss %x\n' "$l" $ls
printf 'sum %x\n' $sum
HD
chmod +x $T/hdbin/hd
zl() {   # zl <name> <want: lost|ok>: both answers on the tree as it is now, with od and with hd, then it's emptied
    a=$(env ROOT=$Z $SH -c ". $PWD/install/common/lib.sh; zygote_lost >/dev/null && echo lost || echo ok")
    b=$(env ROOT=$Z $SH -c ". $T/ts-zygote.sh; zygote_lost >/dev/null && echo lost || echo ok")
    c=$(env ROOT=$Z HMGAPI_TEST_HD=1 PATH=$T/hdbin:$PATH $SH -c ". $PWD/install/common/lib.sh; zygote_lost >/dev/null && echo lost || echo ok")
    d=$(env ROOT=$Z HMGAPI_TEST_HD=1 PATH=$T/hdbin:$PATH $SH -c ". $T/ts-zygote.sh; zygote_lost >/dev/null && echo lost || echo ok")
    check "zygote_lost: $1" "$2 $2 $2 $2" "$a $b $c $d"
    rm -rf $Z; mkdir -p $ZB $ZK $Z/system/xbin
}
patch() { printf "$2" | dd of="$1" bs=1 seek="$3" conv=notrunc 2>/dev/null; }   # patch <file> <printf bytes> <offset>
ELF() { printf "$EH"'stock' > "$1"; }
W1() { printf "$EH"'wrapper app_process.hmgapi-stock' > "$1"; }
W2() { printf "$EH"'wrapper app_process.hmgapi-stock /data/hmgapi/stock/system/bin/app_process' > "$1"; }
LP() { printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec /system/bin/app_process.real "$@"\n' > "$1"; }
rm -rf $Z; mkdir -p $ZB $ZK $Z/system/xbin
ELF $ZB/app_process;                                              zl "stock app_process" ok
                                                                  zl "no app_process" lost
: > $ZB/app_process;                                              zl "an empty app_process" lost
W1 $ZB/app_process; ELF $ZB/app_process.hmgapi-stock;             zl "1.x wrapper, its stock copy there" ok
W1 $ZB/app_process;                                               zl "1.x wrapper, no stock copy (#397)" lost
W1 $ZB/app_process; ELF $ZK/app_process;                          zl "1.x wrapper, no stock copy, a /data backup (1.x doesn't fall back)" lost
W1 $ZB/app_process; W1 $ZB/app_process.hmgapi-stock;              zl "1.x wrapper, its stock copy a wrapper (#400)" lost
W1 $ZB/app_process; LP $ZB/app_process.hmgapi-stock;             zl "1.x wrapper, its stock copy LivePatch's script (FORCE, #397)" lost
W2 $ZB/app_process; ELF $ZK/app_process;                          zl "2.0 wrapper, no stock copy, the /data backup (its fallback)" ok
W2 $ZB/app_process;                                               zl "2.0 wrapper, no stock copy, no backup" lost
LP $ZB/app_process; ELF $ZB/app_process.real;                     zl "LivePatch's script, stock .real" ok
LP $ZB/app_process;                                               zl "LivePatch's script, no .real" lost
LP $ZB/app_process; W1 $ZB/app_process.real;                      zl "LivePatch's script, .real a 1.x wrapper with no stock copy (#397)" lost
: > $Z/system/xbin/nemesis; ELF $ZB/app_process; W1 $ZB/app_process.real; zl "NEMESIS, stock app_process, .real a 1.x wrapper with no stock copy (#396)" lost
ELF $ZB/app_process; W1 $ZB/app_process.real;                    zl "no NEMESIS, stock app_process, .real left (nothing runs it)" ok
# a binary counts only in one piece (Isaac on #602)
printf '\177ELFstock' > $ZB/app_process;                          zl "only an ELF's first bytes (a write cut off)" lost
W1 $ZB/app_process; printf '\177ELF' > $ZB/app_process.hmgapi-stock; zl "1.x wrapper, its stock copy cut off" lost
W2 $ZB/app_process; printf "$EH" | dd bs=60 count=1 2>/dev/null > $ZK/app_process; zl "2.0 wrapper, the /data backup cut off in its program headers" lost
ELF $ZB/app_process; patch $ZB/app_process '\000\004' 68;         zl "a loaded segment past the end" lost
ELF $ZB/app_process; patch $ZB/app_process '\003' 18;              zl "not ARM" lost
ELF $ZB/app_process; patch $ZB/app_process '\006' 52;              zl "no loaded segment" lost
ELF $ZB/app_process; patch $ZB/app_process '\003' 16;              zl "a shared object (ET_DYN)" ok
ELF $ZB/app_process; patch $ZB/app_process '\002' 44; head -c 40 /dev/zero >> $ZB/app_process; zl "two program headers, both in the file" ok
exit $fail
