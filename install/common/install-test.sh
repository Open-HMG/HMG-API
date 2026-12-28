#!/bin/sh
# EH: a printf format for the smallest ARM ELF32 binary in one piece (lib.sh is_runnable): the
# 52-byte header and one 84-byte loaded segment. The stand-ins' own text follows it.
EH='\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000\001\000\000\000\000\000\000\000\064\000\000\000\000\000\000\000\000\000\000\000\064\000\040\000\001\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\124\000\000\000\005\000\000\000\000\020\000\000'
# Off-car test of install.sh / uninstall.sh against a fake head unit: install,
# update, uninstall must leave /system byte-identical; refusals change nothing.
# UNIT_SH: the shell to run them with (busybox ash is closest to the unit's mksh).
# Needs out/payload (./build.sh payload).
set -e
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
PL=$PWD/out/payload
[ -f "$PL/MANIFEST" ] || { echo "run ./build.sh payload first"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/root
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
# stubs for the unit's tools
mkdir -p $T/bin
cat > $T/bin/md5 <<'MD5'
#!/bin/sh
# the unit's toolbox md5: any number of files, "<md5>  <path>" each (two spaces, toolbox/md5.c, as
# md5sum), an error on stderr and no line for one it can't read
exec md5sum "$@"
MD5
printf '#!/bin/sh\nexit 0\n' > $T/bin/chown
# Android's tools, for the app's install and open.sh: what they're asked goes to calls.log
printf '#!/bin/sh\necho "${FAKE_BOOT:-0}"\n' > $T/bin/getprop
printf '#!/bin/sh\necho "setprop $*" >> "%s/calls.log"\n' "$T" > $T/bin/setprop
# pm reads the apk through a helper that isn't root: a file others can't read is
# INSTALL_FAILED_INVALID_URI, as on the car (#187)
printf '#!/bin/sh\necho "pm $*" >> "%s/calls.log"\ncase "$1" in path) [ -n "$FAKE_HAVE_APP" ] && echo package:/data/app/hmgapi.app-1.apk ;; install) case "$(ls -l "$3" | cut -c8)" in r) echo "${FAKE_PM:-Success}" ;; *) echo "Failure [INSTALL_FAILED_INVALID_URI]" ;; esac ;; esac\nexit 0\n' "$T" > $T/bin/pm
printf '#!/bin/sh\necho "am $*" >> "%s/calls.log"\n' "$T" > $T/bin/am
# sync: what was on /system when it ran (the stock copy, and whether a wrapper was in yet)
printf '#!/bin/sh\nk=$(md5sum < "%s/system/bin/app_process.hmgapi-stock" 2>/dev/null | cut -c1-32)\na=$(md5sum < "%s/system/bin/app_process" | cut -c1-32)\nm=no; [ -d "%s/data/hmgapi/maps.new" ] && m=yes\necho "keep=${k:-none} app_process=$a maps_new=$m" >> "%s/sync.log"\n' "$R" "$R" "$R" "$T" > $T/bin/sync
chmod +x $T/bin/*
calls() { cat $T/calls.log 2>/dev/null || true; : > $T/calls.log; }
pv() { while IFS="=" read -r k v; do [ "$k" = "$1" ] && { echo "$v"; return; }; done < $R/data/hmgapi/public/progress; }   # the progress screen's file
run() { set +e; out=$(cd $T && env PATH="$T/bin:$PATH" ROOT=$R CAPCHECK=0 $SH "$@" 2>&1); rc=$?; set -e; }
tree() { (cd $R/system && find . -type f | sort | while read f; do echo "$(md5sum < "$f" | cut -c1-32) $f"; done) }

mkdir -p $R/system/bin $R/system/lib $R/system/framework $R/system/etc $R/data/dalvik-cache $R/dev
# a car's own app_process when tools/cars.py runs this on its stock tree (HMGAPI_CAR, docs/car-trees.md)
STOCK=${HMGAPI_CAR:+$HMGAPI_CAR/bin/app_process}
if [ -f "$STOCK" ]; then cp $STOCK $R/system/bin/app_process; else { printf "$EH"''; head -c 9000 /dev/urandom; } > $R/system/bin/app_process; fi   # a binary: nothing else is taken for stock
chmod 755 $R/system/bin/app_process
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > $R/system/etc/install-recovery.sh; chmod 755 $R/system/etc/install-recovery.sh
printf 'RED="\\x1b[1;31m"\necho qb stock\n# NEMESIS_QB_HOOK\nnemesis watchdog' > $R/system/etc/qb_runtime.sh   # backslashes and no newline at the end: the uninstall still gives these bytes back
echo stock > $R/system/lib/libc.so
# NEMESIS: uninstall <id> runs the package's preuninstall as native/pkg.c does (cwd the package,
# the caller's environment), then removes it; every call goes to nemesis.log. A package another
# one depends on (its depends= names it) isn't uninstalled: exit 4, as NEMESIS does.
mkdir -p $R/system/xbin $R/data/nemesis/apps
cat > $R/system/xbin/nemesis <<NEM
#!/bin/sh
echo "nemesis \$* sync=\${HMGAPI_NEMESIS_SYNC:-}" >> $T/nemesis.log
[ "\$1" = uninstall ] || exit 0
for o in $R/data/nemesis/apps/*/NEMESIS.data; do
    [ -f "\$o" ] || continue
    case ",\$(sed -n 's/^depends="\(.*\)"\$/\1/p' "\$o")," in *",\$2,"*|*",\$2@"*) echo "dependent \$o"; exit 4 ;; esac
done
A=$R/data/nemesis/apps/\$2
(cd "\$A" && ROOT=$R $SH scripts/preuninstall.sh) || { echo "preuninstall failed: package stays"; exit 5; }
rm -rf "\$A"
NEM
chmod 755 $R/system/xbin/nemesis
BEFORE=$(tree)
# the payload's binaries, with this tree's scripts (so a script edit needs no rebuild)
P=$T/payload; cp -r $PL $P
cp install/common/install.sh install/common/uninstall.sh install/common/lib.sh install/common/stock.txt install/common/app-pending.sh install/common/app-open.sh install/common/hook-check.sh install/common/after-nemesis.sh install/common/boot.sh $P/
rm -rf $P/nemesis; mkdir -p $P/nemesis/scripts $P/nemesis/mod/scripts
cp install/nemesis/scripts/preuninstall.sh $P/nemesis/scripts/; cp install/nemesis/mod/scripts/preuninstall.sh $P/nemesis/mod/scripts/
[ -f "$STOCK" ] || echo "$(md5sum < $R/system/bin/app_process | cut -c1-32) test stock" > $P/stock.txt
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)

# refusals first: nothing may change
# NEMESIS is installed here (the fake nemesis above): a new install stops (2.0: never alongside NEMESIS)
run $P/install.sh $P
check "NEMESIS installed, HMG-API not: new install refused" 1 $rc
has "... saying why" "NEMESIS is installed on this unit, and HMG-API isn't installed alongside NEMESIS, so nothing was changed." "$out"
check "... and names no way around it" "" "$(echo "$out" | grep -i -e force -e WITH_NEMESIS || true)"
check "... nothing changed" "$BEFORE" "$(tree)"
mv $R/system/xbin/nemesis $T/nemesis.off; mkdir -p $R/system/app; : > $R/system/app/NEMESIS.apk
run $P/install.sh $P
has "NEMESIS's app alone: still NEMESIS, refused" "HMG-API isn't installed alongside NEMESIS" "$out"
rm $R/system/app/NEMESIS.apk; rmdir $R/system/app 2>/dev/null || true
# NEMESIS gone, but what a finished Wipe NEMESIS doesn't leave is still here (lib.sh,
# nemesis_leftover): refused too, each named, nothing changed. /data/nemesis is still here (the
# fake NEMESIS's packages): the stops come first, and the folder alone is only a warning (below)
NB4=$(tree)
# app_process.real left with NEMESIS gone (a wipe leaves it when LivePatch's script wasn't at
# app_process): nothing runs it, so a warning, not a stop. The install checks it like app_process,
# puts the wrapper in both, and the uninstall gives both their stock bytes back. On a copy of the
# unit, so the refusals below still start from stock
cp -a $R $T/root.keep
cp $R/system/bin/app_process $R/system/bin/app_process.real
run $P/install.sh $P
check "NEMESIS gone, app_process.real left: installed" 0 $rc
has "... with a warning naming it" "warning: /system/bin/app_process.real is still there (NEMESIS LivePatch's; a Wipe NEMESIS leaves it" "$out"
check "... the wrapper in app_process and in .real" "$(md5sum < $P/app_process)|$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process)|$(md5sum < $R/system/bin/app_process.real)"
run $R/data/hmgapi/uninstall.sh
RL=$(md5sum < $R/system/bin/app_process.real 2>/dev/null || echo none); rm -f $R/system/bin/app_process.real
check "... the uninstall: .real stock again, and the rest of /system as before the install" "0|$(md5sum < $T/root.keep/system/bin/app_process)|$NB4" "$rc|$RL|$(tree)"
rm -rf $R; mv $T/root.keep $R
# a copy onto /system that fails part-way (it's full): the half-written file doesn't stay, using up
# the room that's left
CP=$(command -v cp)
for f in lpatch app_process.hmgapi-stock; do
    cp -a $R $T/root.keep
    printf '#!/bin/sh\nfor a; do :; done\ncase "$a" in */%s.hmgapi-new) echo half > "$a"; exit 1 ;; esac\nexec %s "$@"\n' $f "$CP" > $T/bin/cp; chmod +x $T/bin/cp
    run $P/install.sh $P
    rm $T/bin/cp
    has "a copy onto /system that fails ($f): the install stops" "FAIL: copy ${f%.hmgapi-stock}" "$out"
    check "... no half-written file left" "" "$(cd $R/system && find . -name '*.hmgapi-new')"
    rm -rf $R; mv $T/root.keep $R
done
ln -s toolbox $R/system/bin/ls; ln -s /data/nemesis/livepatch/stock/system/lib/libc.so $R/system/lib/libm.so
run $P/install.sh $P
has "... a link from /system into /data (LivePatch's farm) left: refused, the stock-style link not counted" "1 files in /system are links into /data, as NEMESIS LivePatch makes them (the first: /system/lib/libm.so)" "$out"
check "... nothing changed" "$NB4" "$(tree)"
rm $R/system/lib/libm.so $R/system/bin/ls
mv $T/nemesis.off $R/system/xbin/nemesis
BEFORE=$(tree)
# from here on, the maintainers' variable: the tests below check HMG-API's work under NEMESIS
# (the "keep NEMESIS, remove HMG-API" path and units that have both from older releases need it)
HMGAPI_WITH_NEMESIS=1; export HMGAPI_WITH_NEMESIS
cp $R/system/bin/app_process $T/real; echo x >> $R/system/bin/app_process
run $P/install.sh $P
has "unknown app_process refused" "isn't a known stock build, so nothing was changed" "$out"
check "... the progress screen says failed, with the reason" "install failed yes" "$(pv op) $(pv state) $(pv result | grep -q "isn't a known stock build" && echo yes)"
has "... asks for an issue with the line, the car and its software" "and this one isn't checked yet. Please open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose with this line, your car and its head unit software version (e.g. 260507), and we'll add your build." "$out"
check "... and names no way to force it (maintainers only, for now)" "" "$(echo "$out" | grep -i 'force' || true)"
check "refusal exit code" 1 $rc
check "nothing installed" no "$([ -e $R/system/bin/hmgapid ] && echo yes || echo no)"
cp $T/real $R/system/bin/app_process
echo junk >> $P/lpatch
run $P/install.sh $P
has "damaged payload refused" "payload file lpatch is damaged" "$out"
cp $PL/lpatch $P/lpatch
mv $P/maps $T/maps.away   # unzipped where MAPS.md5 and maps/ were one name (beta 3 and earlier)
run $P/install.sh $P
has "payload without its hook maps refused" "the hook maps folder (payload/maps) is missing" "$out"
has "... before anything changed" "Nothing was changed." "$out"
mv $T/maps.away $P/maps
# #624: a MANIFEST that's empty, missing or cut short says nothing about the files, so a damaged
# wrapper beside it went over app_process
cp $P/MANIFEST $T/manifest.keep; cp $P/app_process $T/wrapper.keep
refused_as_was() {   # <what> <words of the refusal>: the install stops there and /system is as it was
    run $P/install.sh $P
    check "$1: refused" 1 $rc
    has "... saying why" "$2" "$out"
    check "... /system unchanged" "$BEFORE" "$(tree)"
}
: > $P/app_process
: > $P/MANIFEST
refused_as_was "an empty MANIFEST, a 0-byte wrapper" "payload file MANIFEST is damaged or missing"
rm $P/MANIFEST
refused_as_was "no MANIFEST" "payload file MANIFEST is damaged or missing"
sed -n '1,2p' $T/manifest.keep > $P/MANIFEST
refused_as_was "a MANIFEST cut short after a line" "payload file MANIFEST doesn't list app_process, so it's damaged"
{ sed -n '1,2p' $T/manifest.keep; printf 50e8763781; } > $P/MANIFEST
refused_as_was "... inside an md5" "payload file MANIFEST is damaged or missing"
{ sed -n '1,2p' $T/manifest.keep; sed -n 3p $T/manifest.keep | tr -d '\n'; } > $P/MANIFEST
refused_as_was "... before a line's end: that line is still checked" "payload file app_process is damaged or missing"
cp $T/manifest.keep $P/MANIFEST; cp $T/wrapper.keep $P/app_process
# a bad stick: whole on every read but one, the one install.sh goes by
short_read() {   # <exit>: cat's first read of MANIFEST ends after two lines
    printf '#!/bin/sh\ncase $1 in */MANIFEST) [ -e "%s/short.done" ] || { : > "%s/short.done"; head -2 "$1"; exit %s; } ;; esac\nexec /bin/cat "$@"\n' "$T" "$T" "$1" > $T/bin/cat
    chmod +x $T/bin/cat; rm -f $T/short.done
}
short_read 0
refused_as_was "MANIFEST read short once, by the install itself" "payload file MANIFEST doesn't list app_process, so it's damaged"
short_read 1
refused_as_was "... with a read error" "payload file MANIFEST is damaged or missing"
rm -f $T/bin/cat $T/short.done
cp $T/wrapper.keep $P/app_process
# every file the installer uses has to be listed, and it asks for exactly what build.sh lists
for f in hmgapid lpatch libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar boot.sh MAPS.md5; do
    grep -v " $f\$" $T/manifest.keep > $P/MANIFEST
    run $P/install.sh $P
    has "a MANIFEST without $f: refused" "payload file MANIFEST doesn't list $f, so it's damaged" "$out"
done
check "... /system unchanged" "$BEFORE" "$(tree)"
check "the files install.sh wants listed: build.sh's MANIFEST, bar nemesis/" "$(cut -c35- $PL/MANIFEST | grep -v / | xargs)" "$(sed -n 's/^PAYLOAD_FILES="\(.*\)"$/\1/p' install/common/install.sh)"
# the hook maps with an empty list of their own: before anything changes, not once the wrapper is in
cp $P/MAPS.md5 $T/maps.keep; : > $P/MAPS.md5
sed "s/.* MAPS.md5\$/$(md5sum < $P/MAPS.md5 | cut -c1-32)  MAPS.md5/" $T/manifest.keep > $P/MANIFEST
refused_as_was "hook maps with an empty MAPS.md5" "hook map file MAPS.md5 is damaged or missing"
cp $T/maps.keep $P/MAPS.md5
# a payload whose MANIFEST fits a file that isn't a whole wrapper (packed damaged)
bad_wrapper() {   # <what>: $P/app_process is that file
    sed "s/.* app_process\$/$(md5sum < $P/app_process | cut -c1-32)  app_process/" $T/manifest.keep > $P/MANIFEST
    refused_as_was "$1 as the payload's app_process" "payload file app_process isn't HMG-API's wrapper in one piece (copy the payload again). Nothing was changed."
}
: > $P/app_process; bad_wrapper "a 0-byte file"
{ head -c 3000 $T/wrapper.keep; printf app_process.hmgapi-stock; } > $P/app_process; bad_wrapper "a wrapper cut short"
cp $T/real $P/app_process; echo x >> $P/app_process; bad_wrapper "another binary"
cp $T/wrapper.keep $P/app_process; cp $T/manifest.keep $P/MANIFEST
# ... and one that goes bad after those checks (a stand-in sync empties it once the stock copy is
# in): asked again right before it would go over app_process
cp -a $R $T/root.keep; mv $T/bin/sync $T/bin/sync.real
printf '#!/bin/sh\n[ -f "%s/system/bin/app_process.hmgapi-stock" ] && : > "%s/app_process"\nexit 0\n' "$R" "$P" > $T/bin/sync; chmod +x $T/bin/sync
run $P/install.sh $P
check "the payload's app_process emptied during the install: refused" 1 $rc
has "... saying why" "payload file app_process isn't HMG-API's wrapper in one piece any more, so it wasn't written" "$out"
check "... the unit's app_process as it was" "$(md5sum < $T/root.keep/system/bin/app_process)" "$(md5sum < $R/system/bin/app_process)"
check "... hooks not turned on" no "$([ -e $R/data/hmgapi/hook/enable ] && echo yes || echo no)"
# ... or changes but still looks like a whole wrapper: the MANIFEST's md5 is what counts, not its own
rm -rf $R; cp -a $T/root.keep $R; cp $T/wrapper.keep $P/app_process
printf '#!/bin/sh\n[ -f "%s/system/bin/app_process.hmgapi-stock" ] && echo x >> "%s/app_process"\nexit 0\n' "$R" "$P" > $T/bin/sync
run $P/install.sh $P
check "the payload's app_process changed during the install, still a wrapper by its looks: refused" 1 $rc
has "... saying why" "md5 mismatch after copying app_process: it isn't the file MANIFEST lists, so /system/bin/app_process stays as it was (copy the payload again)" "$out"
check "... the unit's app_process as it was" "$(md5sum < $T/root.keep/system/bin/app_process)" "$(md5sum < $R/system/bin/app_process)"
check "... no half copy left, hooks not turned on" "no no" "$([ -e $R/system/bin/app_process.hmgapi-new ] && echo yes || echo no) $([ -e $R/data/hmgapi/hook/enable ] && echo yes || echo no)"
rm -rf $R; mv $T/root.keep $R; mv $T/bin/sync.real $T/bin/sync
cp $T/wrapper.keep $P/app_process
# put on its own: a missing or empty source never counts as "already in"
sed -n -e '/^listed() {/p' -e '/^put() {/,/^}/p' $P/install.sh > $T/put.sh; mkdir -p $T/put/d; : > $T/put/empty; : > $T/put/d/empty; echo x > $T/put/file
put_one() {   # <payload file>
    env PATH="$T/bin:$PATH" $SH -c '. "$1/lib.sh"; . "$2/put.sh"; P=$2/put; ROOT=$2/put; LOG=/dev/null; LISTED=$(cd "$P" && md5sum empty file; echo "d41d8cd98f00b204e9800998ecf8427e  none"; echo "d41d8cd98f00b204e9800998ecf8427e  other"); fail() { echo "FAIL: $1"; exit 1; }; put "$3" "/d/$3" 644 root; echo in' sh "$P" "$T" "$1" 2>/dev/null
}
check "put: a missing file, its target missing too: refused" "FAIL: payload file none is missing or empty (copy the payload again)" "$(put_one none)"
check "... an empty one, its target empty too: refused" "FAIL: payload file empty is missing or empty (copy the payload again)" "$(put_one empty)"
check "... a file: in" "installed /d/file|in|x" "$(put_one file | tr '\n' '|')$(cat $T/put/d/file)"
echo y > $T/put/other
check "... a file that isn't the one listed: refused, nothing left behind" "FAIL: md5 mismatch after copying other: it isn't the file MANIFEST lists, so /d/other stays as it was (copy the payload again)|no" "$(put_one other)|$(ls $T/put/d | grep other || echo no)"
echo z > $T/put/unlisted
check "... one that isn't listed at all: refused" "FAIL: payload file unlisted is missing or empty (copy the payload again)" "$(put_one unlisted)"
# the engine's HTTPS library goes into /data before /system changes: when it can't, the
# install stops with /system as it was (not with the wrapper in and the maps and app skipped)
if [ -f $P/libhmgapi_fetch.so ]; then
    mkdir -p $R/data/hmgapi; : > $R/data/hmgapi/lib   # a file where its folder goes
    run $P/install.sh $P
    check "HTTPS library can't be kept: refused" 1 $rc
    has "... said, before /system" "keep the engine's HTTPS library in $R/data/hmgapi/lib, so nothing on /system was changed" "$out"
    check "... /system unchanged" "$BEFORE" "$(tree)"
    rm -rf $R/data/hmgapi
else
    echo "skip  HTTPS library before /system (no libhmgapi_fetch.so in the payload)"
fi
check "still stock after refusals" "$BEFORE" "$(tree)"

rm -f $T/sync.log
run $P/install.sh $P
has "install finishes" "installed. Restart the head unit" "$out"
# what doesn't stop an install is still said (lib.sh, boot_script_foreign): this unit's boot
# scripts are NEMESIS's, with its lines in them
has "... warns of install-recovery.sh's other lines (no stock build has the file)" "warning: /system/etc/install-recovery.sh has 2 lines that aren't HMG-API's, and stock firmware has no such file: another tool's boot steps (NEMESIS's start" "$out"
has "... and of qb_runtime.sh not being a stock version" "warning: /system/etc/qb_runtime.sh isn't a stock version HMG-API knows with HMG-API's block taken out: other lines in it run at every start (NEMESIS's boot hook is in it" "$out"
check "... both, once each" 2 "$(echo "$out" | grep -c '^warning: /system/etc/')"
# ... and /data/nemesis (here the fake NEMESIS's): a warning, the last one
check "... NEMESIS's folder: the last warning" "warning: /data/nemesis, NEMESIS's own folder, is still there (a finished Wipe NEMESIS deletes it). Nothing runs it without NEMESIS, so HMG-API goes on." "$(echo "$out" | grep '^warning:' | tail -1)"
has "... in install.log too" "warning: /system/etc/qb_runtime.sh" "$(cat $R/data/hmgapi/install.log)"
check "... no half install to warn of (a first install)" 0 "$(echo "$out" | grep -c "install record isn't" || true)"
# every file now goes in through a sync of its own (copied beside, synced, renamed), so the first
# sync can come before the stock copy exists: what matters is one with the stock copy made while
# app_process is still stock, before the wrapper goes over it
check "the stock copy reaches storage (sync) before the wrapper is written" "keep=$(md5sum < $T/real | cut -c1-32) app_process=$(md5sum < $T/real | cut -c1-32)" "$(grep -m1 "^keep=$(md5sum < $T/real | cut -c1-32) " $T/sync.log | sed 's/ maps_new=.*//')"
check "the hook maps reach storage (sync) before they replace the old ones (#470)" yes "$(grep -q 'maps_new=yes' $T/sync.log && echo yes || echo no)"
check "app_process is the wrapper" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process)"
check "stock app_process kept beside it" "$(md5sum < $T/real)" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
check "stock app_process backed up" "$(md5sum < $T/real)" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
# modes as ls prints them (no GNU stat -c: macOS's stat differs)
modes() { for f; do ls -ld "$f" | cut -c1-10; done | xargs; }
check "... runnable by any caller, as the wrapper's fallback needs (folders 711, file 755)" "drwx--x--x drwx--x--x drwx--x--x -rwxr-xr-x" "$(cd $R/data/hmgapi/stock && modes . system system/bin system/bin/app_process)"
if [ -d $R/data/hmgapi/stock/system/etc ]; then
    check "... other backups stay root only" "drwx------" "$(modes $R/data/hmgapi/stock/system/etc)"
else
    echo "skip  other backups stay root only (no other backup in this install)"
fi
for f in bin/hmgapid bin/lpatch lib/libhmgapi_hook.so framework/hmgapi-hook.jar; do
    check "installed $f" "$(md5sum < $P/${f##*/})" "$(md5sum < $R/system/$f 2>/dev/null)"
done
check "the engine's HTTPS library in /data (nothing on /system for it)" "$(md5sum < $P/libhmgapi_fetch.so)" "$(md5sum < $R/data/hmgapi/lib/libhmgapi_fetch.so 2>/dev/null)"
check "... readable, not writable by others" "-rw-r--r--" "$(ls -l $R/data/hmgapi/lib/libhmgapi_fetch.so | cut -c1-10)"
check "... not under /system" no "$([ -e $R/system/lib/libhmgapi_fetch.so ] && echo yes || echo no)"
check "the audio effects test-load library in /data too" "$(md5sum < $P/libhmgapi_fxprobe.so)" "$(md5sum < $R/data/hmgapi/lib/libhmgapi_fxprobe.so 2>/dev/null)"
check "... readable, not writable by others" "-rw-r--r--" "$(ls -l $R/data/hmgapi/lib/libhmgapi_fxprobe.so | cut -c1-10)"
check "boot hook in install-recovery.sh" 1 "$(grep -c 'HMGAPI_HOOK begin' $R/system/etc/install-recovery.sh)"
check "boot hook in qb_runtime.sh" 1 "$(grep -c 'HMGAPI_HOOK begin' $R/system/etc/qb_runtime.sh)"
check "boot hook: only hmgapid boot, which returns at once (NEMESIS's start comes after it)" "if [ -x /system/bin/hmgapid ]; then /system/bin/hmgapid boot; fi" "$(sed -n 3p $R/system/etc/install-recovery.sh)"
check "... and NEMESIS's own lines still follow it" "# NEMESIS|nemesis watchdog" "$(sed -n 5p $R/system/etc/install-recovery.sh)|$(sed -n 6p $R/system/etc/install-recovery.sh)"
check "boot.sh (the boot steps hmgapid boot runs) kept, root only" "-rwx------" "$(ls -l $R/data/hmgapi/boot.sh | cut -c1-10)"
check "this boot marked done, so a boot service NEMESIS starts after the install runs no boot steps (no engine recover mid-install)" yes "$([ -f $R/dev/.hmgapi-boot ] && echo yes)"
check "hooks on at the next start" "yes" "$([ -f $R/data/hmgapi/hook/enable ] && echo yes)"
check "updates off by default" '{"updates": false}' "$(cat $R/data/hmgapi/settings/hmgapi.json)"
check "/data/hmgapi: traverse only for apps" "drwx--x--x" "$(ls -ld $R/data/hmgapi | cut -c1-10)"
check "Android down: app kept for later, readable by the package manager" "-rw-r--r--" "$(ls -l $R/data/hmgapi/public/HmgApi.apk | cut -c1-10)"
check "... and its installer kept" yes "$([ -f $R/data/hmgapi/app-pending.sh ] && echo yes)"
has "boot.sh starts it while the app waits" "app-pending.sh" "$(cat $R/data/hmgapi/boot.sh)"
check "uninstaller kept on the unit" yes "$([ -f $R/data/hmgapi/uninstall.sh ] && echo yes)"
check "a copy of the app kept, readable by the package manager" "-rw-r--r--" "$(ls -l $R/data/hmgapi/HmgApi.apk | cut -c1-10)"
check "open.sh kept" yes "$([ -f $R/data/hmgapi/open.sh ] && echo yes)"
check "hook-check.sh kept, root only" "-rwx------" "$(ls -l $R/data/hmgapi/hook-check.sh | cut -c1-10)"
check "after-nemesis.sh kept, root only" "-rwx------" "$(ls -l $R/data/hmgapi/after-nemesis.sh | cut -c1-10)"
check "... NEMESIS on the unit at the install: marked, so HMG-API checks itself once it's gone" yes "$([ -f $R/data/hmgapi/state/nemesis.seen ] && echo yes)"
has "boot.sh: after-nemesis.sh after hook-check.sh" 'sh $D/hook-check.sh; [ ! -f $D/after-nemesis.sh ] || sh $D/after-nemesis.sh' "$(cat $R/data/hmgapi/boot.sh)"
has "boot.sh: puts a rewritten boot script's block back (hook-check.sh)" "hook-check.sh" "$(cat $R/data/hmgapi/boot.sh)"
check "the hooks for older releases' NEMESIS listings kept, for engine nemesis-sync" yes "$([ -f $R/data/hmgapi/nemesis/scripts/preuninstall.sh ] && [ -f $R/data/hmgapi/nemesis/mod/scripts/preuninstall.sh ] && echo yes)"
has "boot.sh: engine nemesis-sync when NEMESIS is there" "engine nemesis-sync" "$(cat $R/data/hmgapi/boot.sh)"
check "hook maps installed" yes "$([ -f $R/data/hmgapi/maps/kia/ev6/usa/260507/car.json ] && [ -s $R/data/hmgapi/maps/points.txt ] && echo yes)"
has "install record" "file $(md5sum < $P/app_process | cut -c1-32) /system/bin/app_process" "$(cat $R/data/hmgapi/installed.txt)"
check "progress: a first install, done at step 6 of 6, the owner restarts" "install done 6 6 owner" "$(pv op) $(pv state) $(pv step) $(pv steps) $(pv restart)"
has "... the install log has each step" "[3/6] Putting HMG-API's files on /system" "$(cat $R/data/hmgapi/install.log)"
# the md5 stand-in writes the unit's toolbox lines ("<md5>  <path>"): every list checked 64 files a call
check "... and its md5 checks took the fast path (no file-at-a-time note)" 0 "$(grep -c 'checked a file at a time' $R/data/hmgapi/install.log)"
echo '{"updates": true}' > $R/data/hmgapi/settings/hmgapi.json

run $P/install.sh $P
has "update over itself" "HMG-API's wrapper is in place" "$out"
check "update keeps the stock copy" "$(md5sum < $T/real)" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
check "update keeps one boot hook" 1 "$(grep -c 'HMGAPI_HOOK begin' $R/system/etc/install-recovery.sh)"
check "update keeps the owner's settings" '{"updates": true}' "$(cat $R/data/hmgapi/settings/hmgapi.json)"
check "progress: an update, done" "update done" "$(pv op) $(pv state)"
has "... checks the stock copy by md5" "app_process.hmgapi-stock: stock (" "$out"
# installing again is a way to turn the hooks back on: the boot guard and hook/disable reset, the
# count written whole beside the old one and renamed over it (an empty one would keep them off)
HK=$R/data/hmgapi/hook
echo 6 > $HK/starts; ln $HK/starts $T/starts.old; echo "row 6 0" > $HK/tripped; : > $HK/disable; echo owner > $R/data/hmgapi/SAFE
run $P/install.sh $P
check "the hooks were off: installing again turns them on" "0 no no yes" "$(cat $HK/starts) $([ -e $HK/tripped ] && echo yes || echo no) $([ -e $HK/disable ] && echo yes || echo no) $([ -e $HK/enable ] && echo yes || echo no)"
check "... the count renamed into place, not written over; nothing left beside it" "6 no" "$(cat $T/starts.old) $([ -e $HK/starts.new ] && echo yes || echo no)"
check "... safe mode stays as the owner set it" owner "$(cat $R/data/hmgapi/SAFE)"
rm -f $R/data/hmgapi/SAFE $T/starts.old

# an update checks the stock copy by the md5 of the whole file, as a new install checks
# app_process: one that only starts like a binary (cut short, zero-filled, changed) comes back
# from the stock backup, and with no stock backup it's refused, nothing changed
K=$R/system/bin/app_process.hmgapi-stock; KB=$R/data/hmgapi/stock/system/bin/app_process
dd if=$T/real of=$T/bad.short bs=1024 count=2 2>/dev/null                  # cut short: still starts with ELF
dd if=/dev/zero of=$T/bad.zero bs=1 count=$(($(wc -c < $T/real))) 2>/dev/null   # zero-filled, the same size
{ cat $T/real; echo x; } > $T/bad.elf                                      # ELF, the wrong md5
for bad in short zero elf; do
    cp $T/bad.$bad $K
    run $P/install.sh $P
    check "update, stock copy $bad: works" 0 $rc
    has "... said: put back from the stock backup" "app_process.hmgapi-stock md5 $(md5sum < $T/bad.$bad | cut -c1-32) isn't a known stock build (a copy cut short or damaged?): putting it back from the stock backup (" "$out"
    check "... the stock copy is stock again" "$(md5sum < $T/real)" "$(md5sum < $K)"
    check "... the backup kept" "$(md5sum < $T/real)" "$(md5sum < $KB)"
    check "... the wrapper in place" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process)"
done
mv $KB $T/bak.away
for bad in short zero elf; do
    cp $T/bad.$bad $K; B4=$(tree)
    run $P/install.sh $P
    check "update, stock copy $bad, no stock backup: refused" 1 $rc
    has "... said" "app_process.hmgapi-stock, the stock copy HMG-API's wrapper runs, has md5 $(md5sum < $T/bad.$bad | cut -c1-32), which isn't a known stock build (it may have been cut short or damaged), and there's no stock backup to put it back from, so nothing was changed." "$out"
    check "... names no way to force it" "" "$(echo "$out" | grep -i force || true)"
    check "... /system unchanged" "$B4" "$(tree)"
done
cp $T/bad.short $T/bak.bad; mv $T/bak.bad $KB; cp $T/bad.elf $K   # a backup that isn't stock either
run $P/install.sh $P
check "update, stock copy and backup both unknown: refused" 1 $rc
cp $T/bad.elf $KB   # a forced install of a build stock.txt doesn't know: both copies the same
export HMGAPI_FORCE=1; run $P/install.sh $P; unset HMGAPI_FORCE
check "... HMGAPI_FORCE=1 (maintainers, over adb): goes on" 0 $rc
has "... with a warning" "WARNING: app_process.hmgapi-stock md5 $(md5sum < $T/bad.elf | cut -c1-32) isn't a known stock build" "$out"
mv $T/bak.away $KB; cp $T/real $K
run $P/install.sh $P
check "stock copy and backup stock again: update works" "0|$(md5sum < $T/real)" "$rc|$(md5sum < $K)"
HMGAPI_SOURCE=usb; export HMGAPI_SOURCE; run $P/install.sh $P; unset HMGAPI_SOURCE
check "progress: from the USB stick, the unit restarts by itself" "usb auto" "$(pv source) $(pv restart)"

# the app's install with Android up (stand-ins for pm and the rest)
rm -f $R/data/hmgapi/public/HmgApi.apk; calls >/dev/null
# export, then unset: VAR=1 run (a function) leaves VAR set after it in bash 3.2's sh (macOS)
export FAKE_BOOT=1 FAKE_PM='Failure [INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES]' HMGAPI_TEST_ANDROID=1; run $P/install.sh $P; unset FAKE_BOOT FAKE_PM HMGAPI_TEST_ANDROID
has "app install failed: said, with the ways to fix it" "WARNING: the HMG-API app didn't install (what pm said is in install.log). It's tried again at the next restart; or NEMESIS Manager > HMG-API > Launch" "$out"
has "... and what pm said, on the line after it" "Launch, or over adb: hmgapid sh 'sh /data/hmgapi/open.sh'
Failure [INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES]" "$out"
check "... kept waiting, so the next restart tries again" yes "$([ -f $R/data/hmgapi/public/HmgApi.apk ] && echo yes)"
c=$(calls)
has "... pm ran with sys.boot_completed 0" "setprop sys.boot_completed 0
pm install -r $R/data/hmgapi/public/HmgApi.apk
setprop sys.boot_completed 1" "$c"
has "... a toast on the screen" "Restart the head unit to try again, or use Launch in NEMESIS Manager" "$c"
export FAKE_BOOT=1 HMGAPI_TEST_ANDROID=1; run $P/install.sh $P; unset FAKE_BOOT HMGAPI_TEST_ANDROID
has "app install works: said" "installed the HMG-API app" "$out"
check "... nothing left waiting" no "$([ -f $R/data/hmgapi/public/HmgApi.apk ] && echo yes || echo no)"
# the USB installer stages the payload with umask 077: pm still gets a copy it can read (#187)
chmod 600 $P/HmgApi.apk
export FAKE_BOOT=1 HMGAPI_TEST_ANDROID=1; run $P/install.sh $P; unset FAKE_BOOT HMGAPI_TEST_ANDROID
chmod 644 $P/HmgApi.apk
has "app staged root-only (USB): installed all the same" "installed the HMG-API app" "$out"
check "... nothing left waiting" no "$([ -f $R/data/hmgapi/public/HmgApi.apk ] && echo yes || echo no)"

# open.sh: open the app, installing it first if it's missing
calls >/dev/null
export FAKE_BOOT=1 FAKE_HAVE_APP=1; run $R/data/hmgapi/open.sh; unset FAKE_BOOT FAKE_HAVE_APP
check "open.sh: app there, opened (quietly: Manager would toast any output)" "" "$out"
check "... nothing installed" "pm path hmgapi.app
am start -n hmgapi.app/.MainActivity" "$(calls)"
cp $P/HmgApi.apk $R/data/hmgapi/public/HmgApi.apk
export FAKE_BOOT=1; run $R/data/hmgapi/open.sh; unset FAKE_BOOT
check "open.sh: app missing, installed from the kept copy, then opened" "HMG-API: installed the app" "$out"
has "... pm on the kept copy, then am start" "pm install -r $R/data/hmgapi/HmgApi.apk
setprop sys.boot_completed 1
am start -n hmgapi.app/.MainActivity" "$(calls)"
check "... nothing left waiting" no "$([ -f $R/data/hmgapi/public/HmgApi.apk ] && echo yes || echo no)"
export FAKE_BOOT=1 FAKE_PM='Failure [X]'; run $R/data/hmgapi/open.sh; unset FAKE_BOOT FAKE_PM
check "open.sh: install fails, says why" "1 HMG-API: the app didn't install: Failure [X]" "$rc $out"
check "... once (Manager toasts the output; no toast of its own)" "" "$(calls | grep TOAST || true)"
run $R/data/hmgapi/open.sh
check "open.sh: Android not up" "1 HMG-API: Android isn't up yet: try again in a minute" "$rc $out"
mv $R/data/hmgapi/HmgApi.apk $T/apk.away
export FAKE_BOOT=1; run $R/data/hmgapi/open.sh; unset FAKE_BOOT
has "open.sh: no copy of the app" "there's no copy to install: install HMG-API again" "$out"
mv $T/apk.away $R/data/hmgapi/HmgApi.apk

# listed in NEMESIS: HMG-API and mods, demo's package with an older script copy that would uninstall,
# user's depending on base's (its "requires"), which sorts first
for id in hmgapi hmgapi.demo hmgapi.base hmgapi.user; do
    mkdir -p $R/data/nemesis/apps/$id/scripts $R/data/nemesis/apps/$id/mod
    printf '[nemesis]\nid=%s\npackage-version=1.0.0\n' $id > $R/data/nemesis/apps/$id/NEMESIS.data
    [ $id = hmgapi ] || { echo ${id#hmgapi.} > $R/data/nemesis/apps/$id/mod/id; echo 'depends="hmgapi@>=1.0"' >> $R/data/nemesis/apps/$id/NEMESIS.data; }
done
echo 'depends="hmgapi@>=1.0,hmgapi.base@>=1.0.0"' >> $R/data/nemesis/apps/hmgapi.user/NEMESIS.data
cp install/nemesis/scripts/*.sh $R/data/nemesis/apps/hmgapi/scripts/
printf '#!/system/bin/sh\necho "old script: would remove the mod"\nexit 1\n' > $R/data/nemesis/apps/hmgapi.demo/scripts/preuninstall.sh
: > $T/nemesis.log
run $R/data/hmgapi/uninstall.sh
check "progress: the uninstall, done" "uninstall done 4 4" "$(pv op) $(pv state) $(pv step) $(pv steps)"
has "uninstall finishes" "HMG-API uninstalled" "$out"
check "... NEMESIS: the mods' packages unlisted first (base again once user's is gone), then HMG-API's, list-only" \
    "nemesis uninstall hmgapi.base sync=1|nemesis uninstall hmgapi.demo sync=1|nemesis uninstall hmgapi.user sync=1|nemesis uninstall hmgapi.base sync=1|nemesis uninstall hmgapi sync=1" \
    "$(tr '\n' '|' < $T/nemesis.log | sed 's/|$//')"
check "... none listed any more (the old script copy refreshed first)" "" "$(ls $R/data/nemesis/apps)"
has "... said" "NEMESIS: hmgapi unlisted" "$out"
check "the app's copy, open.sh, hook-check.sh, after-nemesis.sh and boot.sh gone" no "$([ -e $R/data/hmgapi/HmgApi.apk ] || [ -e $R/data/hmgapi/open.sh ] || [ -e $R/data/hmgapi/hook-check.sh ] || [ -e $R/data/hmgapi/after-nemesis.sh ] || [ -e $R/data/hmgapi/boot.sh ] && echo yes || echo no)"
check "/system byte-identical to stock" "$BEFORE" "$(tree)"
check "settings kept without --purge" yes "$([ -f $R/data/hmgapi/settings/hmgapi.json ] && echo yes)"
check "hooks off" no "$([ -f $R/data/hmgapi/hook/enable ] && echo yes || echo no)"
check "waiting app removed" no "$([ -f $R/data/hmgapi/public/HmgApi.apk ] && echo yes || echo no)"

run $P/install.sh $P
mkdir -p $R/data/data/com.android.launcher3/files
echo '{"seeded":{}}' > $R/data/data/com.android.launcher3/files/hmgapi-seeded-menu.json
mkdir -p $R/data/nemesis/apps/hmgapi/scripts; printf '[nemesis]\nid=hmgapi\n' > $R/data/nemesis/apps/hmgapi/NEMESIS.data; : > $T/nemesis.log
mkdir -p $R/data/hmgapi/state/undo $R/data/hmgapi/state/undone $R/data/hmgapi/public; : > $R/data/hmgapi/state/undo/list; : > $R/data/hmgapi/public/undone; : > $R/data/hmgapi/state/open-once
export HMGAPI_FROM_NEMESIS=1; run $R/data/hmgapi/uninstall.sh; unset HMGAPI_FROM_NEMESIS
check "uninstall run by NEMESIS: NEMESIS isn't called (it's unlisting it already)" "" "$(cat $T/nemesis.log)"
check "uninstall removes launcher seeded-menu state file" no "$([ -e $R/data/data/com.android.launcher3/files/hmgapi-seeded-menu.json ] && echo yes || echo no)"
check "... and the undo of a change not started with yet (boot.sh)" "" "$(ls -d $R/data/hmgapi/state/undo $R/data/hmgapi/state/undone $R/data/hmgapi/public/undone $R/data/hmgapi/state/open-once 2>/dev/null || true)"
rm -rf $R/data/nemesis/apps/hmgapi
run $P/install.sh $P
run $R/data/hmgapi/uninstall.sh --purge
check "reinstall + purge: /system stock" "$BEFORE" "$(tree)"
check "purge removes /data/hmgapi" no "$([ -e $R/data/hmgapi ] && echo yes || echo no)"
# ---- a firmware update after the install: /system back to stock (a new app_process, the boot
# scripts without HMG-API's block, HMG-API's files gone), /data/hmgapi as it was
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\necho "firmware update: 1 file(s) are the new firmware'"'"'s stock now"\n' "$T" > $T/bin/engine; chmod +x $T/bin/engine
firmware_update() {
    rm -f $R/system/bin/hmgapid $R/system/bin/lpatch $R/system/lib/libhmgapi_hook.so $R/system/framework/hmgapi-hook.jar $R/system/bin/app_process.hmgapi-stock
    cp $T/newfw $R/system/bin/app_process
    printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > $R/system/etc/install-recovery.sh
    printf 'echo qb stock\n# NEMESIS_QB_HOOK\nnemesis watchdog\n' > $R/system/etc/qb_runtime.sh
}
{ printf "$EH"''; head -c 9000 /dev/urandom; } > $T/newfw; chmod 755 $T/newfw
echo "$(md5sum < $T/newfw | cut -c1-32) test new firmware" >> $P/stock.txt
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)
export HMGAPI_TEST_ENGINE=$T/bin/engine
run $P/install.sh $P
check "install: checks the hook map itself (no app, adb or NEMESIS needed to turn the hooks on)" "engine install-check" "$(calls | grep '^engine install-check' || true)"
export HMGAPI_FROM_USB=1; run $P/install.sh $P; unset HMGAPI_FROM_USB
check "... from the USB stick: the Car Report goes on the stick too" "engine install-check --usb" "$(calls | grep '^engine install-check' || true)"
mkdir -p $R/data/hmgapi/state; echo '{"files": {}, "settings": {}}' > $R/data/hmgapi/state/files.json
firmware_update; NEWFW=$(tree); calls >/dev/null

# (a) installed again over it
run $P/install.sh $P
has "firmware update, then install: found" "a firmware update replaced /system since HMG-API was installed" "$out"
C=$(calls)
check "... the engine drops its old-firmware records first" "engine firmware-reset" "$(echo "$C" | grep '^engine firmware' || true)"
check "... then applies everything, not only HMG-API's own (the records start again)" "engine apply --installer" "$(echo "$C" | grep '^engine apply' || true)"
has "... said" "file(s) are the new firmware's stock now" "$out"
has "... installs" "installed. Restart the head unit" "$out"
check "... the new firmware's app_process is the backup now" "$(md5sum < $T/newfw)" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
check "... and kept beside the wrapper" "$(md5sum < $T/newfw)" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
check "... one boot hook" 1 "$(grep -c 'HMGAPI_HOOK begin' $R/system/etc/install-recovery.sh)"
run $P/install.sh $P
check "an update after that isn't a firmware reset" "" "$(calls | grep '^engine firmware' || true)"
run $R/data/hmgapi/uninstall.sh
has "... uninstall finishes" "HMG-API uninstalled" "$out"
check "... /system is the new firmware's stock" "$NEWFW" "$(tree)"

# (b) uninstalled after it (NEMESIS Manager's Uninstall; hmgapid and the engine are gone)
run $P/install.sh $P
cp $T/real $R/data/hmgapi/stock/system/bin/app_process   # the old firmware's backup, as an install before the update took it
firmware_update; calls >/dev/null
mkdir -p $R/data/nemesis/apps/hmgapi/scripts; printf '[nemesis]\nid=hmgapi\n' > $R/data/nemesis/apps/hmgapi/NEMESIS.data
cp install/nemesis/scripts/*.sh $R/data/nemesis/apps/hmgapi/scripts/
set +e; out=$(cd $R/data/nemesis/apps/hmgapi && env PATH="$T/bin:$PATH" ROOT=$R CAPCHECK=0 $R/system/xbin/nemesis uninstall hmgapi 2>&1); rc=$?; set -e
check "firmware update, then NEMESIS uninstall: works" 0 $rc
has "... found the update" "a firmware update replaced /system since HMG-API was installed" "$out"
has "... says what stays" "Settings mods changed stay as they are" "$out"
check "... unlisted" no "$([ -d $R/data/nemesis/apps/hmgapi ] && echo yes || echo no)"
check "... the old firmware's app_process never put back: /system is the new firmware's stock" "$NEWFW" "$(tree)"
check "... marked for the next install" yes "$([ -f $R/data/hmgapi/firmware-reset ] && echo yes)"
run $P/install.sh $P
has "... install after that: starts from the new firmware" "a firmware update replaced /system since HMG-API was installed" "$out"
check "... engine firmware-reset" "engine firmware-reset" "$(calls | grep '^engine firmware' || true)"
check "... new backup" "$(md5sum < $T/newfw)" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
check "... mark gone" no "$([ -f $R/data/hmgapi/firmware-reset ] && echo yes || echo no)"
run $R/data/hmgapi/uninstall.sh --purge
check "... uninstall: /system is the new firmware's stock" "$NEWFW" "$(tree)"

# Android settings engine restore had to leave (Android down): the uninstall goes on, and says which
run $P/install.sh $P
mkdir -p $R/data/hmgapi/state
printf '{\n  "files": {},\n  "settings": {\n    "global/a": {\n      "stock": "0 1",\n      "value": "1"\n    },\n    "secure/b": {\n      "stock": null,\n      "value": "1"\n    },\n    "prop/persist.x": {\n      "stock": null\n    }\n  }\n}\n' > $R/data/hmgapi/state/files.json
printf '{\n  "global/a": {\n    "value": "7"\n  },\n  "system/c": {\n    "value": "x"\n  }\n}\n' > $R/data/hmgapi/state/settings-pending.json
printf '#!/bin/sh\necho "$*" >> "%s/logcat.txt"\n' "$T" > $R/system/bin/log; chmod +x $R/system/bin/log; : > $T/logcat.txt
run $R/data/hmgapi/uninstall.sh
rm $R/system/bin/log
check "settings left with Android down: the uninstall still finishes" "0|$NEWFW" "$rc|$(tree)"
has "... named, a cut-off apply's too" "still as the mod set them (Android isn't up?): global/a secure/b system/c
" "$out"
has "... with their values, the stock one first" '  global/a before the mod: "0 1"
  secure/b before the mod: null
  system/c before the mod: "x"' "$out"
has "... HMG-API's log has the names" "Android settings a mod changed" "$(cat $T/logcat.txt)"
hasnt "... but no value (the Car Report takes it)" "0 1" "$(cat $T/logcat.txt)"
rm $R/data/hmgapi/state/settings-pending.json
echo '{"files": {}, "settings": {}}' > $R/data/hmgapi/state/files.json
run $P/install.sh $P; run $R/data/hmgapi/uninstall.sh
hasnt "... none left: not said" "still as the mod set them" "$out"

# (c) a firmware update after an uninstall (only the backup tells): reinstall takes a new one
run $P/install.sh $P
run $R/data/hmgapi/uninstall.sh
cp $T/real $R/data/hmgapi/stock/system/bin/app_process
cp $T/real $R/system/bin/app_process
calls >/dev/null
run $P/install.sh $P
check "uninstalled, same firmware: no reset" "" "$(calls | grep '^engine firmware' || true)"
run $R/data/hmgapi/uninstall.sh
cp $T/real $R/data/hmgapi/stock/system/bin/app_process; cp $T/newfw $R/system/bin/app_process
run $P/install.sh $P
check "uninstalled, then a firmware update: the stale backup found, reset" "engine firmware-reset" "$(calls | grep '^engine firmware' || true)"
check "... new backup" "$(md5sum < $T/newfw)" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"

# (d) the same, with the same app_process in both builds (#511): nothing says "a firmware update", so
# the boot scripts' own backups have to tell. Old build: NEMESIS's install-recovery.sh, an older
# qb_runtime.sh. New one: no install-recovery.sh, and a qb_runtime.sh with no newline at its end
IR=$R/system/etc/install-recovery.sh; QB=$R/system/etc/qb_runtime.sh; SB=$R/data/hmgapi/stock/system/etc
IRO='#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n'; QBO='echo qb old build\n'; QBN='echo "qb \\x1b new build"\nexit 0'
# what the boot scripts' backups are: "absent" or the md5, each
baks() { for f in install-recovery.sh qb_runtime.sh; do if [ -f $SB/$f.absent ]; then [ -s $SB/$f ] && echo "$f both" || echo "$f absent"; elif [ -f $SB/$f ]; then echo "$f $(md5sum < $SB/$f | cut -c1-32)"; else echo "$f none"; fi; done | xargs; }
m5() { printf "$1" | md5sum | cut -c1-32; }
old_scripts() { printf "$IRO" > $IR; printf "$QBO" > $QB; }
new_scripts() { rm -f $IR; printf "$QBN" > $QB; }
OLDB="install-recovery.sh $(m5 "$IRO") qb_runtime.sh $(m5 "$QBO")"; NEWB="install-recovery.sh absent qb_runtime.sh $(m5 "$QBN")"
run $R/data/hmgapi/uninstall.sh --purge
old_scripts
run $P/install.sh $P
check "same app_process in the next build: the old build's backups taken" "0 $OLDB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
run $P/install.sh $P
check "... uninstalled and installed again, same build: the backups kept, none set aside" "0 $OLDB 0" "$rc $(baks) $(ls $SB | grep -c '\.old-' || true)"
run $R/data/hmgapi/uninstall.sh
new_scripts; NEW=$(tree); cp -a $R $T/root.d; calls >/dev/null
run $P/install.sh $P
check "... uninstalled, new build, installed: the backups are the new build's" "0 $NEWB" "$rc $(baks)"
check "... app_process alone couldn't tell" "" "$(calls | grep '^engine firmware' || true)"
has "... said" "/system/etc/qb_runtime.sh: the backup from an earlier install is another version" "$out"
check "... the old ones set aside, not deleted" "$(m5 "$IRO") $(m5 "$QBO")" "$(md5sum < $SB/install-recovery.sh.old-$(m5 "$IRO") | cut -c1-32) $(md5sum < $SB/qb_runtime.sh.old-$(m5 "$QBO") | cut -c1-32)"
run $P/install.sh $P
check "... an update keeps them (HMG-API's block is in the scripts now)" "0 $NEWB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
check "... the uninstall: /system is the new build's, byte for byte" "0|$NEW" "$rc|$(tree)"
# and back: a script that wasn't there is there now
old_scripts; OLD=$(tree)
run $P/install.sh $P
check "a boot script the backup says wasn't there: a real backup now" "0 $OLDB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
check "... the uninstall: byte for byte" "0|$OLD" "$rc|$(tree)"

# power cut at each step of taking the new backup (every mv and rm in the backup folder): /system
# isn't changed yet, and the next install ends with the new build's backups all the same
printf '#!/bin/sh\ncase "$*" in *hmgapi/stock/system/etc/*) echo x >> "$CUT.n"; [ $(($(wc -l < "$CUT.n"))) = "$(cat "$CUT")" ] && kill -9 $PPID ;; esac\nexec /bin/%s "$@"\n' mv > $T/cut.mv
sed 's,/bin/mv,/bin/rm,' $T/cut.mv > $T/cut.rm; chmod +x $T/cut.mv $T/cut.rm
CUT=$T/cut; export CUT
n=0; cutok=; done=
while [ -z "$done" ] && [ $n -lt 20 ]; do
    n=$((n + 1))
    rm -rf $R; cp -a $T/root.d $R; echo $n > $CUT; : > $CUT.n
    cp $T/cut.mv $T/bin/mv; cp $T/cut.rm $T/bin/rm
    run $P/install.sh $P
    /bin/rm -f $T/bin/mv $T/bin/rm
    if [ $rc = 0 ]; then done=1; break; fi   # past the last step: this install wasn't cut
    a=$(tree)
    run $P/install.sh $P
    b="$rc $(baks)"; o=$(ls $SB/*.old-* | wc -l | xargs)
    run $R/data/hmgapi/uninstall.sh
    [ "$a" = "$NEW" ] && [ "$b" = "0 $NEWB" ] && [ $o = 2 ] && [ "$(tree)" = "$NEW" ] || cutok="$cutok $n:[$b][$o old]"
done
unset CUT
check "a power cut at any of the $((n - 1)) steps of taking new backups: the next install puts it right" "yes|" "$([ $n -gt 4 ] && [ -n "$done" ] && echo yes)|$cutok"
rm -rf $R; mv $T/root.d $R

# a unit where an earlier release already installed on the new build with the old build's backups
run $P/install.sh $P
rm -f $SB/*; printf "$IRO" > $SB/install-recovery.sh; printf "$QBO" > $SB/qb_runtime.sh
run $P/install.sh $P
check "stale backups, HMG-API's block already in: an update leaves them (they may be the only stock copy)" "0 $OLDB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
check "... the uninstall never writes them" "no|$(m5 "$QBN\n")" "$([ -e $IR ] && echo yes || echo no)|$(md5sum < $QB | cut -c1-32)"
run $P/install.sh $P
check "... and the next install takes new ones" "0 install-recovery.sh absent qb_runtime.sh $(m5 "$QBN\n")" "$rc $(baks)"
# an older release's uninstall wrote the lines back through the shell (a newline more at the end):
# the exact stock copy is the backup, and stays it
run $R/data/hmgapi/uninstall.sh
printf "$QBN" > $SB/qb_runtime.sh; printf "$QBN\n" > $QB
run $P/install.sh $P
check "only a last newline differs: the exact backup kept" "0 $NEWB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
check "... and put back" "$(m5 "$QBN")" "$(md5sum < $QB | cut -c1-32)"
# the other way round, the old build's file ends with a newline and this one's doesn't: an uninstall
# never takes one away, so that's another version, and the old one's newline mustn't come back
printf "$QBN\n" > $SB/qb_runtime.sh
run $P/install.sh $P
check "a last newline less than in the backup: a new backup" "0 $NEWB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
check "... the uninstall: byte for byte" "$(m5 "$QBN")" "$(md5sum < $QB | cut -c1-32)"
# a mark that the file wasn't there, left alone by a cut between two deletes: gone once there's a
# real backup, or the uninstall wouldn't use that one
rm -f $SB/*; : > $SB/qb_runtime.sh.absent
run $P/install.sh $P
check "only the mark of a missing file left, and it is there: a real backup, no mark" "0 $NEWB" "$rc $(baks)"
run $R/data/hmgapi/uninstall.sh
check "... the uninstall: byte for byte" "$(m5 "$QBN")" "$(md5sum < $QB | cut -c1-32)"
firmware_update   # the boot scripts the rest of these tests start from

# ---- the base state (#528) and the mods' changes: an engine apply before the restart the install asks for
run $R/data/hmgapi/uninstall.sh --purge
calls >/dev/null
run $P/install.sh $P
check "fresh install: engine apply runs" "engine apply --installer" "$(calls | grep '^engine apply' || true)"
has "... logged" "engine apply (the base state and the mods' changes)" "$out"
has "... installs" "installed. Restart the head unit" "$out"
# an update from 2.x: HMG-API's own change set only (#528 notes: the owner's pending mod changes
# wait for their Apply, not run mid-install); the engine's "pending" line said on its own
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\n[ "$1 $2" = "apply --own" ] && echo "pending  3 changes to your mods wait for Apply in the HMG-API app"\nexit 0\n' "$T" > $T/bin/engine; chmod +x $T/bin/engine
run $P/install.sh $P
check "update from 2.x: HMG-API's own changes only" "engine apply --own --installer" "$(calls | grep '^engine apply' || true)"
has "... logged as such" "engine apply (HMG-API's own changes, an update from $(cat $P/VERSION)" "$out"
check "... what waits for the owner's Apply: once in install.log" 1 "$(grep -c 'wait for Apply' $R/data/hmgapi/install.log)"
check "... and last" "3 changes to your mods wait for Apply in the HMG-API app" "$(tail -n 1 $R/data/hmgapi/install.log)"
check "... on the progress screen's result too" "HMG-API $(cat $P/VERSION) updated. Your mods and settings stay. 3 changes to your mods wait for Apply in the HMG-API app." "$(pv result)"
has "... installs" "installed. Restart the head unit" "$out"
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\nexit 0\n' "$T" > $T/bin/engine
run $P/install.sh $P
hasnt "... nothing pending: no such line" "wait for Apply" "$out"
check "... nor on the progress screen" "HMG-API $(cat $P/VERSION) updated. Your mods and settings stay." "$(pv result)"
calls >/dev/null
# a full apply that didn't go through (a first install's, here) is owed until one does: marked
# before the install record, so the next run applies everything rather than HMG-API's own
run $R/data/hmgapi/uninstall.sh --purge
printf '#!/bin/sh\necho "engine $* $([ -f %s/data/hmgapi/state/full-apply-owed ] && echo owed)" >> "%s/calls.log"\n[ "$1" = apply ] && exit 3\nexit 0\n' "$R" "$T" > $T/bin/engine
calls >/dev/null
# mv: as the install record goes into place (record.new/installed.txt renamed into $D), saying
# whether the mark is there yet
printf '#!/bin/sh\ncase "$2" in */data/hmgapi/installed.txt) [ -f %s/data/hmgapi/state/full-apply-owed ] && echo owed >> "%s/mv.log" || echo none >> "%s/mv.log" ;; esac\nexec %s "$@"\n' "$R" "$T" "$T" "$(command -v mv)" > $T/bin/mv; chmod +x $T/bin/mv; rm -f $T/mv.log
run $P/install.sh $P
rm -f $T/bin/mv
check "a first install whose apply fails: the full apply marked as owed while it runs" "engine apply --installer owed" "$(calls | grep '^engine apply' || true)"
check "... and after" yes "$([ -f $R/data/hmgapi/state/full-apply-owed ] && echo yes)"
check "... marked before the install record is written" owed "$(cat $T/mv.log 2>/dev/null)"
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\nexit 0\n' "$T" > $T/bin/engine
run $P/install.sh $P
check "... the next run (an update from 2.x by its record): the full apply again" "engine apply --installer" "$(calls | grep '^engine apply' || true)"
check "... through: the mark gone" no "$([ -f $R/data/hmgapi/state/full-apply-owed ] && echo yes || echo no)"
run $P/install.sh $P
check "... the run after that: HMG-API's own only" "engine apply --own --installer" "$(calls | grep '^engine apply' || true)"
# boot.sh's undo of the last change has begun and isn't finished: only a full apply ends that
for m in changed by-owner; do
    mkdir -p $R/data/hmgapi/state/undo; : > $R/data/hmgapi/state/undo/$m
    run $P/install.sh $P
    check "an update over an undo that isn't finished ($m): the full apply" "engine apply --installer" "$(calls | grep '^engine apply' || true)"
    rm -rf $R/data/hmgapi/state/undo
done
# --own refused out of P (exit 75): what waits is still on the progress screen and last in install.log
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\n[ "$1 $2" = "apply --own" ] && { echo "pending  2 changes to your mods wait for Apply in the HMG-API app: m"; echo "not in P"; exit 75; }\nexit 0\n' "$T" > $T/bin/engine
run $P/install.sh $P
has "--own refused out of P: warned" "engine apply didn't finish (exit 75)" "$out"
check "... what waits last in install.log" "2 changes to your mods wait for Apply in the HMG-API app: m" "$(tail -n 1 $R/data/hmgapi/install.log)"
has "... and on the progress screen's result" "2 changes to your mods wait for Apply in the HMG-API app: m." "$(pv result)"
printf '#!/bin/sh\necho "engine $* $([ -f %s/data/hmgapi/state/full-apply-owed ] && echo owed)" >> "%s/calls.log"\nexit 0\n' "$R" "$T" > $T/bin/engine
# a firmware update, then an install that stops right after the wrapper goes in (its boot hook,
# here): the mark is in already, so the next run, an update by the wrapper, applies everything
firmware_update; calls >/dev/null
mkdir $R/system/etc/install-recovery.sh.hmgapi-new
run $P/install.sh $P
rmdir $R/system/etc/install-recovery.sh.hmgapi-new
check "after a firmware update, stopped after the wrapper went in" "1 yes" "$rc $([ -f $R/system/bin/app_process.hmgapi-stock ] && echo yes)"
check "... the full apply marked as owed already" yes "$([ -f $R/data/hmgapi/state/full-apply-owed ] && echo yes)"
run $P/install.sh $P
check "... the next run: the full apply" "engine apply --installer owed" "$(calls | grep '^engine apply' || true)"
# an uninstall whose restore fails (HMG-API stays in, the mods' changes partly gone): the
# install after it applies everything again
printf '#!/bin/sh\necho "engine $* $([ -f %s/data/hmgapi/state/full-apply-owed ] && echo owed)" >> "%s/calls.log"\n[ "$1" = restore ] && exit 1\nexit 0\n' "$R" "$T" > $T/bin/engine
echo '{"files": {}, "settings": {}}' > $R/data/hmgapi/state/files.json; calls >/dev/null
run $R/data/hmgapi/uninstall.sh
check "an uninstall whose engine restore fails: stops, the full apply marked as owed before it" "1 engine restore --gear-unknown-ok owed" "$rc $(calls | grep '^engine restore' || true)"
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\nexit 0\n' "$T" > $T/bin/engine
run $P/install.sh $P
check "... the install after it: the full apply" "0 engine apply --installer" "$rc $(calls | grep '^engine apply' || true)"
rm -f $R/data/hmgapi/state/files.json
# an update from 1.x: no base state yet, so everything (the record says which release it replaces)
sed -i.bak 's/^version .*/version 1.1.0/' $R/data/hmgapi/installed.txt
run $P/install.sh $P
check "update from 1.x: the full apply" "engine apply --installer" "$(calls | grep '^engine apply' || true)"
# an install record with no readable version: the full apply too
sed -i.bak 's/^version .*/version ?/' $R/data/hmgapi/installed.txt
run $P/install.sh $P
check "... a record with no readable version: the full apply" "engine apply --installer" "$(calls | grep '^engine apply' || true)"
rm -f $R/data/hmgapi/installed.txt.bak
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\n[ "$1" = apply ] && { echo "setting  persist.my.key = my-secret-setting [m]"; echo "refused: something"; exit 3; }\nexit 0\n' "$T" > $T/bin/engine; chmod +x $T/bin/engine
# the unit's log command (HMG-API's log, the HMG-API tag), for these two cases only (it isn't stock /system)
printf '#!/bin/sh\necho "$*" >> "%s/logcat.txt"\n' "$T" > $R/system/bin/log; chmod +x $R/system/bin/log; : > $T/logcat.txt
run $P/install.sh $P
check "engine apply fails: the install still finishes" 0 $rc
has "... warned, with the exit code" "WARNING: engine apply didn't finish (exit 3); what it said:" "$out"
has "... what it said, on the screen and in install.log" "refused: something" "$out$(cat $R/data/hmgapi/install.log)"
has "... the warning in HMG-API's log" "installer: WARNING: engine apply didn't finish (exit 3)" "$(cat $T/logcat.txt)"
hasnt "... but not what the engine printed: its setting values" "my-secret-setting" "$(cat $T/logcat.txt)"
has "... says how to retry" "Apply changes in the HMG-API app to try again" "$out"
has "... installed" "installed. Restart the head unit" "$out"
check "... HMG-API's own files in" yes "$([ -f $R/system/bin/hmgapid ] && [ -f $R/data/hmgapi/installed.txt ] && echo yes)"
run $R/data/hmgapi/uninstall.sh
# engine firmware-reset fails: the FAIL has its exit code, what it printed goes above it, not into HMG-API's log
printf '#!/bin/sh\necho "engine $*" >> "%s/calls.log"\n[ "$1" = firmware-reset ] && { echo "setting  persist.my.key = my-secret-setting [m]"; echo "can'"'"'t drop a record"; exit 1; }\nexit 0\n' "$T" > $T/bin/engine
: > $R/data/hmgapi/firmware-reset; : > $T/logcat.txt; NOW=$(tree)
run $P/install.sh $P
check "engine firmware-reset fails: the install stops" 1 $rc
has "... the FAIL with its exit code" "FAIL: engine firmware-reset didn't finish (exit 1; what it said is in install.log). Nothing on /system was changed." "$out"
has "... what it said, above it" "can't drop a record" "$out"
has "... the FAIL in HMG-API's log" "installer: FAIL: engine firmware-reset didn't finish (exit 1" "$(cat $T/logcat.txt)"
hasnt "... but not what the engine printed" "my-secret-setting" "$(cat $T/logcat.txt)"
check "... /system as it was" "$NOW" "$(tree)"
rm -f $R/system/bin/log $R/data/hmgapi/firmware-reset
unset HMGAPI_TEST_ENGINE
calls >/dev/null
run $P/install.sh $P
check "no engine (off-car without one): no apply" "" "$(calls | grep '^engine apply' || true)"
run $R/data/hmgapi/uninstall.sh

# ---- the apply's gear check (#626): the engine reads the gear only through hmgapid, which has no
# vehicle service on a first install, so gear_gate's go-ahead goes with the apply; "not in P" still
# refuses. The engine here answers as ParkGate does. seq1: a reading per call, the last one kept
cat > $T/seq1 <<'SEQ'
head -n 1 "$1"
[ $(wc -l < "$1") -lt 2 ] || { tail -n +2 "$1" > "$1.n"; mv "$1.n" "$1"; }
SEQ
printf '#!/bin/sh\n[ "$*" = "vehicle gear.park" ] || exit 2\ng=$(sh %s/seq1 %s/gear.hm)\n[ -n "$g" ] && echo "gear.park $g" || exit 69\n' "$T" "$T" > $T/gear-hmgapid
printf '#!/bin/sh\ng=$(sh %s/seq1 %s/gear.stock)\n[ -n "$g" ] || exit 1\necho "Result: Parcel(00000000 0000000$g)"\n' "$T" "$T" > $T/bin/service
cat > $T/gear-engine <<ENG
#!/bin/sh
echo "engine \$*" >> $T/calls.log
[ "\$1" = apply ] || exit 0
cat $T/plan
case "\$($T/gear-hmgapid vehicle gear.park)" in
    "gear.park 1") exit 0 ;;
    "gear.park 0") echo "refused: the car isn't in P"; exit 75 ;;
esac
case " \$* " in *" --gear-unknown-ok "*) ;; *) false ;; esac || { echo "refused: the gear can't be read on this car"; exit 76; }
ENG
chmod +x $T/gear-hmgapid $T/bin/service $T/gear-engine
echo "a checked build's framework" > $R/system/framework/automotive.odex   # so the car's own service is asked (GEAR_BUILDS)
GEAR_BUILDS=$(md5sum < $R/system/framework/automotive.odex | cut -c1-32)
HMGAPI_TEST_ENGINE=$T/gear-engine; HMGAPI_HMGAPID=$T/gear-hmgapid
export GEAR_BUILDS HMGAPI_TEST_ENGINE HMGAPI_HMGAPID
export FAKE_BOOT=1   # Android up
# gear <hmgapid's readings> <the car's own>, one a call ("-": none): a first install with them
gear() {
    [ ! -f $R/data/hmgapi/uninstall.sh ] || run $R/data/hmgapi/uninstall.sh --purge
    for g in $1; do [ $g = - ] && echo || echo $g; done > $T/gear.hm
    for g in $2; do [ $g = - ] && echo || echo $g; done > $T/gear.stock
    calls >/dev/null; run $P/install.sh $P
}
acalls() { calls | grep -e '^engine apply' -e '^engine publish' | sed 's, --installer,,' | tr '\n' '|'; }
WAITS="The car's Wi-Fi isn't set up for mods yet: with the car in P, open HMG-API and tap Apply changes."
echo "change   /system/etc/permissions/x.xml [hmgapi] -> 0123   [restart the head unit]" > $T/plan
gear "-" "1"
check "first install, only the car's own reading, in P: the base state applied" "0|engine apply --gear-unknown-ok|" "$rc|$(acalls)"
check "... nothing said to wait" "HMG-API $(cat $P/VERSION) installed." "$(pv result)"
gear "-" "-"
check "first install, no reading at all (warned, the owner's own start): applied" "0|engine apply --gear-unknown-ok|" "$rc|$(acalls)"
has "... warned" "warning: the gear can't be read" "$out"
FAKE_BOOT=0
gear "-" "-"
check "no reading with Android down: no go-ahead, refused, the state published" "0|engine apply|engine publish-state|" "$rc|$(acalls)"
check "... the progress screen says it waits" "HMG-API $(cat $P/VERSION) installed. $WAITS" "$(pv result)"
FAKE_BOOT=1
gear "1 0" "1"
check "in P at the start, not in P at the apply (hmgapid): refused, the state published all the same" "0|engine apply --gear-unknown-ok|engine publish-state|" "$rc|$(acalls)"
has "... the engine's refusal logged" "refused: the car isn't in P" "$(cat $R/data/hmgapi/install.log)"
has "... the log says the base state waits" "the base state (the car's Wi-Fi, for mods) isn't in yet: it waits for Apply changes" "$(cat $R/data/hmgapi/install.log)"
check "... and the progress screen" "done|HMG-API $(cat $P/VERSION) installed. $WAITS" "$(pv state)|$(pv result)"
gear "-" "1 0"
check "in P at the start, not in P at the apply (the car's own reading): no go-ahead, refused, published" "0|engine apply|engine publish-state|" "$rc|$(acalls)"
has "... said" "warning: the car doesn't read as in P any more: shift to P" "$out"
check "... the progress screen says it waits" "HMG-API $(cat $P/VERSION) installed. $WAITS" "$(pv result)"
{ echo "same     /system/etc/permissions/x.xml [hmgapi]"; echo "change   /system/etc/hmgapi.txt [amod] -> 0123   [restart the head unit]"; } > $T/plan
gear "1 0" "1"
check "the base state in already, only a mod's change refused: published" "engine apply --gear-unknown-ok|engine publish-state|" "$(acalls)"
check "... and nothing about the base state" "HMG-API $(cat $P/VERSION) installed." "$(pv result)"
gear "0" "1"
check "not in P: the install itself refused, no apply" "75|" "$rc|$(acalls)"
gear "1" "1"
check "in P all along: applied, the engine reads it itself" "0|engine apply --gear-unknown-ok|" "$rc|$(acalls)"
unset GEAR_BUILDS HMGAPI_TEST_ENGINE HMGAPI_HMGAPID FAKE_BOOT
rm -f $T/bin/service $R/system/framework/automotive.odex
run $R/data/hmgapi/uninstall.sh

# NEMESIS 1.17's LivePatch: on every boot its watchdog writes its own script at app_process, and
# the first time keeps the binary it finds there as app_process.real (native/livepatch.c,
# lp_wrapper_install, called from svc.c whether or not a LivePatch package is installed)
NLP='#!/system/bin/sh
# NEMESIS LivePatch: apply patches before the zygote starts, then run the real binary.
case " $* " in
*" --zygote "*) [ -x /system/xbin/nemesis ] && /system/xbin/nemesis boot-apply ;;
esac
exec /system/bin/app_process.real "$@"'
nemesis_boot() {
    grep -q '^# NEMESIS LivePatch' $R/system/bin/app_process || [ -f $R/system/bin/app_process.real ] \
        || cp $R/system/bin/app_process $R/system/bin/app_process.real
    printf '%s\n' "$NLP" > $R/system/bin/app_process
}
# what the zygote start runs, NEMESIS's script and HMG-API's wrapper followed: the binary at the end
# (wherever each one is: a script or wrapper kept as a "stock copy" is followed too, and a chain
# that comes back on itself starts nothing)
chain() {
    local f=$R/system/bin/app_process n=0
    while [ $n -lt 8 ]; do
        [ -f "$f" ] || { echo "nothing: $f is gone"; return; }
        if grep -q '^# NEMESIS LivePatch' "$f"; then f=$R/system/bin/app_process.real
        elif case " $WRAPPERS " in *" $(md5sum < "$f" | cut -c1-32) "*) true ;; *) false ;; esac; then f=$R/system/bin/app_process.hmgapi-stock
        else md5sum < "$f"; return; fi
        n=$((n + 1))
    done
    echo "nothing: a loop"
}
WRAPPERS="$(md5sum < $P/app_process | cut -c1-32)"
run $R/data/hmgapi/uninstall.sh
STK=$(md5sum < $T/newfw)
check "NEMESIS 1.17 cases start from stock" "$STK" "$(md5sum < $R/system/bin/app_process)"
NLPSUM=$(printf '%s\n' "$NLP" | md5sum)

# (a) HMG-API first, then NEMESIS 1.17: NEMESIS keeps HMG-API's wrapper as app_process.real
run $P/install.sh $P
nemesis_boot
check "HMG-API, then NEMESIS 1.17: the zygote start ends at stock" "$STK" "$(chain)"
# an update under NEMESIS's script: the new wrapper goes where NEMESIS runs it
cp $P/app_process $T/wrapper.old; echo update >> $P/app_process; WRAPPERS="$WRAPPERS $(md5sum < $P/app_process | cut -c1-32)"
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)
run $P/install.sh $P
has "... an update under NEMESIS's script finishes" "installed. Restart the head unit" "$out"
check "... the new wrapper is app_process.real" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
check "... NEMESIS's script left as it is" "$NLPSUM" "$(md5sum < $R/system/bin/app_process)"
has "... install record: the wrapper's md5" "file $(md5sum < $P/app_process | cut -c1-32) /system/bin/app_process" "$(cat $R/data/hmgapi/installed.txt)"
nemesis_boot
check "... and after NEMESIS's next boot the zygote start still ends at stock" "$STK" "$(chain)"
run $R/data/hmgapi/uninstall.sh
has "... uninstall finishes" "HMG-API uninstalled" "$out"
check "... the stock binary is back in app_process.real" "$STK" "$(md5sum < $R/system/bin/app_process.real)"
check "... NEMESIS's script still there" "$NLPSUM" "$(md5sum < $R/system/bin/app_process)"
check "... HMG-API's stock copy gone" no "$([ -e $R/system/bin/app_process.hmgapi-stock ] && echo yes || echo no)"
nemesis_boot
check "... and after NEMESIS's next boot the zygote still starts: stock" "$STK" "$(chain)"

# (b) NEMESIS 1.17 first (its script at app_process, stock in .real), then HMG-API
rm -rf $R/data/hmgapi
run $P/install.sh $P
has "NEMESIS 1.17, then HMG-API: installs (no unknown-app_process refusal)" "installed. Restart the head unit" "$out"
check "... the wrapper is app_process.real" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
check "... NEMESIS's script left as it is" "$NLPSUM" "$(md5sum < $R/system/bin/app_process)"
check "... stock kept beside it" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
check "... the backup is the stock binary, not NEMESIS's script" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
nemesis_boot
check "... the zygote start ends at stock" "$STK" "$(chain)"
run $R/data/hmgapi/uninstall.sh
has "... uninstall finishes" "HMG-API uninstalled" "$out"
check "... the stock binary is back in app_process.real" "$STK" "$(md5sum < $R/system/bin/app_process.real)"
nemesis_boot
check "... and after NEMESIS's next boot the zygote still starts: stock" "$STK" "$(chain)"

# (d) an update by an older HMG-API under NEMESIS's script (#396 review): it wrote its wrapper over
# NEMESIS's script and left the wrapper before it in app_process.real. Before the next boot, this
# release's update, and then its uninstall, with no boot in between
mkdir -p $R/data/hmgapi; rm -rf $R/data/hmgapi
cp $T/wrapper.old $P/app_process   # an older wrapper first
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)
run $P/install.sh $P                                       # into .real, under NEMESIS's script
cp $P/app_process $T/wrapper.older; echo older >> $T/wrapper.older
cp $T/wrapper.older $R/system/bin/app_process.real          # the wrapper before the old update...
cp $P/app_process $R/system/bin/app_process                 # ...and the old update's, over NEMESIS's script
WRAPPERS="$WRAPPERS $(md5sum < $T/wrapper.older | cut -c1-32)"
echo update >> $P/app_process; WRAPPERS="$WRAPPERS $(md5sum < $P/app_process | cut -c1-32)"
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)
run $P/install.sh $P
has "older update over NEMESIS's script, then this one: finishes" "installed. Restart the head unit" "$out"
check "... app_process.real gets the new wrapper (not left stale)" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
nemesis_boot
check "... after NEMESIS's next boot the new wrapper runs, then stock" "$(md5sum < $P/app_process)|$STK" "$(md5sum < $R/system/bin/app_process.real)|$(chain)"
# the same, then an uninstall before any boot
cp $T/wrapper.older $R/system/bin/app_process.real; cp $P/app_process $R/system/bin/app_process
run $R/data/hmgapi/uninstall.sh
has "... uninstall with no boot between finishes" "HMG-API uninstalled" "$out"
check "... app_process stock" "$STK" "$(md5sum < $R/system/bin/app_process)"
check "... app_process.real stock" "$STK" "$(md5sum < $R/system/bin/app_process.real)"
nemesis_boot
check "... and after NEMESIS's next boot the zygote still starts: stock" "$STK" "$(chain)"
# (e) the brick an older uninstall leaves on NEMESIS 1.17, caught before the next boot: stock over
# NEMESIS's script, .real still a wrapper, app_process.hmgapi-stock gone. Installing this release
# takes the stock bytes from app_process and wraps both
rm -rf $R/data/hmgapi
cp $T/newfw $R/system/bin/app_process; cp $T/wrapper.older $R/system/bin/app_process.real; rm -f $R/system/bin/app_process.hmgapi-stock
check "older uninstall's brick, before the boot: the zygote start would fail" "nothing: $R/system/bin/app_process.hmgapi-stock is gone" "$(nemesis_boot; chain)"
cp $T/newfw $R/system/bin/app_process
run $P/install.sh $P
has "... installing this release finishes" "installed. Restart the head unit" "$out"
check "... stock kept from app_process" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
nemesis_boot
check "... and after NEMESIS's next boot the zygote start ends at stock" "$STK" "$(chain)"
run $R/data/hmgapi/uninstall.sh
nemesis_boot
check "... an uninstall after that leaves a starting zygote" "$STK" "$(chain)"
rm -f $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process
nemesis_boot

# (f) #398 review: the wrapper is the same bytes from release to release (rc.7's and rc.8's are this
# one; (d) and (e) use a different older one, which hid this). An older uninstall on NEMESIS 1.17,
# then one restart: NEMESIS's script at app_process, .real this very wrapper, app_process.hmgapi-stock
# gone, /data/hmgapi/stock kept. Not an update: the stock copy comes back from the backup
rm -rf $R/data/hmgapi; cp $T/newfw $R/system/bin/app_process; rm -f $R/system/bin/app_process.real
run $P/install.sh $P; nemesis_boot
cp $T/newfw $R/system/bin/app_process; rm -f $R/system/bin/app_process.hmgapi-stock $R/data/hmgapi/installed.txt  # the old uninstall
nemesis_boot                                                                                              # the restart that still works
check "old uninstall + one restart, same wrapper: the next restart would fail" "nothing: $R/system/bin/app_process.hmgapi-stock is gone" "$(chain)"
run $P/install.sh $P
has "... installing this release rebuilds the stock copy" "its stock copy is gone (an older uninstall, #397): putting it back" "$out"
has "... and finishes" "installed. Restart the head unit" "$out"
check "... the stock copy is stock" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
check "... the backup kept (no firmware reset)" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
nemesis_boot
check "... after NEMESIS's next boot the zygote start ends at stock" "$STK" "$(chain)"

# (g) the same with /data/hmgapi purged (uninstall --purge): refused, nothing changed
rm -f $R/system/bin/app_process.hmgapi-stock; rm -rf $R/data/hmgapi
B4=$(tree)
run $P/install.sh $P
has "same, /data/hmgapi purged: refused, pointing at #397" "there's no stock backup to take it from, so nothing was changed" "$out"
has "... names #397" "issues/397" "$out"
check "... /system unchanged" "$B4" "$(tree)"
rm -f $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process; nemesis_boot

# (h) without NEMESIS: our wrapper at app_process, app_process.hmgapi-stock gone, the backup kept
rm -f $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process; rm -rf $R/data/hmgapi
run $P/install.sh $P
rm -f $R/system/bin/app_process.hmgapi-stock
check "no NEMESIS, wrapper without its stock copy: the next start would fail" "nothing: $R/system/bin/app_process.hmgapi-stock is gone" "$(chain)"
run $P/install.sh $P
has "... installing rebuilds the stock copy" "its stock copy is gone (an older uninstall, #397): putting it back" "$out"
has "... and finishes" "installed. Restart the head unit" "$out"
check "... app_process is still the wrapper (no NEMESIS script written)" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process)"
check "... the zygote start ends at stock" "$STK" "$(chain)"
run $R/data/hmgapi/uninstall.sh
check "... and an uninstall after that gives stock back" "$STK" "$(md5sum < $R/system/bin/app_process)"
nemesis_boot

# (i) the same as (f) after an rc.5-or-older uninstall: the wrapper left in .real has other bytes
# (it still names app_process.hmgapi-stock, as every version's does). Rescued too, also when
# forced, and never taken for a stock build (#398 review: forcing dropped the stock backup)
w5() { cp $P/app_process $T/w5; printf 'rc.5 /system/bin/app_process.hmgapi-stock\n' >> $T/w5; }
old_uninstall_restart() {  # installed under NEMESIS's script, then an rc.5 uninstall, then a restart
    rm -rf $R/data/hmgapi; cp $T/newfw $R/system/bin/app_process; rm -f $R/system/bin/app_process.real
    run $P/install.sh $P; nemesis_boot
    w5; cp $T/w5 $R/system/bin/app_process.real
    cp $T/newfw $R/system/bin/app_process; rm -f $R/system/bin/app_process.hmgapi-stock $R/data/hmgapi/installed.txt
    nemesis_boot
}
old_uninstall_restart
run $P/install.sh $P
has "rc.5 uninstall + one restart (older wrapper): rebuilds the stock copy" "its stock copy is gone (an older uninstall, #397): putting it back" "$out"
check "... the stock copy is stock" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
check "... the backup kept" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
check "... the new wrapper in app_process.real" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
nemesis_boot
check "... after NEMESIS's next boot the zygote start ends at stock" "$STK" "$(chain)"
old_uninstall_restart
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "... forced: rescued the same way" "its stock copy is gone (an older uninstall, #397): putting it back" "$out"
check "... forced: the stock backup kept, not replaced by the wrapper" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
check "... forced: the stock copy is stock" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
old_uninstall_restart
rm -rf $R/data/hmgapi
B4=$(tree)
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "... purged and forced: refused, pointing at #397" "there's no stock backup to take it from, so nothing was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
rm -f $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process; nemesis_boot

# (j) a factory reset wipes /data (HMG-API's backups included) while HMG-API stays on /system, no
# NEMESIS. Reinstalling the same version: the backup comes from the stock copy, not the wrapper
rm -f $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process; rm -rf $R/data/hmgapi
run $P/install.sh $P; rm -rf $R/data/hmgapi
run $P/install.sh $P; RL=$out
has "/data wiped, same version reinstalled: finishes" "installed. Restart the head unit" "$out"
check "... the backup is stock, not the wrapper" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
run $R/data/hmgapi/uninstall.sh
has "... and the uninstall finishes" "HMG-API uninstalled" "$out"
check "... giving stock back" "$STK" "$(md5sum < $R/system/bin/app_process)"
has "... it was said at the install, with what puts the files back" "warning: /data was wiped (a factory reset?) while HMG-API was on /system" "$RL"
has "... the firmware" "Installing the head unit's own firmware again (the same version, by USB) puts every /system file back." "$RL"
has "... and at the uninstall" "warning: /data was wiped (a factory reset?) while HMG-API was on /system" "$out"
check "... which never says mods' files or the boot scripts are stock" "" "$(echo "$out" | grep -e "changes back to stock" -e "boot scripts stock" || true)"
run $P/install.sh $P
check "... installed again on /system without it: not said" "no" "$(echo "$out" | grep -q '/data was wiped' && echo yes || echo no)"
check "... no mark left" no "$([ -f $R/data/hmgapi/state/record-lost ] && echo yes || echo no)"
# (j2) the same, uninstalled straight away with the stick's payload (nothing in /data to run): refused
# before #625, though the stock copy is right there
STKT=$(tree | grep -v -e /app_process$ -e /install-recovery.sh$ -e /qb_runtime.sh$ -e hmgapi -e /lpatch$)
rm -rf $R/data/hmgapi
run $P/uninstall.sh
check "/data wiped, uninstalled with the payload's script: finishes" "0 yes" "$rc $(echo "$out" | grep -q 'HMG-API uninstalled. Restart' && echo yes)"
has "... the stock bytes come from the stock copy" "the app_process backup is gone (/data wiped since the install?): the stock bytes come from /system/bin/app_process.hmgapi-stock instead" "$out"
check "... giving stock back" "$STK" "$(md5sum < $R/system/bin/app_process)"
check "... none of HMG-API's files left" "" "$(ls $R/system/bin/hmgapid $R/system/bin/lpatch $R/system/lib/libhmgapi_hook.so $R/system/framework/hmgapi-hook.jar $R/system/bin/app_process.hmgapi-stock 2>/dev/null || true)"
check "... nor its lines in the boot scripts" "" "$(grep -l HMGAPI $R/system/etc/install-recovery.sh $R/system/etc/qb_runtime.sh || true)"
check "... every other file as it was" "$STKT" "$(tree | grep -v -e /app_process$ -e /install-recovery.sh$ -e /qb_runtime.sh$)"
has "... says what it can't vouch for" "HMG-API can't tell those files from stock ones" "$out"
has "... and what puts it back" "puts every /system file back" "$out"
has "... logged on the unit" "HMG-API uninstall" "$(cat $R/data/hmgapi/install.log)"
# ... cut off right after the stock copy went: run again, it finishes, and still says so
rm -rf $R/data/hmgapi; run $P/install.sh $P; rm -rf $R/data/hmgapi
printf '#!/bin/sh\n/bin/rm "$@"; r=$?\ncase "$*" in *app_process.hmgapi-stock) kill -9 $PPID ;; esac\nexit $r\n' > $T/bin/rm; chmod +x $T/bin/rm
run $P/uninstall.sh; /bin/rm -f $T/bin/rm; hash -r
check "... cut off once the stock copy is gone: app_process is stock, the rest still there" "$STK yes no" "$(md5sum < $R/system/bin/app_process) $([ -f $R/system/bin/hmgapid ] && echo yes) $([ -f $R/system/bin/app_process.hmgapi-stock ] && echo yes || echo no)"
run $P/uninstall.sh
check "... run again: finishes, nothing of HMG-API's left" "0 yes " "$rc $(echo "$out" | grep -q 'HMG-API uninstalled. Restart' && echo yes) $(ls $R/system/bin/hmgapid $R/system/lib/libhmgapi_hook.so 2>/dev/null || true)"
has "... still saying what it can't vouch for" "HMG-API can't tell those files from stock ones" "$out"
check "... giving stock back" "$STK" "$(md5sum < $R/system/bin/app_process)"
# ... run with no data at all: neither a backup nor a stock copy, refused as before
rm -rf $R/data/hmgapi
run $P/uninstall.sh
check "... again, with nothing of HMG-API's left: refused" "1 yes" "$rc $(echo "$out" | grep -q 'no stock app_process backup in' && echo yes)"
# ... an uninstall cut off once the stock copy is gone, and only then the factory reset: neither copy,
# but HMG-API's other files are left. Refused, with the way out, which works
STKA=$(tree)
hasnt "... that one isn't sent back to installing" "install HMG-API again" "$out"
run $P/install.sh $P
printf '#!/bin/sh\n/bin/rm "$@"; r=$?\ncase "$*" in *app_process.hmgapi-stock) kill -9 $PPID ;; esac\nexit $r\n' > $T/bin/rm; chmod +x $T/bin/rm
run $P/uninstall.sh; /bin/rm -f $T/bin/rm; hash -r
rm -rf $R/data/hmgapi; B4=$(tree)
run $P/uninstall.sh
check "an uninstall cut off, then /data wiped: refused, /system unchanged" "1 $B4" "$rc $(tree)"
has "... the way out in the FAIL line" "To remove them, install HMG-API again, then uninstall it." "$(echo "$out" | grep '^FAIL')"
run $P/install.sh $P; I=$rc; run $R/data/hmgapi/uninstall.sh
check "... which works: everything as it was before" "0 0 $STKA" "$I $rc $(tree)"
# ... HMG-API's wrapper with neither copy: installing again is refused there, so it isn't named
rm -rf $R/data/hmgapi; run $P/install.sh $P; rm -rf $R/data/hmgapi $R/system/bin/app_process.hmgapi-stock
run $P/uninstall.sh
check "... HMG-API's wrapper with neither copy: refused, not sent back to installing" "1 no" "$rc $(echo "$out" | grep -q 'install HMG-API again' && echo yes || echo no)"
cp $T/newfw $R/system/bin/app_process.hmgapi-stock; run $P/uninstall.sh
# ... a stock copy that isn't a known build, or no binary, never goes back
for bad in unknown short; do
    rm -rf $R/data/hmgapi; run $P/install.sh $P; rm -rf $R/data/hmgapi
    if [ $bad = unknown ]; then cp $T/newfw $T/x; echo x >> $T/x; cp $T/x $R/system/bin/app_process.hmgapi-stock; else : > $R/system/bin/app_process.hmgapi-stock; fi
    B4=$(tree)
    run $P/uninstall.sh
    check "/data wiped and a bad stock copy ($bad): the uninstall refuses" "1 yes" "$rc $(echo "$out" | grep '^FAIL' | grep -qi 'nothing was changed' && echo yes)"
    check "... ($bad) /system unchanged" "$B4" "$(tree)"
    cp $T/newfw $R/system/bin/app_process.hmgapi-stock; run $P/uninstall.sh
done
# (j3) the same with the real engine: the base state's feature files and featurexml.cfg (#625). $1: how it ends
CP=$T/engine; mkdir -p $CP; sh tools/engine-classes.sh "$CP" 2>/dev/null
printf '#!/bin/sh\nexec env HMGAPI_ROOT="%s" HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us java -cp "%s" hmgapi.engine.Engine "$@"\n' "$R" "$CP" > $T/bin/engine; chmod +x $T/bin/engine
cp $T/bin/getprop $T/getprop.keep
printf '#!/bin/sh\n[ "$1" = ro.mobis.onebindir ] && { echo cvev_us; exit; }\necho "${FAKE_BOOT:-0}"\n' > $T/bin/getprop
PM=$R/system/etc/permissions; CFG=$R/system/onebin/cvev_us/featurexml.cfg
mkdir -p $PM $R/system/onebin/cvev_us $R/system/wifi
echo ko > $R/system/wifi/bcmdhd.ko; echo fw > $R/system/wifi/fw_bcmdhd.bin; echo hostapd > $R/system/bin/hostapd
printf '<permissions>\n<feature name="com.hkmc.software.wifi.module"/>\n</permissions>\n' > $PM/com.hkmc.software.wifi.module.xml
# stock builds ship some feature files with exactly the bytes HMG-API writes: never taken for HMG-API's
printf '<permissions>\n    <feature name="com.hkmc.hardware.ev" />\n</permissions>\n' > $PM/com.hkmc.hardware.ev.xml
printf '<?xml version="1.0"?>\n<permissions>\n    <feature name="android.hardware.usb.host" />\n</permissions>\n' > $PM/android.hardware.usb.host.xml
printf '%s\n' "-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "-/system/etc/permissions/x.xml" > $CFG
rm -rf $R/data/hmgapi
PMB=$(ls $PM); CFGB=$(md5sum < $CFG)
export HMGAPI_TEST_ENGINE=$T/bin/engine
run $P/install.sh $P
check "the real engine: the base state's feature files are in" "yes yes" "$([ -f $PM/com.hkmc.software.wifihotspot.xml ] && echo yes) $([ -f $PM/android.hardware.wifi.xml ] && echo yes)"
run $R/data/hmgapi/uninstall.sh
check "... an uninstall with its record: feature files and featurexml.cfg stock, and it says so" "$PMB|$CFGB|yes" "$(ls $PM)|$(md5sum < $CFG)|$(echo "$out" | grep -q "mods' changes back to stock" && echo yes)"
for how in direct reinstalled; do
    rm -rf $R/data/hmgapi; run $P/install.sh $P; rm -rf $R/data/hmgapi
    if [ $how = reinstalled ]; then
        run $P/install.sh $P
        has "/data wiped, installed again: HMG-API's own feature files named" "warning: /system/etc/permissions/com.hkmc.software.wifihotspot.xml: HMG-API's own Wi-Fi feature file (known by its bytes); an uninstall removes it" "$out"
        has "... featurexml.cfg named" "warning: /system/onebin/cvev_us/featurexml.cfg: has feature lines commented out" "$out"
        run $R/data/hmgapi/uninstall.sh
    else run $P/uninstall.sh; fi
    check "/data wiped, uninstalled ($how): finishes" "0 yes" "$rc $(echo "$out" | grep -q 'HMG-API uninstalled. Restart' && echo yes)"
    check "... ($how) HMG-API's own feature files gone, the others kept" "$PMB" "$(ls $PM)"
    has "... ($how) featurexml.cfg named, not called stock" "warning: /system/onebin/cvev_us/featurexml.cfg: has feature lines commented out" "$out"
    check "... ($how) nothing about mods' files being stock" "" "$(echo "$out" | grep -e "changes back to stock" -e 'featurexml.cfg (stock)' || true)"
    printf '%s\n' "-/system/etc/permissions/com.hkmc.software.wifihotspot.xml" "-/system/etc/permissions/x.xml" > $CFG   # the firmware again
done
# (j4) the install's own first apply killed part-way (#630; the rest: unfinished-test.sh)
rm -rf $R/data/hmgapi
export HMGAPI_TEST_CUT=settings; run $P/install.sh $P; unset HMGAPI_TEST_CUT
check "the install's apply killed part-way: installed, the engine's journal there" "0 yes" "$rc $([ -f $R/data/hmgapi/state/journal.json ] && echo yes)"
has "... says what it changed goes back at the next start" "What the engine changed is put back at the next start" "$out"
hasnt "... not that nothing stays" "nothing the engine changed stays" "$out"
export HMGAPI_TEST_FAIL=remount:rw; run $R/data/hmgapi/uninstall.sh; unset HMGAPI_TEST_FAIL
check "... an uninstall that can't roll it back, Android down: stops, app_process stock" "1 $STK" "$rc $(md5sum < $R/system/bin/app_process)"
run $P/install.sh $P
hasnt "... installed again: not taken for a firmware update" "a firmware update replaced /system" "$out"
check "... the wrapper in again, the journal kept" "$(md5sum < $P/app_process) yes" "$(md5sum < $R/system/bin/app_process) $([ -f $R/data/hmgapi/state/journal.json ] && echo yes)"
export HMGAPI_TEST_FAIL=remount:rw; run $R/data/hmgapi/uninstall.sh; unset HMGAPI_TEST_FAIL
rm -f $R/system/bin/app_process.hmgapi-stock; run $P/install.sh $P   # that stop couldn't write it (no room)
hasnt "... stopped with app_process.hmgapi-stock gone, installed again: no firmware update either" "a firmware update replaced /system" "$out"
check "... the wrapper and its stock copy in again, the journal kept" "$(md5sum < $P/app_process) $STK yes" "$(md5sum < $R/system/bin/app_process) $(md5sum < $R/system/bin/app_process.hmgapi-stock) $([ -f $R/data/hmgapi/state/journal.json ] && echo yes)"
run $R/data/hmgapi/uninstall.sh --purge
check "... uninstalled: feature files, featurexml.cfg and app_process stock, the data gone" "0 $PMB|$CFGB|$STK no" "$rc $(ls $PM)|$(md5sum < $CFG)|$(md5sum < $R/system/bin/app_process) $([ -e $R/data/hmgapi ] && echo yes || echo no)"
# ... the very same bytes with no sign HMG-API was here: the firmware's, for all it knows, so they stay
printf '<permissions>\n    <feature name="android.hardware.wifi" />\n</permissions>\n' > $PM/android.hardware.wifi.xml
rm -rf $R/data/hmgapi; run $P/install.sh $P; run $R/data/hmgapi/uninstall.sh
check "the firmware's own file with the same bytes: kept" "0 yes" "$rc $([ -f $PM/android.hardware.wifi.xml ] && echo yes)"
unset HMGAPI_TEST_ENGINE; mv $T/getprop.keep $T/bin/getprop
rm -rf $PM $R/system/onebin $R/system/wifi $R/system/bin/hostapd $R/data/hmgapi
# (k) the same with an older wrapper on /system: an update, not an unknown stock build; forced the same
for force in 0 1; do
    cp $T/newfw $R/system/bin/app_process; rm -f $R/system/bin/app_process.hmgapi-stock; rm -rf $R/data/hmgapi
    run $P/install.sh $P; w5; cp $T/w5 $R/system/bin/app_process; rm -rf $R/data/hmgapi
    HMGAPI_FORCE=$force run $P/install.sh $P
    has "/data wiped, older wrapper (FORCE=$force): an update" "HMG-API's wrapper is in place" "$out"
    check "... the stock copy kept as stock" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
    check "... the backup is stock" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
    check "... the zygote start ends at stock" "$STK" "$(chain)"
done
# (l) a backup an older install took from the wrapper after a wipe: taken again from the stock copy
cp $P/app_process $R/data/hmgapi/stock/system/bin/app_process
run $P/install.sh $P
has "backup that is a wrapper: taken again" "an HMG-API wrapper, not stock" "$out"
check "... now stock" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
# (m) a stock copy that is itself a wrapper: refused even when forced, nothing changed
w5; cp $T/w5 $R/system/bin/app_process.hmgapi-stock
B4=$(tree)
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "stock copy that is a wrapper: refused even forced" "is itself an HMG-API wrapper, so nothing was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
cp $T/newfw $R/system/bin/app_process.hmgapi-stock; run $R/data/hmgapi/uninstall.sh
rm -f $R/system/bin/app_process.real $R/system/bin/app_process.hmgapi-stock; cp $T/newfw $R/system/bin/app_process; rm -rf $R/data/hmgapi; nemesis_boot

# (n) NEMESIS 1.17 first, then a release before #396 installed with FORCE (it refused NEMESIS's
# script as an unknown app_process): it kept the script as its stock copy and backup and wrote its
# wrapper over the script. The stock binary is only in .real. rc.9 took that for an update and
# wrote its wrapper over .real: wrapper -> script -> wrapper, no zygote (#397, a Korean K5)
w5; WRAPPERS="$WRAPPERS $(md5sum < $T/w5 | cut -c1-32)"
unset HMGAPI_FORCE   # HMGAPI_FORCE=1 run (a function) leaves it set after it in bash 3.2's sh (macOS)
forced_old() {  # $1: the stock binary NEMESIS finds
    rm -rf $R/data/hmgapi; rm -f $R/system/bin/app_process.real $R/system/bin/app_process.hmgapi-stock
    cp "$1" $R/system/bin/app_process; nemesis_boot
    mkdir -p $R/data/hmgapi/stock/system/bin $R/data/hmgapi/state
    cp $R/system/bin/app_process $R/data/hmgapi/stock/system/bin/app_process
    cp $R/system/bin/app_process $R/system/bin/app_process.hmgapi-stock
    cp $T/w5 $R/system/bin/app_process
    printf 'version 1.0.2\nfile %s /system/bin/app_process\n' "$(md5sum < $T/w5 | cut -c1-32)" > $R/data/hmgapi/installed.txt
    echo '{"files": {}, "settings": {}}' > $R/data/hmgapi/state/files.json
}
forced_old $T/newfw
check "forced older install over NEMESIS's script: still starts (wrapper, script, stock)" "$STK" "$(chain)"
check "... its stock copy is NEMESIS's script" "$NLPSUM" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
for boot in no yes; do
    forced_old $T/newfw; [ $boot = yes ] && nemesis_boot
    run $P/install.sh $P
    has "... (restart since: $boot) this release sees the script" "is NEMESIS LivePatch's script, not stock (an older release installed with FORCE, #397)" "$out"
    has "... and finishes" "installed. Restart the head unit" "$out"
    check "... not taken for a firmware update (the engine's backups stay)" "" "$(echo "$out" | grep 'a firmware update replaced' || true)"
    check "... the stock copy is stock, from .real" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
    check "... the backup is stock" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
    check "... the wrapper is app_process.real" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
    check "... the zygote start ends at stock" "$STK" "$(chain)"
    nemesis_boot
    check "... and after NEMESIS's next boot" "$STK" "$(chain)"
    run $R/data/hmgapi/uninstall.sh
    has "... the uninstall finishes" "HMG-API uninstalled" "$out"
    check "... stock in .real, NEMESIS's script at app_process" "$STK|$NLPSUM" "$(md5sum < $R/system/bin/app_process.real)|$(md5sum < $R/system/bin/app_process)"
    nemesis_boot
    check "... and the zygote still starts" "$STK" "$(chain)"
done
# the same on a build stock.txt doesn't know (the Korean K5's): refused unless forced, then from .real
{ printf "$EH"''; head -c 9000 /dev/urandom; } > $T/kfw; chmod 755 $T/kfw; KST=$(md5sum < $T/kfw)
forced_old $T/kfw; nemesis_boot
B4=$(tree)
run $P/install.sh $P
has "... unknown build in .real: refused" "app_process.real md5 $(echo $KST | cut -c1-32) isn't a known stock build, so nothing was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "... forced: installs" "installed. Restart the head unit" "$out"
check "... the stock copy and backup are .real's binary, not the script" "$KST|$KST" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)|$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
nemesis_boot
check "... the zygote start ends at that binary" "$KST" "$(chain)"
# NEMESIS uninstalled since the forced install: its uninstall moved app_process.real back to
# app_process (native/livepatch.c lp_wrapper_remove; usb_bundle/uninstall_nemesis.sh), so the stock
# binary is there, .real is gone, and the stock copy and backup are still the script. Refusing this
# left one way out, the older release's own uninstall, which asks for FORCE and then writes the
# script over app_process with NEMESIS gone: no zygote. Installed again from app_process instead
for build in known unknown; do
    if [ $build = known ]; then f=$T/newfw; want=$STK; else f=$T/kfw; want=$KST; fi
    forced_old $f; nemesis_boot; mv $R/system/bin/app_process.real $R/system/bin/app_process
    check "forced older install, NEMESIS uninstalled since ($build build): still starts (stock at app_process)" "$want" "$(chain)"
    if [ $build = unknown ]; then
        B4=$(tree)
        run $P/install.sh $P
        has "... ($build) refused unless forced, naming app_process" "app_process md5 $(echo $want | cut -c1-32) isn't a known stock build, so nothing was changed" "$out"
        check "... ($build) /system unchanged" "$B4" "$(tree)"
        HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
    else
        run $P/install.sh $P
    fi
    has "... ($build) this release sees the script and installs from app_process" "installing again from app_process, the stock binary" "$out"
    has "... ($build) and finishes" "installed. Restart the head unit" "$out"
    check "... ($build) not taken for a firmware update" "" "$(echo "$out" | grep 'a firmware update replaced' || true)"
    check "... ($build) the stock copy and backup are the stock binary" "$want|$want" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)|$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
    check "... ($build) the wrapper is app_process, and no app_process.real was made" "$(md5sum < $P/app_process)|no" "$(md5sum < $R/system/bin/app_process)|$([ -e $R/system/bin/app_process.real ] && echo yes || echo no)"
    check "... ($build) the zygote start ends at stock" "$want" "$(chain)"
    if [ $build = unknown ]; then
        B4=$(tree)
        run $R/data/hmgapi/uninstall.sh
        has "... ($build) the uninstall refuses an unknown backup, asking for the line" "isn't a known stock build, so nothing was changed and HMG-API is still installed. HMG-API only takes app_process builds it has checked, and this one isn't checked yet. Please open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose with this line, your car and its head unit software version (e.g. 260507), and we'll help you finish the uninstall." "$out"
        check "... ($build) and names no way to force it" "" "$(echo "$out" | grep -i 'HMGAPI_FORCE\|HMGAPI/FORCE' || true)"
        check "... ($build) /system unchanged" "$B4" "$(tree)"
        export HMGAPI_FORCE=1   # the maintainers' override over adb
    fi
    run $R/data/hmgapi/uninstall.sh; unset HMGAPI_FORCE
    has "... ($build) the uninstall finishes" "HMG-API uninstalled" "$out"
    check "... ($build) and gives stock back at app_process" "$want" "$(md5sum < $R/system/bin/app_process)"
done
# what rc.9 left: the wrapper in .real, the stock copy and backup NEMESIS's script. Nothing stock is
# left on the unit: refused even when forced, nothing changed
forced_old $T/kfw; nemesis_boot; cp $P/app_process $R/system/bin/app_process.real
check "rc.9 over a forced older install: no zygote" "nothing: a loop" "$(chain)"
B4=$(tree)
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "... this release refuses, even forced" "is NEMESIS LivePatch's script (an older release installed with FORCE), and app_process.real isn't a stock binary either, so nothing was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
# ... and its uninstall doesn't send the owner back to installing: it says no stock app_process is
# left and what that takes (#406 review: the two used to point at each other)
cp $P/uninstall.sh $P/lib.sh $P/stock.txt $R/data/hmgapi/
HMGAPI_FORCE=1 run $R/data/hmgapi/uninstall.sh; unset HMGAPI_FORCE
has "... the uninstall on that unit: refused, even forced, saying nothing stock is left" "no other stock app_process is left on this unit" "$out"
has "... and that installing again can't help, but the stock file or the firmware can" "Installing HMG-API again can't bring the stock file back. It needs the stock app_process of this exact firmware build" "$out"
check "... not the old advice to install again first" "" "$(echo "$out" | grep 'Install this HMG-API release again first' || true)"
check "... /system unchanged" "$B4" "$(tree)"
# an empty app_process.real (a copy NEMESIS didn't finish) is no stock binary either, forced or not:
# forcing copied its zero bytes into the stock copy and the backup, and put the wrapper over it
forced_old $T/kfw; nemesis_boot; : > $R/system/bin/app_process.real
B4=$(tree)
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "empty app_process.real: refused, even forced" "and app_process.real isn't a stock binary either, so nothing was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
# an uninstall never puts NEMESIS's script back as stock, even forced (it would run itself in
# .real): the stock bytes come from the stock copy the wrapper runs
script_backup() {
    forced_old $T/newfw; nemesis_boot; cp $P/app_process $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process.hmgapi-stock
    cp $P/uninstall.sh $P/lib.sh $P/stock.txt $R/data/hmgapi/; mkdir -p $R/data/hmgapi/hook
}
for force in 0 1; do
    script_backup
    HMGAPI_FORCE=$force run $R/data/hmgapi/uninstall.sh; unset HMGAPI_FORCE
    has "uninstall with NEMESIS's script as the backup (FORCE=$force): the stock copy goes back, not the script" "the stock bytes come from /system/bin/app_process.hmgapi-stock instead" "$out"
    has "... (FORCE=$force) and it finishes" "HMG-API uninstalled" "$out"
    check "... (FORCE=$force) stock in .real, NEMESIS's script at app_process" "$STK|$NLPSUM" "$(md5sum < $R/system/bin/app_process.real)|$(md5sum < $R/system/bin/app_process)"
    nemesis_boot
    check "... (FORCE=$force) the zygote still starts" "$STK" "$(chain)"
done
script_backup
run $P/install.sh $P
has "... installing again takes the backup again" "app_process backup: NEMESIS LivePatch's script, not stock" "$out"
check "... now stock" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
run $R/data/hmgapi/uninstall.sh
has "... and then the uninstall finishes" "HMG-API uninstalled" "$out"
nemesis_boot
check "... the zygote still starts" "$STK" "$(chain)"

# (o) #406 review: an install that fails or is cut off while copying the backup. The copy went
# straight to the backup's name, so a short file stayed there; the next install kept it ("once"),
# the uninstall refused it as an unknown build and named HMGAPI_FORCE, and the forced uninstall put
# the short file into app_process.real and removed the stock copy: no zygote
forced_old $T/newfw; nemesis_boot
printf '#!/bin/sh\ncase "$2" in */data/hmgapi/stock/system/bin/app_process*) head -c 16 "$1" > "$2"; exit 1 ;; esac\nexec /bin/cp "$@"\n' > $T/bin/cp; chmod +x $T/bin/cp
B4=$(tree)
run $P/install.sh $P
rm -f $T/bin/cp
has "backup copy fails part-way: the install stops" "FAIL: backup /system/bin/app_process" "$out"
check "... /system unchanged" "$B4" "$(tree)"
check "... and no short file is left as the backup" "" "$(ls $R/data/hmgapi/stock/system/bin/)"
# ... the short file itself, as a release before this left it: taken again from what it's a copy of
head -c 16 $T/newfw > $R/data/hmgapi/stock/system/bin/app_process
run $P/install.sh $P
has "a short backup from an install that was cut off: taken again" "app_process backup: not the bytes of /system/bin/app_process.real (a copy that was cut off?): taking it again" "$out"
has "... and the install finishes" "installed. Restart the head unit" "$out"
check "... the backup is the stock binary" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
# ... on an update too (the backup is checked against the stock copy the wrapper runs)
head -c 16 $T/newfw > $R/data/hmgapi/stock/system/bin/app_process
run $P/install.sh $P
has "... on an update: taken again from the stock copy" "app_process backup: not the bytes of /system/bin/app_process.hmgapi-stock (a copy that was cut off?): taking it again" "$out"
check "... the backup is the stock binary" "$STK" "$(md5sum < $R/data/hmgapi/stock/system/bin/app_process)"
# ... and the uninstall never puts a short backup back, forced or not: the stock copy goes back
for force in 0 1; do
    head -c 16 $T/newfw > $R/data/hmgapi/stock/system/bin/app_process
    cp -r $R $T/keep
    HMGAPI_FORCE=$force run $R/data/hmgapi/uninstall.sh; unset HMGAPI_FORCE
    has "uninstall with a short backup (FORCE=$force): the stock copy goes back" "isn't the bytes of app_process.hmgapi-stock (a copy that was cut off?): the stock bytes come from /system/bin/app_process.hmgapi-stock instead" "$out"
    has "... (FORCE=$force) and it finishes" "HMG-API uninstalled" "$out"
    check "... (FORCE=$force) stock in .real" "$STK" "$(md5sum < $R/system/bin/app_process.real)"
    nemesis_boot
    check "... (FORCE=$force) the zygote still starts" "$STK" "$(chain)"
    [ $force = 1 ] || { rm -rf $R; mv $T/keep $R; }
done
rm -rf $T/keep
# (p) another tool's script at app_process (not NEMESIS's, no .real): never kept as the stock copy,
# forced or not. It would work until that tool rewrote or removed its script
rm -rf $R/data/hmgapi; rm -f $R/system/bin/app_process.real $R/system/bin/app_process.hmgapi-stock
printf '#!/system/bin/sh\n# some other tool\nexec /system/bin/app_process.orig "$@"\n' > $R/system/bin/app_process
B4=$(tree)
HMGAPI_FORCE=1 run $P/install.sh $P; unset HMGAPI_FORCE
has "another tool's script at app_process: refused, even forced" "isn't a stock binary (an HMG-API wrapper, NEMESIS LivePatch's script, another script or an empty file)" "$out"
check "... /system unchanged" "$B4" "$(tree)"
rm -f $R/system/bin/app_process.real $R/system/bin/app_process.hmgapi-stock; cp $T/newfw $R/system/bin/app_process; rm -rf $R/data/hmgapi; nemesis_boot

# (c) NEMESIS's script with no app_process.real: refused, nothing changed
rm -f $R/system/bin/app_process.real; rm -rf $R/data/hmgapi
B4=$(tree)
run $P/install.sh $P
has "NEMESIS's script without app_process.real refused" "app_process.real, the binary it runs, is missing, so nothing was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
cp $T/wrapper.old $P/app_process

# #477: keep all prior NEMESIS compatibility and recovery regressions above.
# Start these read-only-directory and partial-install cases from stock.
rm -f $R/system/bin/app_process.real $R/system/bin/app_process.hmgapi-stock
cp $T/newfw $R/system/bin/app_process
rm -rf $R/data/hmgapi
# The historical cases finish by restoring the original wrapper in the payload.
(cd $P && md5sum hmgapid lpatch app_process libhmgapi_hook.so libhmgapi_fetch.so libhmgapi_fxprobe.so hmgapi-hook.jar HmgApi.apk install.sh uninstall.sh lib.sh stock.txt app-pending.sh app-open.sh hook-check.sh after-nemesis.sh boot.sh MAPS.md5 > MANIFEST)
# Directory preflight: a destination that cannot take a new file must stop the
# installer before hmgapid/lpatch go in (#477). Directory permissions simulate
# read-only mounts without privileged mounts; root skips these checks.
rm -rf $R/data/hmgapi
for d in bin lib framework etc; do
    chmod a-w $R/system/$d
    if [ -w $R/system/$d ]; then
        chmod u+w $R/system/$d
        echo "skip  unwritable $d (root can write despite mode bits)"
        continue
    fi
    B4=$(tree)
    run $P/install.sh $P
    check "unwritable $d: install fails" 1 $rc
    has "... names the destination" "can't write /system/$d" "$out"
    check "... /system unchanged" "$B4" "$(tree)"
    check "... no install record" no "$([ -f $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
    chmod u+w $R/system/$d
    rm -rf $R/data/hmgapi
done

# Package recovery of the exact partial install from #477, using real uninstall
# code and a NEMESIS stub that requires the LivePatch bypass flag. A .real
# stock binary and untouched boot scripts must stay byte-identical.
cp $R/system/xbin/nemesis $T/nemesis.old
cat > $R/system/xbin/nemesis <<'NEM'
#!/bin/sh
echo "$*" >> "$ROOT/remount.log"
case "$*" in
    'remount rw --bypass-livepatch')
        [ "$OLD_NEMESIS" != 1 ] || exit 1
        [ "$HMGAPI_TEST_FARM" != 1 ] || chmod u+w "$ROOT/system/lib"
        [ "$FAIL_REMOUNT" != 1 ] ;;
    'remount rw') [ "$FAIL_REMOUNT" != 1 ] ;;
    'remount ro')
        [ "$HMGAPI_TEST_FARM" != 1 ] || chmod a-w "$ROOT/system/lib"
        exit 0 ;;
    *) exit 1 ;;
esac
NEM
chmod +x $R/system/xbin/nemesis
# The farm stands in for the read-only /system/lib from #477. A plain rw
# remount succeeds but leaves it read-only; --bypass-livepatch removes it.
: > $R/remount.log
export HMGAPI_TEST_REMOUNT=1 HMGAPI_TEST_FARM=1
chmod a-w $R/system/lib
if [ ! -w $R/system/lib ]; then
    run $P/install.sh $P
    check "LivePatch farm: install succeeds with bypass" 0 $rc
    has "... requested rw bypass" "remount rw --bypass-livepatch" "$(cat $R/remount.log)"
    check "... farm restored by ro remount" no "$([ -w $R/system/lib ] && echo yes || echo no)"
    check "... install recorded" yes "$([ -s $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
    export FAIL_REMOUNT=1
    B4=$(tree); : > $R/remount.log
    run $P/uninstall.sh
    check "uninstall rw remount fails after dropping farm: fails safely" 1 $rc
    check "... farm restored despite rw failure" no "$([ -w $R/system/lib ] && echo yes || echo no)"
    has "... ro attempted on failure" "remount ro" "$(cat $R/remount.log)"
    check "... /system files unchanged" "$B4" "$(tree)"
    unset FAIL_REMOUNT
    run $P/uninstall.sh
    check "... uninstall succeeds with the farm up" 0 $rc
    check "... daemon removed" no "$([ -e $R/system/bin/hmgapid ] && echo yes || echo no)"
    export FAIL_REMOUNT=1
    B4=$(tree); : > $R/remount.log
    run $P/install.sh $P
    check "install rw remount fails after dropping farm: fails safely" 1 $rc
    check "... farm restored despite rw failure" no "$([ -w $R/system/lib ] && echo yes || echo no)"
    has "... ro attempted on failure" "remount ro" "$(cat $R/remount.log)"
    check "... /system files unchanged" "$B4" "$(tree)"
    unset FAIL_REMOUNT
    # An unrecognised bypass flag must fall back, then preflight refuses the
    # still-read-only folder before writing hmgapid or lpatch.
    rm -rf $R/data/hmgapi; : > $R/remount.log
    export OLD_NEMESIS=1
    B4=$(tree); run $P/install.sh $P
    check "farm still read-only after fallback: install refused" 1 $rc
    has "... names /system/lib" "can't write /system/lib" "$out"
    check "... /system unchanged" "$B4" "$(tree)"
    check "... no incomplete install record" no "$([ -f $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
    unset OLD_NEMESIS
else
    echo "skip  LivePatch read-only farm (root ignores directory mode bits)"
fi
chmod u+w $R/system/lib; unset HMGAPI_TEST_FARM
# Older NEMESIS has no farms and rejects the flag: the ordinary remount works.
export OLD_NEMESIS=1
: > $R/remount.log
run $P/install.sh $P
check "older NEMESIS: install succeeds via ordinary remount fallback" 0 $rc
has "... ordinary rw requested" "remount rw
" "$(cat $R/remount.log)"
run $P/uninstall.sh
check "... uninstall succeeds via fallback too" 0 $rc
unset OLD_NEMESIS HMGAPI_TEST_REMOUNT

partial_install() {
    rm -rf $R/data/hmgapi
    mkdir -p $R/data/hmgapi/stock/system/bin $R/data/hmgapi/hook
    cp $T/newfw $R/system/bin/app_process.real
    printf '%s\n' "$NLP" > $R/system/bin/app_process
    cp $T/newfw $R/data/hmgapi/stock/system/bin/app_process
    cp $P/hmgapid $R/system/bin/hmgapid; cp $P/lpatch $R/system/bin/lpatch
    : > $R/remount.log
}
REPO=$PWD
# The existing P already is the payload; give the package a payload/ beside scripts.
PKG=$T/package; mkdir -p $PKG; ln -s $P $PKG/payload
# Use an absolute script path; the package's current directory selects its payload.
preuninstall() {
    set +e
    out=$(cd $PKG && env PATH="$T/bin:$PATH" ROOT=$R CAPCHECK=0 HMGAPI_TEST_REMOUNT=1 $SH "$REPO/install/nemesis/scripts/preuninstall.sh" 2>&1)
    rc=$?; set -e
}
# Reinstalling a fixed package is the one-step recovery when the owner wants
# to keep HMG-API: complete the partial install with LivePatch's farm up.
partial_install
chmod a-w $R/system/lib
if [ ! -w $R/system/lib ]; then
    export HMGAPI_TEST_REMOUNT=1 HMGAPI_TEST_FARM=1
    run $P/install.sh $P
    check "partial install + read-only farm: reinstall completes" 0 $rc
    check "... wrapper installed in .real" "$(md5sum < $P/app_process)" "$(md5sum < $R/system/bin/app_process.real)"
    check "... NEMESIS script preserved" "$NLP" "$(cat $R/system/bin/app_process)"
    check "... wrapper's stock copy is stock" "$STK" "$(md5sum < $R/system/bin/app_process.hmgapi-stock)"
    check "... farm is read-only again" no "$([ -w $R/system/lib ] && echo yes || echo no)"
    check "... install record exists" yes "$([ -s $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
    run $P/uninstall.sh
    check "... uninstall after reinstall succeeds" 0 $rc
    check "... stock .real restored" "$STK" "$(md5sum < $R/system/bin/app_process.real)"
    check "... NEMESIS script still preserved" "$NLP" "$(cat $R/system/bin/app_process)"
    unset HMGAPI_TEST_REMOUNT HMGAPI_TEST_FARM
else
    echo "skip  partial reinstall with read-only farm (root ignores directory mode bits)"
fi
chmod u+w $R/system/lib
for old in 0 1; do
    partial_install; export OLD_NEMESIS=$old
    IR=$(md5sum < $R/system/etc/install-recovery.sh); QB=$(md5sum < $R/system/etc/qb_runtime.sh)
    preuninstall
    check "partial install (old NEMESIS=$old): package uninstall succeeds" 0 $rc
    has "... identifies incomplete install" "install is incomplete" "$out"
    check "... daemon and patcher removed" no "$([ -e $R/system/bin/hmgapid ] || [ -e $R/system/bin/lpatch ] && echo yes || echo no)"
    check "... stock .real preserved" "$STK" "$(md5sum < $R/system/bin/app_process.real)"
    check "... LivePatch script preserved" "$NLP" "$(cat $R/system/bin/app_process)"
    check "... boot scripts untouched" "$IR|$QB" "$(md5sum < $R/system/etc/install-recovery.sh)|$(md5sum < $R/system/etc/qb_runtime.sh)"
    has "... bypass requested for recovery" "remount rw --bypass-livepatch" "$(cat $R/remount.log)"
    has "... ordinary ro remount restores farms" "remount ro" "$(cat $R/remount.log)"
done
unset OLD_NEMESIS
for bad in missing script truncated unknown; do
    partial_install
    case $bad in
        missing) rm $R/data/hmgapi/stock/system/bin/app_process ;;
        script) printf '%s\n' "$NLP" > $R/data/hmgapi/stock/system/bin/app_process; cp $P/app_process $R/system/bin/app_process.real ;;
        truncated) head -c 16 $T/newfw > $R/data/hmgapi/stock/system/bin/app_process ;;
        unknown) printf "$EH"'unknown' > $R/data/hmgapi/stock/system/bin/app_process ;;
    esac
    B4=$(tree); preuninstall
    check "partial recovery with $bad backup: fails (package must stay)" 1 $rc
    check "... /system unchanged" "$B4" "$(tree)"
    check "... no remount before validation" "" "$(cat $R/remount.log)"
done
partial_install; mv $PKG/payload $PKG/payload.away
B4=$(tree); preuninstall
check "partial recovery without package payload: fails" 1 $rc
check "... /system unchanged" "$B4" "$(tree)"
mv $PKG/payload.away $PKG/payload
rm -f $R/system/bin/hmgapid $R/system/bin/lpatch; rm -rf $R/data/hmgapi
B4=$(tree); preuninstall
check "no installation: package uninstall is a no-op" 0 $rc
check "... /system unchanged" "$B4" "$(tree)"
# Registered packages have no payload; a complete install uses the on-unit script.
rm -f $R/system/bin/app_process.real; cp $T/newfw $R/system/bin/app_process
cp $T/nemesis.old $R/system/xbin/nemesis
run $P/install.sh $P
mv $PKG/payload $PKG/payload.away
preuninstall
check "registered package: on-unit uninstall works" 0 $rc
check "... stock app_process restored" "$STK" "$(md5sum < $R/system/bin/app_process)"
mv $PKG/payload.away $PKG/payload
# Package uninstaller selection, using stand-ins for the scripts to observe
# selection without changing /system. Preserve the payload for later callers.
cp $P/uninstall.sh $T/uninstall.real; cp $P/VERSION $T/version.real
printf '#!/system/bin/sh\necho payload-uninstaller\n' > $P/uninstall.sh
mkdir -p $R/data/hmgapi
printf '#!/system/bin/sh\necho on-unit-uninstaller\n' > $R/data/hmgapi/uninstall.sh
for installed in 1.0.2 1.1.0 2.0.0 unknown; do
    echo 1.1.0 > $P/VERSION
    echo "version $installed" > $R/data/hmgapi/installed.txt
    case $installed in 1.0.2|1.1.0) want=payload-uninstaller ;; *) want=on-unit-uninstaller ;; esac
    preuninstall
    check "package 1.1.0, installed $installed: uninstaller selection" "$want" "$out"
    check "... succeeds" 0 $rc
done
rm $R/data/hmgapi/uninstall.sh
preuninstall
check "package older but on-unit script missing: payload recovery selected" payload-uninstaller "$out"
mv $T/uninstall.real $P/uninstall.sh; mv $T/version.real $P/VERSION

# The install record and the on-unit uninstaller: a /data that can't take them fails the install,
# never "installed" with HMG-API's files on /system and nothing to uninstall them with. A full
# /data (a stand-in cp that runs out of room copying the uninstaller): before /system changes
rm -rf $R/data/hmgapi
B4=$(tree)
printf '#!/bin/sh\nif [ "$FAKE_CP_FULL" = 1 ]; then case "$*" in *uninstall.sh*/data/hmgapi*) echo "cp: write error: No space left on device" >&2; exit 1 ;; esac; fi\nexec %s "$@"\n' "$(command -v cp)" > $T/bin/cp
chmod +x $T/bin/cp
FAKE_CP_FULL=1; export FAKE_CP_FULL
run $P/install.sh $P
unset FAKE_CP_FULL
check "/data can't take the uninstaller: install fails" 1 $rc
has "... saying so, and that /system wasn't changed" "can't save HMG-API's install record and uninstaller in $R/data/hmgapi (is /data full or read-only?), so nothing on /system was changed" "$out"
check "... /system unchanged" "$B4" "$(tree)"
check "... no install record, nothing staged left" no "$([ -e $R/data/hmgapi/installed.txt ] || [ -e $R/data/hmgapi/record.new ] && echo yes || echo no)"
check "... the progress screen says failed" failed "$(pv state)"
rm -f $T/bin/cp
# /data read-only once /system changed (a stand-in sync makes /data/hmgapi unwritable once the
# wrapper is in): failed, the hooks off, and the two ways out it names both work
mv $T/bin/sync $T/bin/sync.real
printf '#!/bin/sh\nif [ "$FAKE_RO_DATA" = 1 ] && [ "$(md5sum < %s/system/bin/app_process)" = "$(md5sum < %s/app_process)" ]; then chmod a-w %s/data/hmgapi; fi\nexec %s/bin/sync.real\n' "$R" "$P" "$R" "$T" > $T/bin/sync
chmod +x $T/bin/sync
mkdir -p $T/rocheck; chmod a-w $T/rocheck
if [ ! -w $T/rocheck ]; then
    rm -rf $R/data/hmgapi
    FAKE_RO_DATA=1; export FAKE_RO_DATA
    run $P/install.sh $P
    unset FAKE_RO_DATA
    chmod u+w $R/data/hmgapi
    check "/data read-only after the swap: install fails" 1 $rc
    has "... names the ways out" "couldn't be saved in $R/data/hmgapi (is /data full or read-only?); there's no install record on the unit, and HMG-API's hooks weren't turned on. Run the install again once /data takes files, or uninstall with the HMG-API USB stick (HMGAPI/UNINSTALL)." "$out"
    check "... the hooks stay off" no "$([ -e $R/data/hmgapi/hook/enable ] && echo yes || echo no)"
    check "... no record" no "$([ -e $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
    check "... the progress screen says failed" failed "$(pv state)"
    cp -a $R $T/root.ro
    run $P/install.sh $P
    check "... the install again: installed" 0 $rc
    check "... with its record and uninstaller" yes "$([ -s $R/data/hmgapi/installed.txt ] && [ -x $R/data/hmgapi/uninstall.sh ] && echo yes || echo no)"
    check "... the record's md5s are the files on /system" "$(md5sum < $P/hmgapid | cut -c1-32)|$(md5sum < $P/app_process | cut -c1-32)" "$(while read k m f; do [ "$k $f" = "file /system/bin/hmgapid" ] && echo "$m"; done < $R/data/hmgapi/installed.txt)|$(while read k m f; do [ "$k $f" = "file /system/bin/app_process" ] && echo "$m"; done < $R/data/hmgapi/installed.txt)"
    check "... nothing left staged" no "$([ -e $R/data/hmgapi/record.new ] && echo yes || echo no)"
    run $R/data/hmgapi/uninstall.sh
    check "... then the uninstall: /system as before" "0|$B4" "$rc|$(tree)"
    # ... or, from the failed one, the USB stick's way: the payload's uninstaller, none on the unit
    rm -rf $R; mv $T/root.ro $R
    check "... (the failed install left no uninstaller on the unit)" no "$([ -e $R/data/hmgapi/uninstall.sh ] && echo yes || echo no)"
    run $P/uninstall.sh
    check "... the payload's uninstall: /system as before" "0|$B4" "$rc|$(tree)"
else
    echo "skip  /data read-only after the swap (root ignores directory mode bits)"
fi
chmod u+w $T/rocheck
mv $T/bin/sync.real $T/bin/sync

# the staged copies are checked before /system changes: one that isn't the payload's (a stand-in
# cp that writes boot.sh short and says it worked) stops the install with nothing changed
rm -rf $R/data/hmgapi
B4=$(tree)
printf '#!/bin/sh\n%s "$@" || exit 1\nif [ "$FAKE_CP_SHORT" = 1 ]; then case "$*" in *record.new/boot.sh*) eval "f=\\${$#}"; printf x > "$f" ;; esac; fi\nexit 0\n' "$(command -v cp)" > $T/bin/cp
chmod +x $T/bin/cp
FAKE_CP_SHORT=1; export FAKE_CP_SHORT
run $P/install.sh $P
unset FAKE_CP_SHORT
rm -f $T/bin/cp
check "a staged script that isn't the payload's (md5): install fails" 1 $rc
has "... saying so" "can't save HMG-API's install record and uninstaller in $R/data/hmgapi" "$out"
check "... /system unchanged" "$B4" "$(tree)"
check "... nothing staged left, no record" no "$([ -e $R/data/hmgapi/record.new ] || [ -e $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
# ... by the MANIFEST, never by the payload file's own md5: one that went bad after the payload's check
# (a stand-in cp that changes the stick's stock.txt and its staged copy alike) stops it the same way
cp $P/stock.txt $T/stock.txt.good
printf '#!/bin/sh\n%s "$@" || exit 1\nif [ "$FAKE_CP_BAD" = 1 ]; then case "$*" in *record.new/stock.txt*) eval "f=\\${$#}"; echo "# bad" >> "$f"; echo "# bad" >> %s/stock.txt ;; esac; fi\nexit 0\n' "$(command -v cp)" "$P" > $T/bin/cp
chmod +x $T/bin/cp
FAKE_CP_BAD=1; export FAKE_CP_BAD
run $P/install.sh $P
unset FAKE_CP_BAD
rm -f $T/bin/cp; cp $T/stock.txt.good $P/stock.txt
check "a staged script that went bad with its payload file alike (not the MANIFEST's md5): install fails" 1 $rc
has "... saying so" "can't save HMG-API's install record and uninstaller in $R/data/hmgapi" "$out"
check "... /system unchanged" "$B4" "$(tree)"
check "... nothing staged left, no record" no "$([ -e $R/data/hmgapi/record.new ] || [ -e $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
# ... and the staged record is checked whole: one whose writes went nowhere (a stand-in chmod puts it
# on /dev/null just before it's written) stops the install the same way
printf '#!/bin/sh\nif [ "$FAKE_REC_NULL" = 1 ]; then case "$*" in *record.new/uninstall.sh*) ln -s /dev/null "${2%%/uninstall.sh}/installed.txt" ;; esac; fi\nexec %s "$@"\n' "$(command -v chmod)" > $T/bin/chmod
chmod +x $T/bin/chmod
FAKE_REC_NULL=1; export FAKE_REC_NULL
run $P/install.sh $P
unset FAKE_REC_NULL
rm -f $T/bin/chmod
check "an install record that didn't land whole: install fails" 1 $rc
has "... saying so" "can't save HMG-API's install record and uninstaller in $R/data/hmgapi" "$out"
check "... /system unchanged" "$B4" "$(tree)"
check "... no record" no "$([ -e $R/data/hmgapi/installed.txt ] || [ -L $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
# the record goes in last: a rename that fails before it (a stand-in mv refusing boot.sh, a script
# before the uninstaller) leaves no record on the unit, so a record there always has its uninstaller,
# and no uninstaller without the scripts it needs. What's said goes by what's on the unit.
# FAKE_MV_LOG: each rename into /data/hmgapi, in order
printf '#!/bin/sh\nif [ -n "$FAKE_MV_FAIL" ]; then case "$1" in *record.new/$FAKE_MV_FAIL) echo "mv: Read-only file system" >&2; exit 1 ;; esac; fi\n[ -n "$FAKE_MV_LOG" ] && case "$2" in %s/data/hmgapi/*) echo "${2##*/}" >> "$FAKE_MV_LOG" ;; esac\nexec %s "$@"\n' "$R" "$(command -v mv)" > $T/bin/mv
chmod +x $T/bin/mv
FAKE_MV_FAIL=boot.sh; export FAKE_MV_FAIL
run $P/install.sh $P
check "a rename refused before the record's: install fails" 1 $rc
check "... no record without its uninstaller: the record not in" no "$([ -e $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
check "... the uninstaller, moved last of the scripts, not in either (the USB stick's own then runs)" no "$([ -e $R/data/hmgapi/uninstall.sh ] && echo yes || echo no)"
check "... the scripts before it in" yes "$([ -f $R/data/hmgapi/lib.sh ] && [ -f $R/data/hmgapi/stock.txt ] && echo yes || echo no)"
has "... a new install: no record, the hooks off" "there's no install record on the unit, and HMG-API's hooks weren't turned on." "$out"
check "... the hooks off" no "$([ -e $R/data/hmgapi/hook/enable ] && echo yes || echo no)"
# an update (the wrapper in) with no record: never "the previous record stays"
run $P/install.sh $P
check "... an update after it, the same rename refused: fails" 1 $rc
has "... no record, the hooks still off" "there's no install record on the unit, and HMG-API's hooks weren't turned on." "$out"
unset FAKE_MV_FAIL
run $P/install.sh $P
check "... the install again: installed" 0 $rc
# the record the very last of HMG-API's own steps: after the scripts, hook/enable and the hook maps
rm -f $T/mv.log; FAKE_MV_LOG=$T/mv.log; export FAKE_MV_LOG
run $P/install.sh $P
unset FAKE_MV_LOG
check "an update: installed" 0 $rc
check "... the scripts, the uninstaller last of them, then the hook maps, then the record" "lib.sh stock.txt app-pending.sh hook-check.sh after-nemesis.sh boot.sh uninstall.sh maps installed.txt" "$(echo $(grep -x -e lib.sh -e stock.txt -e app-pending.sh -e hook-check.sh -e after-nemesis.sh -e boot.sh -e uninstall.sh -e maps -e installed.txt $T/mv.log))"
# an update with a record, the record's own rename refused: the previous one stays, the hooks on
FAKE_MV_FAIL=installed.txt; export FAKE_MV_FAIL
run $P/install.sh $P
check "an update, the record's rename refused: fails" 1 $rc
has "... the previous record stays, the hooks on" "the previous install record stays, and HMG-API's hooks are on (they run at the next restart)" "$out"
unset FAKE_MV_FAIL
run $R/data/hmgapi/uninstall.sh
check "... the uninstall from it: /system as before" "0|$B4" "$rc|$(tree)"
# a new install over a firmware start-over (/system stock, an old hook/enable still in /data): said as it is
rm -rf $R/data/hmgapi; mkdir -p $R/data/hmgapi/hook; true > $R/data/hmgapi/hook/enable
FAKE_MV_FAIL=lib.sh; export FAKE_MV_FAIL
run $P/install.sh $P
unset FAKE_MV_FAIL
check "a new install, an old hook/enable there, the first rename refused: fails" 1 $rc
has "... no record, the hooks on (they run at the next restart)" "there's no install record on the unit, and HMG-API's hooks are on (they run at the next restart)" "$out"
# ... with the boot guard tripped, or the owner's off switch: never "they run at the next restart"
for k in tripped disable; do
    rm -rf $R/data/hmgapi; mkdir -p $R/data/hmgapi/hook; true > $R/data/hmgapi/hook/enable; true > $R/data/hmgapi/hook/$k
    FAKE_MV_FAIL=lib.sh; export FAKE_MV_FAIL
    run $P/install.sh $P
    unset FAKE_MV_FAIL
    check "... hook/$k there too: fails" 1 $rc
    has "... the hooks said to stay off" "there's no install record on the unit, and HMG-API's hooks stay off (turned off on the unit: hook/disable, or the boot guard's hook/tripped)" "$out"
    hasnt "... never that they run" "they run at the next restart" "$out"
done
run $P/install.sh $P
run $R/data/hmgapi/uninstall.sh
check "... the install again, then the uninstall: /system as before" "0|$B4" "$rc|$(tree)"
# the uninstaller's own rename refused on a new install: its scripts in, no uninstaller of the
# unit's own, and the USB stick's (the payload's) puts /system back
rm -rf $R/data/hmgapi
FAKE_MV_FAIL=uninstall.sh; export FAKE_MV_FAIL
run $P/install.sh $P
unset FAKE_MV_FAIL
check "a new install, the uninstaller's rename refused: fails" 1 $rc
check "... no uninstaller, no record on the unit" no "$([ -e $R/data/hmgapi/uninstall.sh ] || [ -e $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
run $P/uninstall.sh
check "... the USB stick's uninstall: /system as before" "0|$B4" "$rc|$(tree)"
# a new install, the record's rename refused (the last step): the hooks on and the maps in, no record,
# so the USB stick never says "already installed" with the hooks off
rm -rf $R/data/hmgapi
FAKE_MV_FAIL=installed.txt; export FAKE_MV_FAIL
run $P/install.sh $P
unset FAKE_MV_FAIL
check "a new install, the record's rename refused: fails" 1 $rc
has "... no record, the hooks on" "there's no install record on the unit, and HMG-API's hooks are on (they run at the next restart)" "$out"
check "... hook/enable and the hook maps in before it" "yes yes no" "$([ -f $R/data/hmgapi/hook/enable ] && echo yes || echo no) $([ -d $R/data/hmgapi/maps ] && echo yes || echo no) $([ -e $R/data/hmgapi/installed.txt ] && echo yes || echo no)"
run $P/install.sh $P
check "... the install again: installed" 0 $rc
run $R/data/hmgapi/uninstall.sh
check "... then the uninstall: /system as before" "0|$B4" "$rc|$(tree)"
rm -f $T/bin/mv
exit $fail
