#!/bin/sh
# Off-car test of uninstall.sh after an engine apply that was cut off (#630), with the real engine:
# the change goes back to stock first, or the uninstall stops with HMG-API still there; the stock
# copies are never deleted while they're needed; apps an apply stopped aren't left off for good; and
# with Android down app_process goes back to stock whatever the engine does.
# Needs a JDK. No build: the unit is made up, with stand-ins for HMG-API's binaries.
set -e
cd "$(dirname "$0")/../.."
SH=${UNIT_SH:-sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
CP=$T/cp; mkdir -p $CP; sh tools/engine-classes.sh "$CP"
R=$T/root; D=$R/data/hmgapi; S=$D/state
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
yn() { if [ -e "$1" ]; then echo yes; else echo no; fi; }
sum() { md5sum < "$1" 2>/dev/null | cut -c1-32; }
tree() { (cd $R/system && find . -type f | LC_ALL=C sort | while read -r f; do echo "$(sum "$f") $f"; done) }

# the unit's tools; pm keeps the apps that are off in pm.off, and refuses the ones in PM_REFUSE
mkdir -p $T/bin
printf '#!/bin/sh\nexec md5sum "$@"\n' > $T/bin/md5
printf '#!/bin/sh\nexit 0\n' > $T/bin/chown
printf '#!/bin/sh\ncase $1 in sys.boot_completed) echo "${UP:-}" ;; ro.build.fingerprint) echo test/fw ;; esac\nexit 0\n' > $T/bin/getprop
cat > $T/bin/pm <<PM
#!/bin/sh
case "\$1" in
    path) [ "\$UP" = 1 ] && [ -z "\$PM_DEAD" ] && echo "package:/system/framework/framework-res.apk" ;;
    list) [ "\$3" = -f ] && echo "package:/system/app/Test.apk=com.test.app" || sed 's/^/package:/' $T/pm.off ;;
    disable) echo "\$2" >> $T/pm.off; echo "Package \$2 new state: disabled" ;;
    enable)
        [ "\$UP" = 1 ] || { echo "Error: Could not access the Package Manager.  Is the system running?"; exit 1; }
        case " \$PM_REFUSE " in *" \$2 "*) echo "Error: refused"; exit 1 ;; esac
        grep -vx "\$2" $T/pm.off > $T/pm.n; mv $T/pm.n $T/pm.off; echo "Package \$2 new state: enabled" ;;
esac
PM
cat > $T/bin/engine <<ENG
#!/bin/sh
echo "\$*" >> $T/engine.calls
[ -e $R/system/bin/hmgapid ] || { echo "hmgapid: not found"; exit 127; }   # it runs through hmgapid
# app_process can't run it: Dalvik doesn't start. NO_ENGINE=lib: because of the mod's a.so
case "\$NO_ENGINE" in "") ;; lib) ! grep -q "mod a" $R/system/lib/a.so || exit 1 ;; *) exit 1 ;; esac
exec env HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \\
    HMGAPI_PM=$T/bin/pm HMGAPI_PROPS="sys.boot_completed=\$UP ro.build.fingerprint=test/fw" java -cp $CP hmgapi.engine.Engine "\$@"
ENG
chmod +x $T/bin/*
# clean: macOS's sh (bash 3.2) keeps X=1 of "X=1 un" set after the function: not for the next case
clean() { unset PM_DEAD PM_REFUSE HMGAPI_TEST_CUT; }
eng() { set +e; out=$(env PATH="$T/bin:$PATH" $T/bin/engine "$@" 2>&1); rc=$?; set -e; clean; }
un() { : > $T/engine.calls; set +e; out=$(cd $T && env PATH="$T/bin:$PATH" ROOT=$R CAPCHECK=0 HMGAPI_TEST_ENGINE=$T/bin/engine $SH $D/uninstall.sh "$@" 2>&1); rc=$?; set -e; clean; }

# ---- a stock unit, then HMG-API on it with a mod that changes a library, an app and adds a file
EH='\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000\001\000\000\000\000\000\000\000\064\000\000\000\000\000\000\000\000\000\000\000\064\000\040\000\001\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\124\000\000\000\005\000\000\000\000\020\000\000'
mkdir -p $R/system/bin $R/system/lib $R/system/framework $R/system/etc $R/system/app $R/data/system $R/data/dalvik-cache $R/dev
{ printf "$EH"; echo stock; } > $R/system/bin/app_process; chmod 755 $R/system/bin/app_process
echo "stock a" > $R/system/lib/a.so; echo "stock app" > $R/system/app/Test.apk
printf 'echo qb stock\n' > $R/system/etc/qb_runtime.sh
printf '<packages><package name="com.test.app" flags="1" /></packages>\n' > $R/data/system/packages.xml
STOCK=$(tree); AP=$(sum $R/system/bin/app_process)
mkdir -p $D/stock/system/bin $D/hook $D/settings $D/state $D/mods/m
cp $R/system/bin/app_process $D/stock/system/bin/app_process; cp $R/system/bin/app_process $R/system/bin/app_process.hmgapi-stock
{ printf "$EH"; echo "runs /system/bin/app_process.hmgapi-stock, else /data/hmgapi/stock/system/bin/app_process"; } > $R/system/bin/app_process
for f in bin/lpatch lib/libhmgapi_hook.so framework/hmgapi-hook.jar; do echo hmgapi > $R/system/$f; done
printf '#!/bin/sh\n[ "$1" != remount ] || [ -z "$NO_REMOUNT" ]\n' > $R/system/bin/hmgapid; chmod 755 $R/system/bin/hmgapid
printf 'version 2.0.0\nfile %s /system/bin/app_process\n' "$(sum $R/system/bin/app_process)" > $D/installed.txt
cp install/common/uninstall.sh install/common/lib.sh install/common/boot.sh $D/; echo "$AP test stock" > $D/stock.txt
echo '{"base": false}' > $D/settings/hmgapi.json; : > $D/hook/enable
printf '{"id": "m", "version": "1.0.0"}\n' > $D/mods/m/mod.json
echo "mod a" > $D/mods/m/a; echo "mod app" > $D/mods/m/app; echo "mod n" > $D/mods/m/n
printf '{"changes": [{"type": "add", "path": "/system/lib/a.so", "src": "a", "stock": "any"},
  {"type": "add", "path": "/system/app/Test.apk", "src": "app", "stock": "any"},
  {"type": "add", "path": "/system/lib/n.so", "src": "n"}]}\n' > $D/mods/m/patches.json
INST=$(tree)
cp -R -p $R $T/installed
fresh() { rm -rf $R; cp -R -p $T/installed $R; : > $T/pm.off; }
cutoff() { fresh; HMGAPI_TEST_CUT=${1:-settings} UP=1 eng apply; }   # a first apply cut off: every file changed, no files.json
saved() {   # that file's saved copy, where the journal says it is
    python3 -c 'import json, sys
print([e["prev"] for e in json.load(open(sys.argv[1]))["entries"] if e["path"] == sys.argv[2]][0])' $S/journal.json "$1"
}
unit() {   # what's left: the exit code, /system stock or not, HMG-API's data there or not
    echo "$rc $([ "$(tree)" = "$STOCK" ] && echo stock || echo changed) $(yn $D)"
}
cutoff
check "a first apply cut off: files changed, only the journal says so" "137 changed yes yes no" "$(unit) $(yn $S/journal.json) $(yn $S/files.json)"
check "... the app it stopped is off" com.test.app "$(cat $T/pm.off)"

# ---- the uninstall before any recover ran
UP=1 un
check "uninstalled right after: /system is stock" "0 stock yes" "$(unit)"
has "... the cut-off apply rolled back first" "unfinished apply rolled back" "$out"
check "... the app on again" "|no" "$(cat $T/pm.off)|$(yn $S/held.txt)"
cutoff; UP=1 un --purge
check "... with --purge: stock, the data gone" "0 stock no" "$(unit)"
# staged-swap.json alone (cut off before its journal)
fresh; echo '{"ids": []}' > $S/staged-swap.json; UP=1 un --purge
check "staged updates' record alone: recovered, then uninstalled" "0 stock no" "$(unit)"

# ---- the saved copy damaged: HMG-API's stock backup, the same bytes, goes back instead
cutoff; echo x >> "$(saved /system/lib/a.so)"; UP=1 un --purge
check "a saved copy damaged, the stock backup good: stock all the same, the data gone" "0 stock no" "$(unit)"
has "... said" "/system/lib/a.so: its saved copy is damaged; HMG-API's stock backup has the same bytes, so that goes back" "$out"
# ... both damaged: nothing on the unit can put it back
cutoff; echo x >> "$(saved /system/lib/a.so)"; echo x >> $D/stock/system/lib/a.so; UP=1 un --purge
check "both copies damaged: uninstalled, the data kept in spite of --purge" "0 changed yes" "$(unit)"
check "... only that file isn't stock" "$(echo "$STOCK" | grep -v a.so)" "$(tree | grep -v a.so)"
has "... never called stock" "warning: an apply was cut off and its record or saved copies were damaged" "$out"
has "... nor 'no file had changed'" "unfinished apply rolled back" "$out"
hasnt "... or back to stock" "mods' changes back to stock" "$out"
has "... which file" "[/system/lib/a.so] may stay changed" "$out"
has "... what puts it back" "Installing the head unit's own firmware again" "$out"
has "... why the data stays" "/data/hmgapi isn't deleted (--purge), because a file may still be changed" "$out"
# ... a journal that can't be read says nothing at all
cutoff; echo '{"trial": fal' > $S/journal.json; UP=1 un --purge
check "the journal itself damaged: the undo's list says what it changed: stock, the data gone" "0 stock no" "$(unit)"
cutoff; echo '{"trial": fal' > $S/journal.json; rm -r $S/undo; UP=1 un --purge
check "... no such list either: uninstalled, the data kept" "0 changed yes" "$(unit)"
has "... said" "may still be changed" "$out"
hasnt "... not called stock" "mods' changes back to stock" "$out"
has "... and the way to delete it all the same" "uninstall with --purge --keep-nothing" "$out"
UP=1 un --purge
check "... another --purge doesn't get past it" "0 changed yes" "$(unit)"
UP=1 un --keep-nothing
check "... nor --keep-nothing without --purge" "0 changed yes" "$(unit)"
UP=1 un --purge --keep-nothing
check "... --purge --keep-nothing does" "0 changed no" "$(unit)"
has "... with a warning" "warning: deleting /data/hmgapi as asked (--keep-nothing), though a /system file may still be changed" "$out"
cutoff; echo x >> "$(saved /system/lib/a.so)"; echo x >> $D/stock/system/lib/a.so; UP=1 un --keep-nothing --purge
check "... the same at once, with a file that has no good copy left" "0 changed no" "$(unit)"
cutoff; UP=1 un --purge --keep-nothing
check "--keep-nothing with nothing damaged: as --purge" "0 stock no" "$(unit)"
hasnt "... no warning" "as asked (--keep-nothing)" "$out"

# ---- the rollback fails: nothing of HMG-API goes while Android is up
cutoff; WAS=$(tree); export HMGAPI_TEST_FAIL="remount:rw"; UP=1 un --purge; unset HMGAPI_TEST_FAIL
check "the rollback fails, Android up: stopped, nothing removed" "1 changed yes" "$(unit)"
check "... /system as it was, the journal and hooks too" "$WAS yes no" "$(tree) $(yn $S/journal.json) $(yn $D/hook/disable)"
has "... said" "FAIL: a change that was cut off couldn't be rolled back (engine recover, exit 1; see the lines above), so HMG-API stays installed and nothing of it was removed" "$out"
UP=1 un --purge
check "... again, and it works: stock" "0 stock no" "$(unit)"
# the engine busy with another run
cutoff; WAS=$(tree)
printf '#!/bin/sh\necho "busy: another engine run (apply 12) has not finished; try again when it has"; exit 4\n' > $T/bin/engine.busy; chmod +x $T/bin/engine.busy
mv $T/bin/engine $T/bin/engine.real; mv $T/bin/engine.busy $T/bin/engine; UP=1 un
check "another engine run going on: stopped, /system untouched" "1 $WAS" "$rc $(tree)"
UP= un; mv $T/bin/engine.real $T/bin/engine
check "... Android down (that run is stuck): app_process stock all the same, the journal kept" "1 $AP yes" "$rc $(sum $R/system/bin/app_process) $(yn $S/journal.json)"
# ... busy at the restore (a finished apply, nothing cut off): nothing removed, so the full-apply
# mark this run wrote goes again (the next update isn't owed a full apply); one already there stays
fresh; UP=1 eng apply; rm -f $S/full-apply-owed; WAS=$(tree)
printf '#!/bin/sh\n[ "$1" = restore ] && { echo "busy: another engine run (apply 12) has not finished; try again when it has"; exit 4; }\nexec %s/bin/engine.real "$@"\n' "$T" > $T/bin/engine.busy; chmod +x $T/bin/engine.busy
mv $T/bin/engine $T/bin/engine.real; mv $T/bin/engine.busy $T/bin/engine; UP=1 un
check "busy at the restore: stopped, /system untouched, no full-apply mark left" "1 $WAS no" "$rc $(tree) $(yn $S/full-apply-owed)"
: > $S/full-apply-owed; UP=1 un; mv $T/bin/engine.real $T/bin/engine
check "... a mark from before it stays" "1 yes" "$rc $(yn $S/full-apply-owed)"
rm -f $S/full-apply-owed

# ---- Android down and the engine can't run at all (Dalvik broken): app_process goes back to stock
ways() { echo "$(sum $R/system/bin/app_process) $(yn $D/hook/disable) $(yn $R/system/bin/hmgapid) $(yn $R/system/bin/app_process.hmgapi-stock) $(yn $D/boot.sh) $(yn $D/installed.txt)"; }
cutoff; export NO_ENGINE=1; UP= un; unset NO_ENGINE
check "Android down, the engine can't run: stopped, app_process stock, hooks off, hmgapid and the rest there" "1 $AP yes yes yes yes yes" "$rc $(ways)"
check "... the journal and the stock copies kept" "yes yes" "$(yn $S/journal.json) $(yn $D/stock/system/lib/a.so)"
has "... said, with what to do" "Android isn't up, so its hooks are off from the next start and app_process is stock again. Restart the head unit" "$out"
has "... and by hand" "put the stock copies back by hand" "$out"
UP=1 un --purge
check "... once the engine runs: not taken for a firmware update, stock" "0 stock no" "$(unit)"
# ... Android died after it was up: sys.boot_completed is still 1, but nothing answers
cutoff; export NO_ENGINE=1; PM_DEAD=1 UP=1 un; unset NO_ENGINE
check "Android crashed since it was up: down all the same, app_process stock" "1 $AP yes yes yes yes yes" "$rc $(ways)"
# ... what changed since the last good start is put back without the engine (boot.sh undo)
fresh; UP=1 eng apply; export NO_ENGINE=lib; UP= un; unset NO_ENGINE
check "Android down, a mod's file keeps the engine from running: undone first, then uninstalled" "0 stock yes" "$(unit)"
has "... said" "what changed since the last good start goes back without it first (boot.sh undo)" "$out"
hasnt "... no word of a restart in the middle" "Restart the head unit.
HMG" "$out"
fresh; UP=1 eng apply; export NO_ENGINE=1; UP= un; unset NO_ENGINE
check "... the engine never runs: stopped, but every file is stock" "1 $AP yes yes yes yes yes" "$rc $(ways)"
check "... the added one too" "$(echo "$STOCK" | grep -v app_process)" "$(tree | grep -v -e app_process -e hmgapi -e lpatch)"
hasnt "... the undo isn't asked for again" "boot.sh undo', restart" "$out"
UP=1 un --purge
check "... again with Android up: finished" "0 stock no" "$(unit)"
cutoff; export NO_ENGINE=lib; UP= un; unset NO_ENGINE
check "... the same with the apply cut off: every file stock, its journal closed" "1 $(echo "$STOCK" | grep -v app_process) no" "$rc $(tree | grep -v -e app_process -e hmgapi -e lpatch) $(yn $S/journal.json)"
fresh; UP=1 eng apply; NO_REMOUNT=1; export NO_REMOUNT NO_ENGINE=1; UP= un; unset NO_ENGINE NO_REMOUNT
check "... the undo can't: stopped, its list kept" "1 $AP yes" "$rc $(sum $R/system/bin/app_process) $(yn $S/undo/list)"
has "... and named, before the copies by hand" "first undo the last change: hmgapid sh 'sh /data/hmgapi/boot.sh undo', restart, and uninstall again. If that doesn't help, put the stock copies back by hand" "$out"
fresh; UP=1 eng apply; WAS=$(tree); export HMGAPI_TEST_FAIL="remount:rw"; UP=1 un; unset HMGAPI_TEST_FAIL
check "... never with Android up" "1 $WAS yes" "$rc $(tree) $(yn $S/undo/list)"
# ... one that was begun by hand and isn't finished: some files are back, some aren't
fresh; UP=1 eng apply; : > $S/undo/by-owner; cp -p $D/stock/system/lib/a.so $R/system/lib/a.so; UP=1 un
check "an undo by hand cut off, Android up: uninstalled, stock" "0 stock yes" "$(unit)"
# ... of a mod turned off since: files that aren't on the record are back, and one never fits
fresh; UP=1 eng apply; rm -rf $S/undo; : > $D/mods/m/.disabled; UP=1 eng apply
printf '#!/bin/sh\ncase $1 in */undo/files/*) ! grep -q "mod a" "$1" || exit 1 ;; esac\nexec /bin/cp "$@"\n' > $T/bin/cp; chmod +x $T/bin/cp
set +e; env PATH="$T/bin:$PATH" ROOT=$R $SH $D/boot.sh undo > /dev/null 2>&1; rc=$?; set -e
check "an undo that can't get to its end: a mod's files are back" "2 mod n yes" "$rc $(cat $R/system/lib/n.so) $(yn $S/undo/by-owner)"
UP= un; rm $T/bin/cp
check "... uninstalled all the same, Android down, stock" "0 stock yes" "$(unit)"
# ... and it's at work itself, with Android up (engine: "busy")
fresh; UP=1 eng apply
printf '#!/bin/sh\necho "busy: HMG-API is putting back files that kept Android from starting; try again when it has"; exit 4\n' > $T/bin/engine.busy; chmod +x $T/bin/engine.busy
mv $T/bin/engine $T/bin/engine.real; mv $T/bin/engine.busy $T/bin/engine; UP=1 un; mv $T/bin/engine.real $T/bin/engine
has "boot.sh's undo at work: says it's busy" "FAIL: HMG-API is busy with another change" "$out"
# ... the same with a finished apply (files.json), and with app_process.hmgapi-stock gone
fresh; UP=1 eng apply; rm $R/system/bin/app_process.hmgapi-stock; export NO_ENGINE=1; UP= un; unset NO_ENGINE
check "the same after a finished apply, no app_process.hmgapi-stock: it's put back for the next run" "1 $AP yes yes yes yes yes" "$rc $(ways)"
UP=1 un
check "... which finishes: stock" "0 stock yes" "$(unit)"

# ... no room for that copy: app_process goes back all the same
fresh; UP=1 eng apply; rm $R/system/bin/app_process.hmgapi-stock; mkdir $R/system/bin/app_process.hmgapi-stock.hmgapi-new
export NO_ENGINE=1; UP= un; unset NO_ENGINE
check "... and can't be written: app_process stock all the same" "1 $AP" "$rc $(sum $R/system/bin/app_process)"
has "... said" "warning: couldn't write app_process.hmgapi-stock" "$out"
rm -r $R/system/bin/app_process.hmgapi-stock.hmgapi-new; UP=1 un --purge
check "... the next run doesn't take that for a firmware update: stock" "0 stock no" "$(unit)"

# ---- apps an apply stopped, and only Android can start them
cutoff; UP= un --purge
check "Android down, an app still off: stopped, app_process stock, the boot steps there to start it" "1 $AP yes yes yes yes yes" "$rc $(ways)"
check "... the mods' files stock, the app still on the list" "$(echo "$STOCK" | grep -v app_process) com.test.app" "$(tree | grep -v -e app_process -e hmgapi -e lpatch) $(cat $S/held.txt)"
has "... said" "only Android can start them again: com.test.app, so HMG-API stays installed" "$out"
UP=1 un --purge
check "... again with Android up: the app on, stock, the data gone" "0 stock no |" "$(unit) $(cat $T/pm.off)|"
# pm refusing with Android up: never a dead end, but said, and the list kept
cutoff; PM_REFUSE=com.test.app UP=1 un --purge
check "pm refuses to start the app: uninstalled, the list kept in spite of --purge" "0 stock yes com.test.app" "$(unit) $(cat $S/held.txt)"
has "... said" "warning: still turned off, from an apply that was cut off: com.test.app" "$out"
has "... why the data stays" "isn't deleted (--purge), because apps are still turned off" "$out"
hasnt "... no --keep-nothing for that" "keep-nothing" "$out"
cutoff; PM_REFUSE=com.test.app UP=1 un --purge --keep-nothing
check "... which doesn't delete the list either" "0 stock yes com.test.app" "$(unit) $(cat $S/held.txt)"
UP=1 un --purge
check "... again, HMG-API already gone, pm fine now: the app on, the data gone" "0 stock no |" "$(unit) $(cat $T/pm.off)|"
# after a firmware update there's no engine: the uninstall starts them itself
update() { cutoff; rm -f $R/system/bin/hmgapid $R/system/bin/lpatch $R/system/lib/libhmgapi_hook.so $R/system/framework/hmgapi-hook.jar $R/system/bin/app_process.hmgapi-stock $R/system/lib/n.so
    { printf "$EH"; echo "new firmware"; } > $R/system/bin/app_process; echo "new a" > $R/system/lib/a.so; NEW=$(tree); }
update; UP=1 un --purge
check "a firmware update after the cut-off apply: the app on, the old journal keeps nothing back" "0 $NEW no |" "$rc $(tree) $(yn $D) $(cat $T/pm.off)|"
check "... the engine not asked" "" "$(cat $T/engine.calls)"
update; PM_REFUSE=com.test.app UP=1 un --purge
check "... pm refusing: the list kept" "0 yes com.test.app" "$rc $(yn $D) $(cat $S/held.txt)"

# ---- the engine says done but its record still names a file (another apply got in between)
fresh; UP=1 eng apply; WAS=$(tree)
printf '#!/bin/sh\necho "nothing to do"\n' > $T/bin/engine.idle; chmod +x $T/bin/engine.idle
mv $T/bin/engine $T/bin/engine.real; mv $T/bin/engine.idle $T/bin/engine; UP=1 un --purge; mv $T/bin/engine.real $T/bin/engine
check "files.json still names files after the restore: stopped, nothing removed" "1 $WAS yes" "$rc $(tree) $(yn $D)"

# ---- nothing unfinished: as before
fresh; UP=1 eng apply; UP=1 un --purge
check "a finished apply: stock, the data gone" "0 stock no" "$(unit)"
check "... no recover asked for" "restore --gear-unknown-ok" "$(cat $T/engine.calls)"
# ... a folder it opened that can't be closed again: said, and in install.log
nd() { fresh; mkdir -m 700 $R/system/lib/nd; printf '{"changes": [{"type": "add", "path": "/system/lib/nd/n.so", "src": "n"}]}\n' > $D/mods/m/patches.json; UP=1 eng apply; }
nd; export HMGAPI_TEST_FAIL="folder:/system/lib/nd"; UP=1 un; unset HMGAPI_TEST_FAIL
check "a folder the restore can't close again: uninstalled all the same" "0 stock yes" "$(unit)"
has "... which one" "note     /system/lib/nd: couldn't set all of the folder's mode, owner and label" "$out"
has "... said" "warning: a folder named above is empty, but doesn't have the mode, owner and label it was found with" "$out"
check "... both in install.log" "2" "$(grep -c -e "note     /system/lib/nd: " -e "warning: a folder named above" $D/install.log)"
nd; UP=1 un
hasnt "... one that closes: no word of it" "folder named above" "$out"
# ... uninstalled with the data kept, then again (the stick, say): no engine is there to ask
fresh; UP=1 eng apply; UP=1 un
check "a finished apply, no --purge: stock, the data kept" "0 stock yes" "$(unit)"
UP=1 un
check "... uninstalled again: fine, nothing new on /system" "0 stock yes" "$(unit)"
UP= un --purge
check "... and with --purge, Android down: the data gone" "0 stock no" "$(unit)"
check "... the engine not asked" "" "$(cat $T/engine.calls)"
# ... but hmgapid lost while a mod's setting is still changed: not taken for that, nothing deleted
fresh; printf '{"changes": [{"type": "prop", "key": "persist.sys.x", "value": "1"}]}\n' > $D/mods/m/patches.json
UP=1 eng apply; rm $R/system/bin/hmgapid; UP=1 un --purge
check "hmgapid lost, a setting still changed: stopped, its record kept" "1 yes 1" "$rc $(yn $D) $(grep -c '"prop/persist.sys.x"' $S/files.json)"
fresh; UP= un
check "no apply ever, Android down: stock" "0 stock yes" "$(unit)"

# ---- half-written copies a cut-off install or uninstall left on /system: gone, and only those
fresh; Y=$R/system
for f in bin/hmgapid bin/lpatch lib/libhmgapi_hook.so framework/hmgapi-hook.jar bin/app_process bin/app_process.real \
    bin/app_process.hmgapi-stock etc/install-recovery.sh etc/qb_runtime.sh; do echo half > $Y/$f.hmgapi-new; done
for f in install-recovery.sh qb_runtime.sh; do for x in body nl check; do echo half > $Y/etc/$f.hmgapi-new.$x; done; done
for d in bin lib framework etc; do : > $Y/$d/.hmgapi-write-test-12; done
echo other > $Y/lib/other.so.hmgapi-new; echo other > $Y/etc/other.body
UP=1 un --purge
check "half-written copies on /system: uninstalled, the data gone" "0 no" "$rc $(yn $D)"
check "... none left, other files stay" "$( (echo "$STOCK"; echo "$(echo other | md5sum | cut -c1-32) ./etc/other.body"; echo "$(echo other | md5sum | cut -c1-32) ./lib/other.so.hmgapi-new") | LC_ALL=C sort -k2)" "$(tree)"
exit $fail
