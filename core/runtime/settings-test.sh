#!/bin/sh
# Off-car test of the settings schema (hmgapi.engine.Settings, docs/settings.md), the setting
# command (SettingCommand), HMG-API's own list (CoreSettings) and the old-format upgrade.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); T=$(mktemp -d); trap 'rm -rf "$T" "$CP"' EXIT
sh tools/engine-classes.sh "$CP" 2>/dev/null
R=$T/root
D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }
js() { python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True))" "$1"; }

# --- the schema: a good file, then each rule broken once
sch() {   # sch <dir> <settings.json> [mod.json extra]
    rm -rf "$T/$1"; mkdir -p "$T/$1"
    printf '{"id": "%s", "version": "1.0.0"%s}\n' "$1" "$3" > "$T/$1/mod.json"
    printf '%s\n' "$2" > "$T/$1/settings.json"
    eng settings-check "$T/$1"
}
ok='{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "global", "applies": "live", "ui": true}'
sch good "{\"schema\": 2, \"settings\": [$ok]}"
check "schema 2, every field: passes" 0 $rc
has "... says so" "schema 2, 1 setting, ok" "$out"
bad() {   # bad <name> <setting> <what the check says> [mod.json extra]
    sch "$1" "{\"schema\": 2, \"settings\": [$2]}" "$4"
    check "$1: refused" 1 $rc
    has "$1: says why" "$3" "$out"
}
bad no-scope '{"key": "a", "type": "toggle", "title": "A", "default": false, "applies": "live", "ui": true}' '"scope" is missing'
bad no-applies '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "global", "ui": true}' '"applies" is missing'
bad no-ui '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "global", "applies": "live"}' '"ui" is missing'
bad no-default '{"key": "a", "type": "toggle", "title": "A", "scope": "global", "applies": "live", "ui": true}' '"default" is missing (every profile starts with it; Guest goes back to it)'
bad no-title '{"key": "a", "type": "toggle", "default": false, "scope": "global", "applies": "live", "ui": true}' '"title" is missing'
bad bad-key '{"key": "Big-Key", "type": "toggle", "title": "A", "default": false, "scope": "global", "applies": "live", "ui": true}' 'a key is a-z, 0-9 and _'
bad bad-type '{"key": "a", "type": "int", "title": "A", "default": 1, "scope": "global", "applies": "live", "ui": true}' '"type" is "int"'
bad bad-applies '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "global", "applies": "rebuild", "ui": true}' '"applies" is "rebuild"'
bad bad-default '{"key": "a", "type": "number", "title": "A", "default": 50, "max": 10, "scope": "global", "applies": "live", "ui": true}' 'the default is over 10'
bad bad-choice '{"key": "a", "type": "choice", "title": "A", "default": "x", "scope": "global", "applies": "live", "ui": true, "options": [{"value": "y"}]}' 'the default must be one of y'
bad no-options '{"key": "a", "type": "choice", "title": "A", "default": "x", "scope": "global", "applies": "live", "ui": true}' 'a choice needs "options"'
bad list-in-app '{"key": "a", "type": "list", "title": "A", "default": [], "scope": "global", "applies": "live", "ui": true}' "a list can't be shown in the app"
bad private-in-app '{"key": "a", "type": "text", "title": "A", "default": "", "private": true, "scope": "global", "applies": "live", "ui": true}' 'a private setting is command only'
bad profile-restart '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "profile", "applies": "restart", "ui": true}' 'a per-profile setting is "live"'
bad profile-private '{"key": "a", "type": "text", "default": "", "private": true, "scope": "profile", "applies": "live", "ui": false}' "can't be both private and per profile"
bad when-live '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "global", "applies": "live", "ui": true}' \
    '"applies" is live, but mod.json: "when": "settings.a"' ', "input": {"bindings": [{"key": "KEYCODE_X", "press": "long", "action": "x", "when": "settings.a"}]}'
bad when-profile '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "profile", "applies": "live", "ui": true}' \
    'a per-profile setting; a "when" changes files at Apply' ', "input": {"bindings": [{"key": "KEYCODE_X", "press": "long", "action": "x", "when": "!settings.a"}]}'
sch twice "{\"schema\": 2, \"settings\": [$ok, $ok]}"
has "a key twice: refused" '"a" is there twice' "$out"
sch future '{"schema": 3, "settings": []}'
has "a schema this HMG-API doesn't read: refused" '"schema" is 3; this HMG-API reads 1 and 2' "$out"

# --- schema 1: read as far as it can be, and upgraded
mkdir -p "$T/old"
printf '{"id": "old", "version": "1.0.0", "input": {"bindings": [{"key": "KEYCODE_X", "press": "long", "action": "x", "when": "settings.pick=b"}]}}\n' > "$T/old/mod.json"
cat > "$T/old/settings.json" <<'EOF'
{"version": 1, "settings": [
  {"key": "tbt", "type": "toggle", "default": true, "title": "TBT", "apply": "rebuild"},
  {"key": "menu", "type": "toggle", "default": true, "title": "Menu", "apply": "restart"},
  {"key": "every", "type": "int", "default": 60, "title": "Every"},
  {"key": "pick", "type": "choice", "title": "Pick", "default": "a", "apply": "live", "options": [{"value": "a"}, {"value": "b"}]},
  {"key": "token", "type": "text", "private": true},
  {"key": "seat", "type": "text", "default": "low", "scope": "profile"},
  {"key": "taken", "type": "boolean", "default": false, "private": true},
  {"key": "shade", "type": "colour", "default": "red", "title": "Shade"}
]}
EOF
eng settings-check "$T/old"
check "schema 1: installs (check passes)" 0 $rc
has "... with a note" "settings.json is schema 1; it installs, with" "$out"
eng settings-upgrade "$T/old"
check "upgrade without --write: shows, writes nothing" 1 $rc
has "... the old apply word: rebuild is apply" "tbt: applies apply (from \"apply\": \"rebuild\")" "$out"
has "... restart stays" "menu: applies restart (from \"apply\": \"restart\")" "$out"
has "... int is number" 'every: type number (it said "int")' "$out"
has "... boolean is toggle" 'taken: type toggle (it said "boolean")' "$out"
has "... a type it doesn't know: text, as the app drew it" 'shade: type text (it said "colour")' "$out"
has "... live, but a when uses it: apply" 'pick: applies apply (it said "apply": "live", but mod.json: "when": "settings.pick=b" uses it)' "$out"
has "... none and no when: live, as a guess" "every: applies live (guessed" "$out"
has "... private: command only" "token: ui false (it's private)" "$out"
has "... no default: says what it puts" 'token: no default (schema 2 needs one; upgrade puts "")' "$out"
hasnt "... a scope it had: kept" "seat: scope global" "$out"
check "... file unchanged" 1 "$(grep -c '"version": 1' "$T/old/settings.json")"
eng settings-upgrade "$T/old" --write
check "upgrade --write" 0 $rc
check "... schema 2 now" 2 "$(python3 -c "import json; print(json.load(open('$T/old/settings.json'))['schema'])")"
check "... the old file kept" yes "$([ -f "$T/old/settings.json.v1" ] && echo yes)"
check "... what it wrote" '{"applies": "apply", "default": true, "key": "tbt", "scope": "global", "title": "TBT", "type": "toggle", "ui": true}|{"applies": "live", "default": "", "key": "token", "private": true, "scope": "global", "type": "text", "ui": false}|{"applies": "live", "default": "low", "key": "seat", "scope": "profile", "title": "seat", "type": "text", "ui": true}' \
    "$(python3 -c "import json; s=json.load(open('$T/old/settings.json'))['settings']; print('|'.join(json.dumps(x, sort_keys=True) for x in (s[0], s[4], s[5])))")"
eng settings-check "$T/old"
check "... and it passes the schema 2 check" "0" "$rc"
eng settings-upgrade "$T/old"
has "upgrade again: nothing to do" "schema 2 already: nothing to do" "$out"
mkdir -p "$T/soft"; printf '{"id": "soft", "version": "1.0.0"}\n' > "$T/soft/mod.json"
printf '{"settings": [{"key": "c", "type": "choice", "default": "x"}, {"key": "n", "type": "number", "default": "5"}]}\n' > "$T/soft/settings.json"
eng settings-check "$T/soft"
check "schema 1, a choice with no options and a text default for a number: still installs" 0 $rc
eng settings-upgrade "$T/soft" --write
check "... but upgrade won't write a schema 2 that fails" 1 $rc
has "... says what to fix" 'problem in schema 2: settings.json: "n": the default must be a whole number' "$out"
check "... file left as it was" no "$([ -f "$T/soft/settings.json.v1" ] && echo yes || echo no)"
# schema 1 files 1.x took (AwsomeFox, #591): read, with notes; schema 2 still refuses each
mkdir -p "$T/lenient"; printf '{"id": "lenient", "version": "1.0.0"}\n' > "$T/lenient/mod.json"
printf '%s\n' '{"settings": [{"key": "ids", "type": "list", "default": []},
  {"key": "cfg", "type": "object", "default": {}}, {"key": "raw", "type": "json", "default": null},
  {"key": "mode", "type": "choice", "default": "a", "options": ["a", "b"]},
  {"key": "pick", "type": "choice", "default": "x", "options": [{"value": "x"}, {"title": "no value"}]},
  {"key": "who", "type": "text", "default": "", "scope": "driver"}]}' > "$T/lenient/settings.json"
eng settings-check "$T/lenient"
check "schema 1, list/object/json shown, plain options, an option with no value, an unknown scope: installs" 0 $rc
eng settings-upgrade "$T/lenient"
has "... a list is the command's only" 'ids: ui false (a list can' "$out"
has "... an object too" 'cfg: ui false (a object can' "$out"
has "... a plain option is a value" 'mode: option "a" as {"value": "a"}' "$out"
has "... an option with no value left out" 'pick: an option with no "value" left out' "$out"
has "... an unknown scope reads as global" 'who: scope global (it said "driver"' "$out"
eng settings-upgrade "$T/lenient" --write
check "... and upgrades to a schema 2 that passes" 0 $rc
check "... with what it read" "False False [{'value': 'a', 'title': 'a'}, {'value': 'b', 'title': 'b'}] [{'value': 'x'}] global" "$(python3 -c "
import json; d={s['key']: s for s in json.load(open('$T/lenient/settings.json'))['settings']}
print(d['ids']['ui'], d['raw']['ui'], d['mode']['options'], d['pick']['options'], d['who']['scope'])")"
bad string-option '{"key": "a", "type": "choice", "title": "A", "default": "x", "scope": "global", "applies": "live", "ui": true, "options": ["x"]}' 'each option needs a "value"'
bad bad-scope2 '{"key": "a", "type": "toggle", "title": "A", "default": false, "scope": "driver", "applies": "live", "ui": true}' '"scope" is "driver" (global or profile)'
for m in mods/examples/*/; do
    [ -f "$m/settings.json" ] || continue
    eng settings-check "$m"
    check "$(basename "$m"): schema 2 and passes" "0 yes" "$rc $(case $out in (*"schema 2"*) echo yes ;; esac)"
done

# --- the command, on an installed mod
mkdir -p "$D/mods/m" "$D/settings"
printf '{"id": "m", "version": "1.0.0"}\n' > "$D/mods/m/mod.json"
cat > "$D/mods/m/settings.json" <<'EOF'
{"schema": 2, "settings": [
  {"key": "on", "type": "toggle", "title": "On", "default": false, "scope": "global", "applies": "live", "ui": true},
  {"key": "n", "type": "number", "title": "N", "default": 5, "min": 1, "max": 9, "scope": "global", "applies": "restart", "ui": true},
  {"key": "seat", "type": "choice", "title": "Seat", "default": "low", "scope": "profile", "applies": "live", "ui": true,
   "options": [{"value": "low"}, {"value": "high"}]},
  {"key": "srv", "type": "text", "default": "", "pattern": "[a-z.]*", "scope": "global", "applies": "apply", "ui": false},
  {"key": "ids", "type": "list", "default": [], "scope": "global", "applies": "live", "ui": false}
]}
EOF
eng setting list m
check "list" 0 $rc
has "... value, default, scope, applies, where" "n = 5    [default 5, global, restart, app]  N" "$out"
has "... command only" "srv =     [default , global, apply, command only]" "$out"
has "... the profile not known" "the car hasn't said which profile yet, so defaults" "$out"
eng setting set m on yes
check "set a toggle" 0 $rc
has "... says when" "m on = on; takes effect now" "$out"
hasnt "... no publish chatter" "state published" "$out"
check "... saved in the mod's global file" '{"on": true}' "$(js "$D/settings/m.json")"
check "... running apps told" true "$(python3 -c "import json; print(str(json.load(open('$D/public/state.json'))['mods']['m']['settings']['on']).lower())")"
eng setting set m n 12; check "a number over max: refused" 2 $rc; has "... why" "n is over 9" "$out"
eng setting set m n x; check "not a number: refused" 2 $rc
eng setting set m n 7; has "a restart setting: says so" "takes effect after Apply changes and a restart" "$out"
eng setting set m srv 'Bad!'; check "text against its pattern: refused" 2 $rc
eng setting set m srv a.b; has "an apply setting: says so" "takes effect after Apply changes (hmgapid engine apply)" "$out"
eng setting set m ids '["x", "y"]'; check "a list" 0 $rc; has "... shown on one line" 'm ids = ["x", "y"]' "$out"
eng setting set m ids '{"x": 1}'; check "an object for a list: refused" 2 $rc
eng setting set m seat high; check "per profile, profile not known: refused" 1 $rc
has "... why" "the car hasn't said which profile it's on yet" "$out"
eng profile 2
eng setting set m seat high; check "per profile, Profile 2" 0 $rc; has "... for whom" "m seat = high (for Profile 2)" "$out"
check "... in Profile 2's file" '{"seat": "high"}' "$(js "$D/settings/profile/2/m.json")"
eng setting set m seat mid; check "not an option: refused" 2 $rc
eng setting get m seat; check "get: the current profile's" high "$out"
eng profile 1
eng setting get m seat; check "Profile 1: the default" low "$out"
eng profile 0
eng setting get m seat; check "Guest: the default" low "$out"
eng setting reset m n; check "reset" 0 $rc
check "... the owner's value gone" '{"ids": ["x", "y"], "on": true, "srv": "a.b"}' "$(js "$D/settings/m.json")"
eng setting get m n; check "... back to the default" 5 "$out"
eng setting get m nope; check "an unknown key" 1 $rc
eng setting get nomod x; check "an unknown mod" 1 $rc; has "... says so" "no mod nomod installed" "$out"
eng setting list m --json
check "list --json: the schema with values (Guest: the default)" "2 True low 0" "$(printf '%s' "$out" | python3 -c "import json,sys; d=json.load(sys.stdin); s={x['key']: x for x in d['settings']}; print(d['schema'], s['on']['value'], s['seat']['value'], d['profile'])")"
eng setting frob; check "usage" 2 $rc

# --- HMG-API's own
eng setting set hmgapi startup_notice on
check "an allow switch: the file hmgapid allow keeps" yes "$([ -f "$D/settings/allow/startup_notice" ] && echo yes)"
eng setting get hmgapi startup_notice; check "... read back" on "$out"
mkdir -p "$R/system/etc/permissions"; rm -f "$R/system/etc/permissions/android.hardware.wifi.xml"
eng setting set hmgapi home_wifi on
has "home Wi-Fi on without the car's Wi-Fi client: apply and restart, said" "isn't on yet: apply the changes (hmgapid engine apply), then restart the head unit" "$out"
eng setting set hmgapi home_wifi off
: > "$R/system/etc/permissions/android.hardware.wifi.xml"
eng setting set hmgapi home_wifi on
has "... with it (the base state): takes effect now" "takes effect now" "$out"
hasnt "... no restart" "restart" "$out"
has "... its keeper in the published state" "hmgapi wifi " "$(cat "$D/state/services.txt")"
eng setting set hmgapi home_wifi off
hasnt "... off: gone from it" "hmgapi wifi " "$(cat "$D/state/services.txt")"
rm -f "$R/system/etc/permissions/android.hardware.wifi.xml"
eng setting set hmgapi park_rule 5; check "park rule under 10 s: refused" 2 $rc
eng setting set hmgapi park_rule 300; check "park rule: settings/park_rule" 300 "$(cat "$D/settings/park_rule")"
eng setting set hmgapi overrides.allow_network '["m"]'
check "an override: in hmgapi.json" '{"overrides": {"allow_network": ["m"]}}' "$(js "$D/settings/hmgapi.json")"
eng setting reset hmgapi overrides.allow_network
check "... reset" '{"overrides": {}}' "$(js "$D/settings/hmgapi.json")"
printf '{"updates": true}' > "$D/settings/hmgapi.json"
eng setting get hmgapi ota_updates; check "ota_updates: on through hmgapi.json updates" on "$out"
eng setting set hmgapi ota_updates off
check "... off clears that too" '{}|off' "$(js "$D/settings/hmgapi.json")|$(eng setting get hmgapi ota_updates; echo "$out")"
printf '{"base": false}' > "$D/settings/hmgapi.json"
eng setting get hmgapi no_base_state; check "no_base_state: on through hmgapi.json base false" on "$out"
eng setting set hmgapi no_base_state off
check "... off clears that too" '{}|off' "$(js "$D/settings/hmgapi.json")|$(eng setting get hmgapi no_base_state; echo "$out")"
eng setting set hmgapi safe on
check "safe mode: the file engine safe keeps" yes "$([ -f "$D/SAFE" ] && echo yes)"
check "... apps hear it" True "$(python3 -c "import json; print(json.load(open('$D/public/state.json')).get('safe'))")"
has "... a restart for the hooks" "takes effect after Apply changes and a restart" "$out"
eng setting set hmgapi safe off
check "... off" "no off" "$([ -f "$D/SAFE" ] && echo yes || echo no) $(eng setting get hmgapi safe; echo "$out")"
eng setting set hmgapi nope on; check "an unknown key of HMG-API's" 1 $rc

# --- every switch the app and hmgapid have is on HMG-API's list
eng setting list hmgapi --json
printf '%s' "$out" > "$T/core.json"
for n in $(sed -n '/^static int op_allow/,/^}/p' core/hmgapid/hmgapid.c | grep -o '!seq(argv\[1\], "[a-z0-9_]*")' | sed 's/.*"\([a-z0-9_]*\)".*/\1/' | sort -u) \
         $(grep -ho 'allowSwitch(a, [a-z]*, "[a-z_]*"\|"[a-z_]*", \(true\|false\), [a-z(]' core/app/java/hmgapi/app/*.java | sed 's/.*"\([a-z_]*\)".*/\1/' | sort -u); do
    check "on the list: $n (allow:$n)" yes "$(python3 -c "import json,sys; d=json.load(open('$T/core.json')); print('yes' if any(s['key']=='$n' for s in d['settings']) else 'no')")"
done
check "every one global" yes "$(python3 -c "import json; d=json.load(open('$T/core.json')); print('yes' if all(s['scope']=='global' for s in d['settings']) else 'no')")"
# wifi_ap2: its value follows the unit's default (state/ap2.default, the engine's), then the owner's switch
mkdir -p "$D/state" "$D/settings/allow"; rm -f "$D/settings/allow/wifi_ap2" "$D/settings/allow/no_wifi_ap2"
mkdir -p "$D/wifi" "$R/proc/sys/kernel/random"; echo boot-s1 > "$R/proc/sys/kernel/random/boot_id"; echo on > "$D/state/ap2.default"
eng setting get hmgapi wifi_ap2; check "wifi_ap2: default on (tcc803x), no home Wi-Fi joined yet: off" off "$out"
echo no > "$D/wifi/joined"; eng setting get hmgapi wifi_ap2; check "... the keeper says not yet: off" off "$out"
echo boot-s1 > "$D/wifi/joined"; eng setting get hmgapi wifi_ap2; check "... joined for the first time in this boot: off until the restart" off "$out"
: > "$D/settings/allow/wifi_ap2"; echo no > "$D/wifi/joined"; eng setting get hmgapi wifi_ap2; check "... the owner's own switch doesn't wait" on "$out"
rm -f "$D/settings/allow/wifi_ap2"; echo boot-s0 > "$D/wifi/joined"
eng setting get hmgapi wifi_ap2; check "... joined in an earlier boot, no switch: on" on "$out"
eng setting set hmgapi wifi_ap2 off; check "... off: the off file" "yes no" "$([ -f "$D/settings/allow/no_wifi_ap2" ] && echo yes || echo no) $([ -f "$D/settings/allow/wifi_ap2" ] && echo yes || echo no)"
eng setting get hmgapi wifi_ap2; check "... reads off" off "$out"
echo off > "$D/state/ap2.default"; rm -f "$D/settings/allow/no_wifi_ap2"; eng setting get hmgapi wifi_ap2; check "default off (other head units): off" off "$out"
eng setting set hmgapi wifi_ap2 on; has "... on: with the warning" "not yet tested on this head unit type" "$out"
check "... the engine wrote this unit's default again (the test unit has no Wi-Fi chip: none)" none "$(cat "$D/state/ap2.default")"
echo off > "$D/state/ap2.default"; eng setting get hmgapi wifi_ap2; check "... on (the default off, the on switch)" on "$out"
echo none > "$D/state/ap2.default"; eng setting get hmgapi wifi_ap2; check "no Wi-Fi: off, even with the on switch" off "$out"
eng setting set hmgapi wifi_ap2 on; check "... on refused" yes "$([ $rc != 0 ] && echo yes || echo no)"
rm -f "$D/state/ap2.default" "$D/settings/allow/wifi_ap2" "$D/settings/allow/no_wifi_ap2"
# the engine's default from the platform, as mods' "system": {"platform"} reads it (ro.board.platform), with a Wi-Fi chip
R0=$R D0=$D
for c in "tcc803x sdio on" "tcc897x sdio off" "- sdio off" "tcc803x - none"; do
    set -- $c; R=$T/plat-$1-$2; D=$R/data/hmgapi; mkdir -p "$D/settings" "$R/system"
    [ "$1" = - ] && : > "$R/props.txt" || printf 'ro.board.platform=%s\n' "$1" > "$R/props.txt"
    [ "$2" = sdio ] && mkdir -p "$R/sys/bus/sdio/devices/mmc1:0001:1"
    eng setting set hmgapi wifi_ap2 off
    check "the engine's ap2 default: platform $1, Wi-Fi chip $2: $3" "$3" "$(cat "$D/state/ap2.default" 2>/dev/null || echo missing)"
done
R=$R0 D=$D0
check "docs/settings.md's table is current" 0 "$(python3 tools/settings-doc.py --check >/dev/null 2>&1; echo $?)"

# --- install: a broken schema 2 package refused, a schema 1 one installed with a note
mkdir -p "$T/pk1" "$T/pk2"
printf '{"id": "pk1", "version": "1.0.0"}\n' > "$T/pk1/mod.json"
printf '{"settings": [{"key": "k", "type": "text", "default": ""}]}\n' > "$T/pk1/settings.json"
printf '{"id": "pk2", "version": "1.0.0"}\n' > "$T/pk2/mod.json"
printf '{"schema": 2, "settings": [{"key": "k", "type": "text", "default": ""}]}\n' > "$T/pk2/settings.json"
eng install "$T/pk2"
has "install: schema 2 without its fields refused" 'settings.json: "k": "scope" is missing' "$out"
eng install "$T/pk1"
has "install: schema 1 noted" "settings.json is the old format (schema 1)" "$out"
exit $fail
