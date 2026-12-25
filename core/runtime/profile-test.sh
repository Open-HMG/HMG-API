#!/bin/sh
# Off-car test of per-profile settings (hmgapi.engine.Profiles): a mod's "scope": "profile"
# settings follow the car's driver profile (Guest, Profile 1, Profile 2), Guest follows the
# car's own log-off and copy-to-Profile-1, and a package that misuses them is refused.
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
q() { python3 -c "import json,sys; d=json.load(open('$D/public/state.json')); print(eval(sys.argv[1]))" "$1"; }
js() { python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True))" "$1"; }
set_() { printf '%s' "$2" > "$D/settings/.$1.json.in"; eng settings-store "$1"; }   # what hmgapid setting-set does
mkdir -p "$D/settings" "$D/mods/prof" "$D/mods/plain"
printf '{"id": "prof", "version": "1.0.0", "live": true}\n' > "$D/mods/prof/mod.json"
printf '{"id": "plain", "version": "1.0.0"}\n' > "$D/mods/plain/mod.json"
printf '%s\n' '{"settings": [{"key": "colour", "type": "text", "default": "green"},
  {"key": "seat", "type": "choice", "default": "low", "scope": "profile"},
  {"key": "music", "type": "toggle", "default": false, "scope": "profile"}]}' > "$D/mods/prof/settings.json"
printf '{"settings": [{"key": "x", "type": "text", "default": "1"}]}\n' > "$D/mods/plain/settings.json"

# --- before the car has said which profile
eng publish-state; check "publish" 0 $rc
check "profile not known yet" -1 "$(q "d['profile']")"
check "profile-mods.txt: only the mod with profile settings" prof "$(cat "$D/state/profile-mods.txt")"
check "its values for now (none of the owner's yet)" '{}' "$(js "$D/state/settings/prof.json")"
set_ prof '{"colour": "blue", "seat": "high"}'; check "store a profile setting, profile unknown: refused" 1 $rc
has "... says why" "not saved: seat is kept per driver profile, and the car hasn't said which profile it's on yet" "$out"
check "... nothing saved" no "$([ -e "$D/settings/prof.json" ] && echo yes || echo no)"
check "... the .in file is gone" no "$([ -e "$D/settings/.prof.json.in" ] && echo yes || echo no)"
set_ prof '{"colour": "blue", "seat": "low", "music": false}'; check "store a global one (profile ones at their defaults): saved" 0 $rc
has "... says saved" "saved (live settings change now" "$out"
check "... only the global key in the global file" '{"colour": "blue"}' "$(js "$D/settings/prof.json")"
check "... no profile file" no "$([ -e "$D/settings/profile" ] && echo yes || echo no)"
check "... apps see the defaults for the profile ones" "low blue" "$(q "d['mods']['prof']['settings']['seat']+' '+d['mods']['prof']['settings']['colour']")"

# --- Profile 1
eng profile 1; check "profile 1" 0 $rc
has "... logged" "profile: now Profile 1 (was unknown)" "$out"
check "... state/profile" 1 "$(cat "$D/state/profile")"
check "... apps hear it" 1 "$(q "d['profile']")"
check "... the default until Profile 1 has its own" low "$(q "d['mods']['prof']['settings']['seat']")"
set_ prof '{"colour": "red", "seat": "mid", "music": true}'
has "store in Profile 1: says how many for the profile" "saved (2 for Profile 1)" "$out"
check "... global keys in the global file" '{"colour": "red"}' "$(js "$D/settings/prof.json")"
check "... profile keys in Profile 1's file" '{"music": true, "seat": "mid"}' "$(js "$D/settings/profile/1/prof.json")"
check "... what hmgapid setting-get gives" '{"colour": "red", "music": true, "seat": "mid"}' "$(js "$D/state/settings/prof.json")"
check "... apps see Profile 1's" "mid True red" "$(q "d['mods']['prof']['settings']['seat']+' '+str(d['mods']['prof']['settings']['music'])+' '+d['mods']['prof']['settings']['colour']")"
check "profile files root-only" "-rw-------" "$(chmod 600 "$D/settings/profile/1/prof.json"; ls -l "$D/settings/profile/1/prof.json" | cut -c1-10)"

# --- Profile 2: its own, from the defaults; global follows along
eng profile 2
check "Profile 2: the defaults, not Profile 1's" "low False red" "$(q "d['mods']['prof']['settings']['seat']+' '+str(d['mods']['prof']['settings']['music'])+' '+d['mods']['prof']['settings']['colour']")"
set_ prof '{"colour": "red", "seat": "high", "music": false}'
eng profile 1
check "back to Profile 1: its values again" "mid True" "$(q "d['mods']['prof']['settings']['seat']+' '+str(d['mods']['prof']['settings']['music'])")"
eng profile 1
has "the same profile again: nothing changes" "profile: still Profile 1" "$out"
# a switch writes the new profile's values before state/profile: a save that read the old profile
# then sees the new values, and its check refuses it (the other order let the new profile take the
# old values). Shown by the values failing to be written: the profile doesn't move either
if [ "$(id -u)" != 0 ]; then
    chmod 555 "$D/state/settings"
    eng profile 2
    chmod 755 "$D/state/settings"
    check "values not written: the switch fails" yes "$([ $rc != 0 ] && echo yes || echo no)"
    check "... and state/profile still says Profile 1" 1 "$(cat "$D/state/profile")"
    eng profile 1
fi

# --- a setting that was global before its mod's update: the owner's value moves to Profile 1 and 2
printf '{"colour": "red", "volume": 7}' > "$D/settings/prof.json"
printf '%s\n' '{"settings": [{"key": "colour", "type": "text", "default": "green"},
  {"key": "seat", "type": "choice", "default": "low", "scope": "profile"},
  {"key": "music", "type": "toggle", "default": false, "scope": "profile"},
  {"key": "volume", "type": "number", "default": 3, "scope": "profile"}]}' > "$D/mods/prof/settings.json"
eng publish-state
has "moved: logged once" "profile: prof: volume per profile now: your value is Profile 1's and Profile 2's, Guest uses the default" "$out"
check "... out of the global file" '{"colour": "red"}' "$(js "$D/settings/prof.json")"
check "... Profile 1 has it (its own kept)" '{"music": true, "seat": "mid", "volume": 7}' "$(js "$D/settings/profile/1/prof.json")"
check "... Profile 2 has it" '{"music": false, "seat": "high", "volume": 7}' "$(js "$D/settings/profile/2/prof.json")"
check "... Guest has none" no "$([ -e "$D/settings/profile/0/prof.json" ] && echo yes || echo no)"
eng publish-state
hasnt "... only once" "per profile now" "$out"

# --- Guest follows the car
eng profile 0
set_ prof '{"colour": "red", "seat": "guest", "music": true}'
check "Guest's own file" '{"music": true, "seat": "guest"}' "$(js "$D/settings/profile/0/prof.json")"
eng profile guest-to-1; check "guest-to-1" 0 $rc
has "... logged per mod" "profile: Guest copied to Profile 1 (the car's own copy): prof's Guest settings are Profile 1's now" "$out"
check "... Profile 1's file is Guest's" '{"music": true, "seat": "guest"}' "$(js "$D/settings/profile/1/prof.json")"
check "... apps hear the event" guest_copied_to_profile_1 "$(q "d['profile_event']['what']")"
check "... Guest is still the profile" 0 "$(q "d['profile']")"
eng profile guest-off; check "guest-off" 0 $rc
has "... logged per mod" "profile: Guest logged off (the car's own reset): prof's Guest settings back to defaults" "$out"
check "... Guest's file is gone" no "$([ -e "$D/settings/profile/0/prof.json" ] && echo yes || echo no)"
check "... Guest back to the defaults" "low False" "$(q "d['mods']['prof']['settings']['seat']+' '+str(d['mods']['prof']['settings']['music'])")"
check "... apps hear the event" guest_cleared "$(q "d['profile_event']['what']")"
check "... Profile 1 keeps its copy" '{"music": true, "seat": "guest"}' "$(js "$D/settings/profile/1/prof.json")"
# the car's copy with Guest on its defaults: Profile 1 goes back to the defaults too
eng profile guest-to-1; check "guest-to-1, no Guest values" 0 $rc
has "... logged" "profile: Guest copied to Profile 1 (the car's own copy): prof had no Guest settings, so its Profile 1 settings are back to defaults" "$out"
check "... Profile 1's file is gone" no "$([ -e "$D/settings/profile/1/prof.json" ] && echo yes || echo no)"
check "... Profile 2 keeps its own" yes "$([ -e "$D/settings/profile/2/prof.json" ] && echo yes || echo no)"
eng profile 1
check "... Profile 1 on the defaults" "low False 3" "$(q "d['mods']['prof']['settings']['seat']+' '+str(d['mods']['prof']['settings']['music'])+' '+str(d['mods']['prof']['settings']['volume'])")"
eng profile 0
eng profile 7; check "only the car's events" 2 $rc
eng profile; check "profile needs an event" 2 $rc

# --- a mod without profile settings: unchanged
printf '{"x": "2"}' > "$D/settings/plain.json"
eng publish-state
check "plain mod: its values" 2 "$(q "d['mods']['plain']['settings']['x']")"
check "plain mod: no resolved copy" no "$([ -e "$D/state/settings/plain.json" ] && echo yes || echo no)"
rm -rf "$D/mods/prof"; eng publish-state
check "a removed mod: its resolved copy goes" no "$([ -e "$D/state/settings/prof.json" ] && echo yes || echo no)"
check "... and it's off the list" "" "$(cat "$D/state/profile-mods.txt")"
check "... its settings stay (as for any removed mod)" yes "$([ -e "$D/settings/profile/2/prof.json" ] && echo yes || echo no)"

# --- the settings lock: not the engine's (a long apply doesn't hold up a save)
mkdir -p "$D/mods/prof2"; printf '{"id": "prof2", "version": "1.0.0"}\n' > "$D/mods/prof2/mod.json"
printf '{"settings": [{"key": "s", "type": "text", "default": "a", "scope": "profile"}]}\n' > "$D/mods/prof2/settings.json"
python3 -c "
import fcntl,time,sys
f=open('$D/state/engine.lock','w'); fcntl.lockf(f, fcntl.LOCK_EX); time.sleep(6)" &
lp=$!; sleep 1
t0=$(date +%s); set_ prof2 '{"s": "b"}'; t1=$(date +%s)
check "a save while the engine is busy: done at once" "0 yes" "$rc $([ $((t1 - t0)) -lt 5 ] && echo yes || echo no)"
kill $lp 2>/dev/null || true; wait $lp 2>/dev/null || true

# --- a car that never says a profile: one for everyone, until it does
R0=$R; R=$T/root2; D=$R/data/hmgapi
mkdir -p "$D/mods/np" "$D/settings"
printf '{"id": "np", "version": "1.0.0"}\n' > "$D/mods/np/mod.json"
printf '%s\n' '{"schema": 2, "settings": [{"key": "seat", "type": "text", "title": "Seat", "default": "low", "scope": "profile", "applies": "live", "ui": true},
  {"key": "g", "type": "text", "title": "G", "default": "x", "scope": "global", "applies": "live", "ui": true}]}' > "$D/mods/np/settings.json"
eng profile none; check "none, from unknown" 0 $rc
has "... logged" "profile: the car hasn't said which driver profile it's on since it started, so HMG-API treats it as a car with one profile" "$out"
check "... state/profile" none "$(cat "$D/state/profile")"
check "... apps hear -2" -2 "$(q "d['profile']")"
set_ np '{"seat": "high", "g": "y"}'; check "store a profile setting with no profiles: saved" 0 $rc
check "... for everyone, in the global file" '{"g": "y", "seat": "high"}' "$(js "$D/settings/np.json")"
check "... apps see it" high "$(q "d['mods']['np']['settings']['seat']")"
eng setting set np seat mid; has "the command too, for everyone" "np seat = mid (for everyone: the car has no driver profiles)" "$out"
eng profile none; has "none again: no change" "profile: still no profiles" "$out"
eng profile 1
has "the car says one later: the value moves to Profile 1 and 2" "profile: np: seat per profile now: your value is Profile 1's and Profile 2's, Guest uses the default" "$out"
check "... Profile 1's" '{"seat": "mid"}' "$(js "$D/settings/profile/1/np.json")"
check "... global keeps only global" '{"g": "y"}' "$(js "$D/settings/np.json")"
eng profile none; check "none after a real profile: kept" 1 "$(cat "$D/state/profile")"
has "... says so" "still Profile 1, as it last said" "$out"
R=$R0; D=$R/data/hmgapi

# --- AwsomeFox's cases on #591
R0=$R; R=$T/root3; D=$R/data/hmgapi
mkdir -p "$D/mods/vol" "$D/settings"
printf '{"id": "vol", "version": "1.0.0"}\n' > "$D/mods/vol/mod.json"
printf '%s\n' '{"schema": 2, "settings": [{"key": "volume", "type": "number", "title": "Volume", "default": 10, "scope": "profile", "applies": "live", "ui": true},
  {"key": "g", "type": "text", "title": "G", "default": "x", "scope": "global", "applies": "live", "ui": true},
  {"key": "server", "type": "text", "default": "", "scope": "global", "applies": "live", "ui": false}]}' > "$D/mods/vol/settings.json"
printf '{"volume": 20}' > "$D/settings/vol.json"   # saved by 1.x, while volume was global
eng publish-state
# a save before the car says its profile: the app's (setting-get's values, the form's over them;
# volume locked, so not the form's) and an older app's (volume at its default)
set_ vol "$(python3 -c "import json; d=json.load(open('$D/state/settings/vol.json')); d['g']='y'; print(json.dumps(d))")"
check "profile unknown, another setting saved: done" 0 $rc
check "... the 1.x value kept in the global file" '{"g": "y", "volume": 20}' "$(js "$D/settings/vol.json")"
set_ vol '{"g": "z", "volume": 10}'
check "... an older app sending the default: kept too" '{"g": "z", "volume": 20}' "$(js "$D/settings/vol.json")"
eng profile 1
check "... then Profile 1: the 1.x value, not the default" '{"volume": 20}' "$(js "$D/settings/profile/1/vol.json")"
check "... apps see it" 20 "$(q "d['mods']['vol']['settings']['volume']")"
# a command-only setting, then an app save: setting-get's values carry it
eng setting set vol server https://x
set_ vol "$(python3 -c "import json; d=json.load(open('$D/state/settings/vol.json')); d['volume']=30; print(json.dumps(d))")"
check "command-only value survives an app save" '{"g": "z", "server": "https://x"}' "$(js "$D/settings/vol.json")"
check "... and the form's change is Profile 1's" '{"volume": 30}' "$(js "$D/settings/profile/1/vol.json")"
# each setting-set its own file (hmgapid: settings/.<id>.<pid>.json.in)
printf '{"g": "w", "server": "https://x", "volume": 30}' > "$D/settings/.vol.4242.json.in"
printf '{"g": "other"}' > "$D/settings/.vol.json.in"
eng settings-store vol "$D/settings/.vol.4242.json.in"; check "settings-store with its own file" 0 $rc
check "... that file's values" '{"g": "w", "server": "https://x"}' "$(js "$D/settings/vol.json")"
check "... that file gone, another call's left alone" "no yes" "$([ -e "$D/settings/.vol.4242.json.in" ] && echo yes || echo no) $([ -e "$D/settings/.vol.json.in" ] && echo yes || echo no)"
eng settings-store vol "$D/settings/.vol.json.in"; check "a name not hmgapid's: refused" 2 $rc
printf '{}' > "$T/.vol.1.json.in"
eng settings-store vol "$T/.vol.1.json.in"; check "a file outside settings/: refused" 2 $rc
eng settings-store vol "$D/settings/.prof.7.json.in"; check "another mod's: refused" 2 $rc
eng settings-store vol; check "the old shared name still works" 0 $rc
# the profile the values were read for (hmgapid setting-set's third argument): a save that
# crosses a switch is refused under the lock, not put into the new profile (#591 follow-ups)
st() { printf '%s' "$2" > "$D/settings/.$1.77.json.in"; eng settings-store "$1" "$D/settings/.$1.77.json.in" "$3"; }
st vol '{"g": "w", "server": "https://x", "volume": 31}' 1
check "read for Profile 1, still Profile 1: saved" 0 $rc
check "... Profile 1's" '{"volume": 31}' "$(js "$D/settings/profile/1/vol.json")"
eng profile 2
p2=$(js "$D/settings/profile/2/vol.json")
st vol '{"g": "w", "server": "https://x", "volume": 32}' 1
check "read for Profile 1, the car on Profile 2 now: refused" 3 $rc
has "... says why" "not saved: the car's driver profile is Profile 2 now, not Profile 1" "$out"
check "... Profile 2 untouched" "$p2" "$(js "$D/settings/profile/2/vol.json")"
check "... Profile 1 untouched" '{"volume": 31}' "$(js "$D/settings/profile/1/vol.json")"
check "... its file gone" no "$([ -e "$D/settings/.vol.77.json.in" ] && echo yes || echo no)"
st vol '{"g": "w", "volume": 33}' -1; check "read before the car said one: refused once it has" 3 $rc
st vol '{"g": "w", "volume": 33}' 5; check "not a profile: usage" 2 $rc
rm -f "$D/settings/.vol.77.json.in"
# a mod update makes a setting per profile, and a save lands before the publish that moves its
# value: the value goes to Profile 1 and Profile 2 first, so this profile's save doesn't take it
# from the other (#591 follow-ups)
mkdir -p "$D/mods/upd"
printf '{"id": "upd", "version": "1.0.0"}\n' > "$D/mods/upd/mod.json"
printf '%s\n' '{"schema": 2, "settings": [{"key": "level", "type": "number", "title": "Level", "default": 1, "scope": "global", "applies": "live", "ui": true}]}' > "$D/mods/upd/settings.json"
printf '{"level": 20}' > "$D/settings/upd.json"
printf '%s\n' '{"schema": 2, "settings": [{"key": "level", "type": "number", "title": "Level", "default": 1, "scope": "profile", "applies": "live", "ui": true}]}' > "$D/mods/upd/settings.json"
st upd '{"level": 25}' 2; check "save on Profile 2 before the move: saved" 0 $rc
check "... Profile 2's is the save" '{"level": 25}' "$(js "$D/settings/profile/2/upd.json")"
check "... Profile 1 kept the owner's value" '{"level": 20}' "$(js "$D/settings/profile/1/upd.json")"
check "... out of the global file" '{}' "$(js "$D/settings/upd.json")"
R=$R0; D=$R/data/hmgapi

# --- packages: what a "profile" setting may not be
pkg() {   # pkg <dir> <settings.json> [mod.json extra] [patches.json]
    rm -rf "$T/$1"; mkdir -p "$T/$1"
    printf '{"id": "%s", "version": "1.0.0"%s}\n' "$1" "$3" > "$T/$1/mod.json"
    printf '%s\n' "$2" > "$T/$1/settings.json"
    [ -z "$4" ] || printf '%s\n' "$4" > "$T/$1/patches.json"
}
pkg bad-private '{"settings": [{"key": "k", "type": "text", "default": "", "scope": "profile", "private": true}]}'
eng install "$T/bad-private"
has "private and per profile: refused" "can't be both private and per profile" "$out"
pkg bad-scope '{"schema": 2, "settings": [{"key": "k", "type": "text", "title": "K", "default": "", "scope": "driver", "applies": "live", "ui": true}]}'
eng install "$T/bad-scope"
has "an unknown scope: refused" '"scope" is "driver" (global or profile)' "$out"
pkg v1-scope '{"settings": [{"key": "k", "type": "text", "default": "", "scope": "driver"}]}'
eng install "$T/v1-scope"
hasnt "... in a schema 1 file: read as global, not refused" '"scope" is "driver"' "$out"
pkg bad-when '{"settings": [{"key": "k", "type": "toggle", "default": false, "scope": "profile"}]}' \
    ', "input": {"bindings": [{"key": "KEYCODE_X", "press": "long", "action": "a", "when": "!settings.k"}]}'
eng install "$T/bad-when"
has "a binding's when on a profile setting: refused" "mod.json: \"when\": \"!settings.k\" uses \"k\", a per-profile setting" "$out"
pkg bad-part '{"settings": [{"key": "k", "type": "choice", "default": "a", "scope": "profile", "options": [{"value": "a"}, {"value": "b"}]}]}' '' \
    '{"parts": [{"name": "p", "when": "settings.k=b", "changes": []}]}'
eng install "$T/bad-part"
has "a part's when on a profile setting: refused" "patches.json: \"when\": \"settings.k=b\" uses \"k\"" "$out"
pkg ok-when '{"settings": [{"key": "k", "type": "toggle", "default": false, "scope": "profile"}, {"key": "g", "type": "toggle", "default": false}]}' '' \
    '{"parts": [{"name": "p", "when": "settings.g", "changes": []}]}'
eng install "$T/ok-when"
hasnt "a when on a global setting: not refused for it" "per-profile" "$out"
hasnt "... nor for its profile setting" "private" "$out"
exit $fail
