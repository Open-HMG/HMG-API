#!/bin/sh
# Off-car test of the USB stick installer (troubleShooter, as the DSP OTA runs it) on a
# fake head unit: install, update, uninstall from the stick; and an older release's NEMESIS
# listing uninstalled in NEMESIS Manager (HMG-API's uninstall runs).
# /system must come back byte-identical. Builds out/dist (tools/mkinstallers.sh) if it isn't there.
set -e
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
V=$(cat out/payload/VERSION 2>/dev/null)
UZ=$PWD/out/dist/hmgapi-$V-usb.zip
# made again when the build is newer than it (an old download would test old packaging)
[ -f "$UZ" ] && [ ! out/payload/BUILD -nt "$UZ" ] || tools/mkinstallers.sh >/dev/null
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/root; S=$T/stick
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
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
names() {   # names <zip>: what's wrong with its names, nothing if all is well
    unzip -Z1 "$1" | python3 -c '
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
check "no NEMESIS downloads any more" "" "$(ls out/dist/ | grep -i nemesis || true)"
for z in "$UZ" "$PWD/out/dist/hmgapi-$V-adb.zip"; do
    check "${z##*/}: every name fits a FAT stick, any case" "" "$(names "$z")"
done

mkdir -p $T/bin
printf '#!/bin/sh\n[ -f "$1" ] || exit 1\nset -- $(md5sum "$1"); echo "$1 $2"\n' > $T/bin/md5
printf '#!/bin/sh\nexit 0\n' > $T/bin/chown
chmod +x $T/bin/*
run() { set +e; out=$(cd ${CWD:-$T} && env PATH="$T/bin:$PATH" ROOT=$R CAPCHECK=0 HMGAPI_USB_DIRS="$T/none $S" $SH "$@" 2>&1); rc=$?; set -e; }
tree() { (cd $R/system && find . -type f | sort | while read f; do echo "$(md5sum < "$f" | cut -c1-32) $f"; done) }
installed() { [ -f $R/system/bin/hmgapid ] && [ -f $R/system/bin/app_process.hmgapi-stock ] && echo yes || echo no; }

mkdir -p $R/system/bin $R/system/lib $R/system/framework $R/system/etc $R/data/dalvik-cache $R/data/local/tmp
# a car's own app_process when tools/cars.py runs this on its stock tree (HMGAPI_CAR, docs/car-trees.md)
STOCK=${HMGAPI_CAR:+$HMGAPI_CAR/bin/app_process}
if [ -f "$STOCK" ]; then cp $STOCK $R/system/bin/app_process; else { printf '\177ELF'; head -c 9000 /dev/urandom; } > $R/system/bin/app_process; fi
chmod 755 $R/system/bin/app_process
printf 'echo qb stock\n' > $R/system/etc/qb_runtime.sh
BEFORE=$(tree)
# the stick, as tools/mkinstallers.sh lays it out, with this tree's scripts
mkdir -p $S/HMGAPI/install
P=$S/HMGAPI/install/payload; mkdir -p "${P%/*}"; cp -r out/payload $P
cp install/common/install.sh install/common/uninstall.sh install/common/lib.sh install/common/stock.txt install/common/app-pending.sh install/common/app-open.sh install/common/hook-check.sh install/common/after-nemesis.sh install/common/boot.sh $P/
[ -f "$STOCK" ] || echo "$(md5sum < $R/system/bin/app_process | cut -c1-32) test stock" > $P/stock.txt
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh MAPS.md5 > MANIFEST)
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
rm $R/system/xbin/nemesis
# only NEMESIS's LivePatch script left at app_process: refused, its own toast
mv $R/system/bin/app_process $T/ap.keep; printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec /system/bin/app_process.real "$@"\n' > $R/system/bin/app_process
cp $T/ap.keep $R/system/bin/app_process.real; NB4=$(tree)
run $TS
has "only the LivePatch script left: refused, naming it" "NEMESIS's LivePatch script is still on this unit" "$out"
check "... nothing changed" "yes no" "$([ "$(tree)" = "$NB4" ] && echo yes || echo no) $(installed)"
rm $R/system/bin/app_process.real; mv $T/ap.keep $R/system/bin/app_process

run $TS
has "stick install: done" "HMG-API installed, restarting" "$out"
check "stick install: exit 0" 0 $rc
check "stick install: HMG-API is in" yes "$(installed)"
has "install log on the stick" "installed. Restart the head unit" "$(cat $S/HMGAPI/install.log)"
check "staging cleaned up" no "$([ -e $R/data/local/tmp/hmgapi-usb ] && echo yes || echo no)"
run $TS
has "stick again: update over itself" "HMG-API's wrapper is in place" "$(cat $S/HMGAPI/install.log)"

: > $S/HMGAPI/UNINSTALL
run $TS
has "UNINSTALL on the stick: uninstalled" "HMG-API uninstalled, restarting" "$out"
check "/system byte-identical to stock" "$BEFORE" "$(tree)"
has "uninstall log on the stick" "HMG-API uninstalled" "$(cat $S/HMGAPI/install.log)"
rm -r $R/data/hmgapi
run $TS
has "UNINSTALL with nothing installed: says so" "HMG-API isn't installed. Nothing was changed" "$out"
rm $S/HMGAPI/UNINSTALL

# another car's app_process: refused, and HMGAPI/FORCE on the stick doesn't change that (off for now)
cp $R/system/bin/app_process $R/../app_process.mine
echo "another car" >> $R/system/bin/app_process
OTHER=$(tree)
run $TS
has "unknown app_process: refused, asks for an issue" "isn't a known stock build, so nothing was changed. HMG-API only takes app_process builds it has checked, and this one isn't checked yet. Please open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose" "$(cat $S/HMGAPI/install.log)"
has "... the toast says what happened and what to send" "HMG-API hasn't checked your car's software build yet, so nothing was changed. Please open an issue at github.com/Open-HMG/HMG-API with HMGAPI/install.log from this stick." "$out"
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
exit $fail
