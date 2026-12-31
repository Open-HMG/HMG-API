#!/bin/sh
# Off-car test of the engine on Android's own settings (the "setting" change) through stand-ins that
# behave as Android 4.4's commands: `settings` has only get and put, and with Android down it prints
# its error on stderr and still exits 0; `content delete` unsets one. Needs a JDK and python3.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root; D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
rec() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1]))["settings"]; print(eval(sys.argv[2]))' $D/state/files.json "$1"; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
        HMGAPI_SETTINGS=$T/settings HMGAPI_CONTENT=$T/content java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }
mod() { mkdir -p $D/mods/$1; printf '{"id": "%s", "version": "1.0.0"}\n' $1 > $D/mods/$1/mod.json; printf '{"changes": [%s]}\n' "$2" > $D/mods/$1/patches.json; }
val() { cat "$T/db/$1" 2>/dev/null || echo unset; }   # one file per setting: <namespace>.<key>
up() { rm -f $T/down; }
down() { : > $T/down; }

mkdir -p $T/db $D/mods $D/settings $R/system/etc
printf 'ro.build.product=CVEV.USA.0000.V015\n' > $R/system/build.prop
cat > $T/settings <<EOF
#!/bin/sh
echo "\$*" >> $T/calls
if [ -f $T/down ]; then echo "Error while accessing settings provider" >&2; echo "java.lang.NullPointerException" >&2; exit 0; fi
echo "WARNING: linker: something harmless" >&2
case \$1 in
    get) cat "$T/db/\$2.\$3" 2>/dev/null || echo null ;;
    put) echo "\$4" > "$T/db/\$2.\$3" ;;
    *) echo "Invalid command: \$1" >&2; echo "usage: ..." >&2 ;;
esac
EOF
cat > $T/content <<EOF
#!/bin/sh
echo "content \$*" >> $T/calls
[ -f $T/down ] && { echo "Error while accessing provider:settings" >&2; exit 0; }
[ "\$1 \$2 \$4" = "delete --uri --where" ] || exit 0
k=\${5#name=\'}; [ -f $T/stuck ] || rm -f "$T/db/\${3#content://settings/}.\${k%\'}"
EOF
chmod +x $T/settings $T/content

# ---- Android up: read, set, put back; one that was unset is unset again
echo 0 > $T/db/global.a
mod m '{"type": "setting", "namespace": "global", "key": "a", "value": "1"}, {"type": "setting", "namespace": "secure", "key": "b", "value": "x y"}'
eng apply
check "applied" "0|1|x y" "$rc|$(val global.a)|$(val secure.b)"
check "... the stock values recorded, no error text of the command's in them" "('0', None)" "$(rec '(s["global/a"]["stock"], s["secure/b"]["stock"])')"
eng restore
check "restored: the old value, and unset again (4.4's settings has no delete)" "0|0|unset" "$rc|$(val global.a)|$(val secure.b)"
hasnt "... with nothing to warn of" "WARNING: setting" "$out"
eng apply; : > $T/stuck; eng restore; rm $T/stuck
has "one that can't be unset: said" "WARNING: setting secure/b wasn't set before, and couldn't be unset: it's still x y" "$out"
rm $T/db/secure.b

# ---- Android down: nothing written blind, no error text taken for a stock value; the rest goes on
mod n '{"type": "prop", "key": "persist.n", "value": "1"}, {"type": "setting", "namespace": "secure", "key": "l", "add": ["p", "q"]}'
echo s > $T/db/secure.l
down; : > $T/calls
eng apply
check "Android down: the apply goes on without them" 0 $rc
has "... said" "WARNING: setting global/a isn't changed: Android's settings can't be read (Android isn't up?). Apply again once Android is up" "$out"
has "... a list setting too" "WARNING: setting secure/l isn't changed" "$out"
check "... the other changes are in" "prop/persist.n=1" "$(cat $R/settings.txt)"
check "... nothing recorded for them" "['prop/persist.n']" "$(rec 'sorted(s)')"
check "... nothing written" "" "$(grep '^put\|^content' $T/calls || true)"
eng apply
check "... again: nothing to do but them" "0|['prop/persist.n']" "$rc|$(rec 'sorted(s)')"
up; eng apply
check "Android up: the next apply sets them" "0|1|s:p:q" "$rc|$(val global.a)|$(val secure.l)"
check "... with their stock values" "('0', 's')" "$(rec '(s["global/a"]["stock"], s["secure/l"]["stock"])')"
down; eng restore
check "restore with Android down (an uninstall with no screen): goes on" 0 $rc
has "... saying which stay, and their stock value" "WARNING: setting global/a stays 1 for now, not its stock value (0)" "$out"
check "... the rest is back" "" "$(cat $R/settings.txt)"
check "... their records kept" "['global/a', 'secure/b', 'secure/l']" "$(rec 'sorted(s)')"
up; eng restore
check "... the next restore with Android up puts them back" "0|0|unset|s|[]" "$rc|$(val global.a)|$(val secure.b)|$(val secure.l)|$(rec 'sorted(s)')"

# ---- an apply cut off after its settings: recover runs at boot, before Android is up
rm -r $D/mods/n
export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT
check "cut off after the settings" "137|1" "$rc|$(val global.a)"
down; eng recover
check "recover with Android down" 0 $rc
has "... doesn't say it's back" "setting global/a goes back to 0 once Android is up" "$out"
hasnt "... (the boot step restarts the unit on that)" "rolled back setting" "$out"
eng apply
check "an apply before that: that setting waits, its value isn't taken for stock" "0|[]" "$rc|$(rec 'sorted(s)')"
export HMGAPI_PROPS=sys.boot_completed=1
eng release-held
check "boot complete, provider still down: ask boot.sh to retry and keep pending settings" "1|yes" "$rc|$([ -s $D/state/settings-pending.json ] && echo yes || echo no)"
up; eng release-held; unset HMGAPI_PROPS
check "the boot step once Android is up (release-held): back" "0|0|unset" "$rc|$(val global.a)|$(val secure.b)"
check "... done once" no "$([ -e $D/state/settings-pending.json ] && echo yes || echo no)"
export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT
down; eng recover; up; eng apply
check "with no boot step in between, the next apply puts them back first" "0|1|('0', None)" "$rc|$(val global.a)|$(rec '(s["global/a"]["stock"], s["secure/b"]["stock"])')"

# ---- what they restart: at boot, or before an apply that's refused, another service than adbd only in P
eng restore; rm -f $R/actions.log
printf '#!/bin/sh\n[ "$*" = "vehicle gear.park" ] && cat "%s/gear.out"\nexit 0\n' "$T" > $T/hmgapid; chmod +x $T/hmgapid
export HMGAPI_HMGAPID=$T/hmgapid
ran() { grep '^live/\|^restart ' $R/actions.log 2>/dev/null | tr '\n' '|'; }
mod m '{"type": "setting", "namespace": "global", "key": "a", "value": "1", "restart": ["adbd", "media"]}, {"type": "prop", "key": "persist.m", "value": "1", "restart": "media", "mirror": "sys.m"}'
cutoff() { echo "gear.park 1" > $T/gear.out; export HMGAPI_TEST_CUT=settings; eng apply; unset HMGAPI_TEST_CUT; rm -f $R/actions.log; echo "gear.park $1" > $T/gear.out; }
cutoff 0; down; eng recover
check "recover out of P: the prop is back, its service not restarted" "0||live/sys.m=|" "$rc|$(grep persist.m $R/settings.txt || true)|$(ran)"
has "... said" "[media] not restarted: the car doesn't read as in P" "$out"
rm -f $R/actions.log; up; eng apply
check "an apply refused out of P: the waiting setting is back, only adbd restarted" "75|0|restart adbd|" "$rc|$(val global.a)|$(ran)"
cutoff 1; eng recover
check "recover in P: restarted" "0|0|live/sys.m=|restart adbd|restart media|" "$rc|$(val global.a)|$(ran)"
unset HMGAPI_HMGAPID

# ---- a list of waiting settings that can't be used, or be written, stops nothing
echo '{"global/a": "x"}' > $D/state/settings-pending.json
eng restore; check "a waiting entry that isn't one: dropped, the restore goes on" "0|no" "$rc|$([ -e $D/state/settings-pending.json ] && echo yes || echo no)"
printf '{"global/a": {"value": "7"}, "global/z": {"value": "8"}}' > $D/state/settings-pending.json
mv $T/settings $T/settings.off
printf '#!/bin/sh\n[ "$3" = z ] && exit 0\nexec sh %s "$@"\n' $T/settings.off > $T/settings; chmod +x $T/settings
export HMGAPI_TEST_FAIL="pending:settings-pending.json"; eng restore; unset HMGAPI_TEST_FAIL
check "it can't be written: the restore goes on" "0|7" "$rc|$(val global.a)"
has "... said" "WARNING: the settings in state/settings-pending.json aren't all back yet" "$out"
mv $T/settings.off $T/settings
eng restore; check "... and the rest is back the next time" "0|8|no" "$rc|$(val global.z)|$([ -e $D/state/settings-pending.json ] && echo yes || echo no)"
exit $fail
