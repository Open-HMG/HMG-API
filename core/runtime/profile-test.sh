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
pkg bad-scope '{"settings": [{"key": "k", "type": "text", "default": "", "scope": "driver"}]}'
eng install "$T/bad-scope"
has "an unknown scope: refused" '"scope" is "driver" (global or profile)' "$out"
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
