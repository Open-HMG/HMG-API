# Settings

Every setting in HMG-API, its own and every mod's, describes itself the same way. This page
covers what each setting has to say, how the owner changes it (in the app or with a command),
how values are stored, and how to move an older mod over.

- [What every setting says](#what-every-setting-says)
- [Global or per driver profile](#global-or-per-driver-profile)
- [When a change takes effect](#when-a-change-takes-effect)
- [In the app, or command only](#in-the-app-or-command-only)
- [The command](#the-command)
- [Moving an older mod over](#moving-an-older-mod-over)
- [HMG-API's own settings](#hmg-apis-own-settings)
- [What isn't a setting](#what-isnt-a-setting)

## What every setting says

A mod's settings are in `settings.json`, at the top of its folder:

```json
{"schema": 2, "settings": [
  {"key": "volume", "type": "number", "title": "Volume", "default": 10, "min": 0, "max": 30,
   "scope": "profile", "applies": "live", "ui": true},
  {"key": "server", "type": "text", "title": "Server", "default": "",
   "scope": "global", "applies": "restart", "ui": true,
   "description": "Where the app sends its data."},
  {"key": "token", "type": "text", "default": "", "private": true,
   "scope": "global", "applies": "live", "ui": false}
]}
```

Every setting must have:

| Field | Values | What it means |
|---|---|---|
| `key` | `a-z`, `0-9`, `_`; starts with a letter; 48 characters at most | How code, `"when"`s and the command name it. Unique in the file. |
| `type` | `toggle`, `choice`, `number`, `text`; command only: `list`, `object`, `json` | What kind of value it holds. A `number` is a whole number. |
| `default` | a value of that type | What every profile starts with. **Guest always uses the defaults**: a new Guest sees them, and the car's Guest log-off puts them back. |
| `scope` | `global` or `profile` | One value for every driver profile, or one each for Guest, Profile 1 and Profile 2. |
| `applies` | `live`, `apply`, `restart` | When a change takes effect. |
| `ui` | `true` or `false` | Shown in the HMG-API app, or reachable only with the command. |
| `title` | text | The setting's name. Required when `ui` is `true`. |

These are optional:

| Field | For | What it means |
|---|---|---|
| `description` | any | A line under the setting in the app, and in `setting list`. |
| `warning` | any | The same, in the warning colour. |
| `options` | `choice` (required) | `[{"value": "low", "title": "Low"}, ...]`. The default is one of the values. |
| `min`, `max` | `number` | The allowed range. |
| `pattern` | `text` | A regular expression the whole value must match. |
| `private` | any | Running apps don't see it (it's left out of the state every app reads). It can't be shown in the app (`"ui": false`). |

The install refuses a `settings.json` with schema 2 that leaves out a required field or breaks
a rule below. `tools/mkmodpkg.sh` refuses to package one, and `settings-check` lists every
problem (see [Moving an older mod over](#moving-an-older-mod-over)).

## Global or per driver profile

The car has three driver profiles: Guest, Profile 1 and Profile 2. Its own settings (seat, mirrors,
sound, ★ keys) are mostly kept per profile. Choose per setting:

- `"scope": "global"`: one value whatever profile is on. Use this for most settings,
  and for anything about the car or the phone rather than the driver.
- `"scope": "profile"`: Guest, Profile 1 and Profile 2 each keep their own. Use it for a
  personal preference that drivers of the same car would disagree on.

The mod's author chooses; the owner can't change it. How per-profile values behave:

- **Each profile starts at the default.** Until a profile saves a value of its own, it has the
  default. That includes Guest, always.
- **Saving.** The app, the command and `api.saveSettings()` save a per-profile setting for the
  profile that's on.
- **Before the car has said which profile it's on** (after a new install, until the head unit has
  started with HMG-API), per-profile settings show their defaults and can't be changed. The app greys
  them out, and the command says so.
- **A car without driver profiles.** Profiles come from the car's MICOM. If the car hasn't said
  which profile it's on 3 minutes after it started, HMG-API treats it as a car with one profile:
  per-profile settings are one value for everyone and can be changed as usual, and HMG-API logs
  it. If the car says a profile later, that value becomes Profile 1's and Profile 2's, as below.
- **Guest follows the car.** When the car logs Guest off, the Guest values go back to the
  defaults. When the car copies Guest to Profile 1, Profile 1 gets Guest's values (the
  defaults, for a mod with no Guest values). Both are logged, and your hooks hear them
  (`onGuestCleared`, `onGuestCopiedToProfile1`). No stock Gen5W build we know of does either
  on its own, but plan for them anyway.
- **A setting that changes from global to per profile** in an update of your mod keeps the
  owner's value: it becomes Profile 1's and Profile 2's, and Guest starts at the default. HMG-API
  logs it once:
  `profile: <mod>: <key> per profile now: your value is Profile 1's and Profile 2's, Guest uses the default`.
  Saving other settings before the car has said its profile doesn't lose it: it waits in the
  global file until then.
- **Going back to HMG-API 1.x.** 1.x keeps no values per profile: it shows the default for each
  setting whose value moved to the profiles, and the profiles' values come back with 2.0.

A per-profile setting must be `"applies": "live"`, can't be `private`, and no `"when"` may
use it. A profile switch changes no files and restarts nothing, so the mod's own code has to
pick up the new value. See [Settings per driver profile](mod-reference.md#settings-per-driver-profile)
for the hooks (`onProfileChanged`) and the switch handshake.

## When a change takes effect

| `applies` | Takes effect | Use it when |
|---|---|---|
| `live` | at once | Your code reads the value each time it needs it, or on `onSettingsChanged` / `ACTION_STATE_CHANGED`. |
| `apply` | when the owner applies changes (Apply changes in the app, `hmgapid engine apply`) | A `"when"` uses it: parts, patches, bindings, network rules, apps. Apply rebuilds what it changes. |
| `restart` | after Apply changes and a head unit restart | Something reads it only at start: a boot script, a file read once, the zygote, an app that never re-reads it. |

The app shows this under each setting, and asks for a restart after a `restart` setting
changes. The command ends every change with when it takes effect.

The rules: a setting a `"when"` uses is `apply` or `restart` (never `live`), and always `global`.
When unsure, choose the later one: an owner who restarts for nothing loses a minute, while one
who expects a change that doesn't happen thinks the mod is broken.

## In the app, or command only

`"ui": true` puts the setting on the mod's page in the HMG-API app (Mods, then the mod). `"ui": false`
keeps it off the app: only the command and your own code see it. Most settings belong in the app.
Use `false` for:

- values an owner shouldn't need to touch, but a helper might ask for (a debug switch, a server);
- anything `private` (a token): private settings are always command only;
- a `list`, `object` or `json` value, which the app can't draw.

## The command

Every setting, HMG-API's own (id `hmgapi`) and every mod's, works the same way from adb, a
script or a mod's own app:

```sh
hmgapid setting list                    # everything: value, default, scope, applies, app or command only
hmgapid setting list <id> [--json]      # one id (--json: the schema with each value, for programs)
hmgapid setting get <id> <key>          # the value now (per profile: the current profile's)
hmgapid setting set <id> <key> <value>  # on|off, a number, a choice's value, text, JSON for list/object/json
hmgapid setting reset <id> <key>        # back to the default
```

Examples:

```sh
hmgapid setting set wireless-carplay-aa tbt off
hmgapid setting set hmgapi park_rule 300
hmgapid setting set hmgapi overrides.allow_network '["my-mod"]'
```

Every change is checked against the setting's type, options, range and pattern, then saved,
and running apps are told. The command then says when the change takes effect
(`takes effect now`, `... after Apply changes`, or `... after Apply changes and a restart`); it
doesn't apply or restart by itself.

Who may use it: the owner (adb as the shell user, the HMG-API app) for any id; a mod's own app
only for its own mod (`setting list` with no id lists its own). The older `setting-get` and
`setting-set` (the whole object at once) still work for mods' apps and the client library.
`setting-set` takes an optional last word, the driver profile the values were read for (`-2`
to `2`, as `hmgapid profile` says): for a mod with per-profile settings, a save whose profile
isn't the car's any more (a switch while the form was open, or during the save) is refused with
exit 3 and nothing saved, so it can't put one profile's values into another; read the values
again and save those. Without it the save goes to the profile the car is on now. The HMG-API app
sends it only for mods with per-profile settings, and saves without it when an hmgapid from
before this (still running after an update, until the restart) refuses the word.

## Moving an older mod over

Before schema 2, `settings.json` had no `"schema"` (some files say `"version": 1`). The
install still takes these files. It reads each setting as follows, and tells the owner once that the
mod uses the old format:

| Field | Schema 1 reads it as |
|---|---|
| `scope` | `global`, or `profile` if it says so; none, or any other word, is `global` |
| `applies` | from the old `"apply"` field (`live`, `restart`; `rebuild` becomes `apply`), else `apply` if a `"when"` uses it, else `live` |
| `ui` | `false` if `private`, else `true`. A `list`, `object` or `json` is always `false` (the command only: the 1.x app drew it as text, and a save turned the value into a string) |
| `title` | the key, if there's none |
| `type` | `int` and `integer` become `number`, `boolean` and `bool` become `toggle`; no type, or any other, is `text` (as the app drew it). A `choice` with no options is `text` too |
| `options` | a plain value (`"low"`) is `{"value": "low", "title": "low"}`; an option with no `"value"` is left out |
| `default` | as given. With none, the value stays missing, as before (your code had its own fallback). |

To move a mod over:

```sh
tools/upgrade-settings.sh mods/<id>            # in the SDK: bin/upgrade-settings.sh <mod dir>
```

It prints what schema 2 makes of each setting, and why. **Check every line**: only you know
whether your code reads a setting at once or only at start, and whether it's personal enough
to be per profile. Change what's wrong in the file, then write it:

```sh
tools/upgrade-settings.sh mods/<id> --write
```

This writes the schema 2 file (the old one stays as `settings.json.v1`, which packaging leaves
out). A setting with no default gets an empty one of its type (`false`, `0` or `min`, `""`, the
first option), which the printout shows. Then set the real fields: `scope` for personal settings, and
`applies` if `live` was only a guess. To check a file at any time:
`java -cp <engine classes or lib/hmgapi-engine.jar> hmgapi.engine.Engine settings-check <mod dir>`.
`tools/mkmodpkg.sh` runs that check before it signs.

## HMG-API's own settings

HMG-API's own settings are listed in `hmgapi.engine.CoreSettings`, in the same schema, under the id
`hmgapi`. Each keeps its value where it always has (`settings/allow/<name>`, `settings/park_rule`,
or `settings/hmgapi.json`), so `hmgapid allow` and editing `hmgapi.json` still work. All of them are
`global`: they're the owner's choices, whoever drives.

<!-- settings-doc: begin (tools/settings-doc.py writes this table from CoreSettings) -->
| Setting | Type | Default | Applies | Shown | What it is |
|---|---|---|---|---|---|
| `trust_commands` | toggle | `off` | live | app | Allow every mod's car commands. Off: a mod's car commands run only once you've allowed them, when you install or update it, at "Apply these changes?", or in Mods; one you haven't allowed is refused, and nothing pops up while you drive. The app shows it the other way round, as "Mods need your OK for car commands". |
| `startup_notice` | toggle | `off` | live | app | Allow mods to dismiss the startup notice. Lets a mod dismiss the notice the car shows at start (only in P, once per start). |
| `block_ambient_light` | toggle | `off` | live | app | Block mod light control. Keeps every mod off the ambient light. |
| `ble` | toggle | `off` | restart | app | Bluetooth LE (testing). Off: HMG-API starts no Bluetooth LE code in the car's Bluetooth app. On: mods that declare Bluetooth LE can scan and connect alongside phone calls and audio. Also on with hmgapi.json "ble": true. |
| `safe` | toggle | `off` | restart | app | Safe mode. Every mod off at once, without removing anything: their services, apps and network rules within seconds, their hooks from the next restart. HMG-API turns it on by itself when Android keeps failing to start. |
| `park_rule` | text | `door` | live | app | When the car is parked. door (a door opened, then all closed), closed (all doors closed), or 10 to 1800: seconds all doors stay closed. Each also needs the car off and in P. |
| `ota_updates` | toggle | `off` | restart | app | Allow over-the-air updates. Off: HMG-API blocks the car's own update downloads. Also on with hmgapi.json "updates": true. |
| `no_update_check` | toggle | `off` | live | app | Don't check for updates on home Wi-Fi. The app shows it the other way round, as "Check for updates when home Wi-Fi connects". |
| `auto_stage_updates` | toggle | `off` | live | app | Download mod updates when checking. They wait until you apply. |
| `catalog` | object | `{}` | live | command | The update catalogue. {"base": "https://.../"} for another catalogue (a fork, a test), {"prereleases": true} to be offered every pre-release. |
| `home_wifi` | toggle | `off` | live | app | Use home Wi-Fi. Joins your home Wi-Fi while the car is off, for HMG-API and the mods that ask. With "no_base_state" on, turning it on also needs Apply changes and a restart. Also on with hmgapi.json "home_wifi": true. |
| `wifi_ap2` | toggle | `on` | live | app | Second hotspot for wireless CarPlay and Android Auto. Wireless CarPlay and Android Auto use a second hotspot, so home Wi-Fi can stay connected; your own hotspot uses it too. Off: the car's own hotspot. On by default on tcc803x head units; off on the others, where turning it on is at your own risk (not yet tested there). Never on a head unit with no Wi-Fi. If the second hotspot can't start, the car's own is used until the next restart. |
| `ap2_after_wifi` | toggle | `off` | restart | app | Start the second hotspot after home Wi-Fi first connects. Off: the second hotspot starts right away. On: it waits until home Wi-Fi has connected once, then starts with the restart after that, so setting up home Wi-Fi has the car's Wi-Fi to itself. Until then the car's own hotspot is used, and wireless CarPlay and Android Auto are off while home Wi-Fi is on. Changes nothing where the second hotspot or home Wi-Fi has already been in use. |
| `hotspot_data` | toggle | `off` | live | command | Share mobile data on your hotspot. In ap2 mode, your own hotspot shares the car's hotspot connection, on cars with a hotspot plan. Off: local only. |
| `hotspot_open` | toggle | `off` | live | command | Allow an open hotspot. In ap2 mode, your own hotspot may run with no password when its settings have none. Off: HMG-API makes a key for it. |
| `no_base_state` | toggle | `off` | restart | app | Don't turn on the car's Wi-Fi. HMG-API's own changes that make the car's Wi-Fi usable stay off. The app shows it the other way round, as "Turn on the car's Wi-Fi". Also on with hmgapi.json "base": false. |
| `no_local_points` | toggle | `off` | restart | app | Don't use points mapped on this car. The app shows it the other way round, as "Use points mapped on this car". |
| `testing_maps` | toggle | `off` | restart | app | Try unchecked maps. Runs hooks with a map nobody has checked on this car yet (the boot guard still stands). Also on with hmgapi.json "testing_maps": true. |
| `car` | object | `{}` | apply | command | This car. Overrides what HMG-API detects: {"make": ..., "name": ...}. |
| `overrides.ignore_system` | json | `[]` | apply | command | Mods that install on any head unit. Mod ids (or true: every mod) installed on a head unit their "system" doesn't list, at your own risk. The app's "Install anyway" adds one. |
| `overrides.allow_unsigned` | toggle | `off` | live | command | Install unsigned packages. With engine install --force, at your own risk. |
| `overrides.allow_critical` | list | `[]` | apply | command | Boot-critical files mods may change. Paths (or path:key) the unit needs to boot that mods may change anyway, at your own risk. |
| `overrides.accept_baseline` | list | `[]` | apply | command | Files accepted as stock. [{"path": ..., "md5": ...}]: a file HMG-API doesn't know, accepted as stock, at your own risk. |
| `overrides.allow_network` | list | `[]` | apply | command | Mods allowed the car's own network. Mod ids whose network rules may reach the car's own network, at your own risk. |
| `overrides.allow_cellular` | list | `[]` | apply | command | Mods allowed mobile data. Mod ids that may use the car's mobile data, at your own risk. |
| `overrides.network_order` | list | `[]` | apply | command | Network rule order. Mod ids whose network rules go first. |
| `overrides.replace_apps` | list | `[]` | apply | command | Apps a mod may take over. Packages a mod's app may replace (their data stays). |
| `overrides.input` | object | `{}` | live | command | Who gets a button. {"<slot>": "<mod>"} when two mods want the same button, e.g. {"custom hold": "my-mod"}. |
| `overrides.projection` | object | `{}` | restart | command | Who sets phone projection. {"aa_density": "<mod>"} when two mods set the same thing. |
<!-- settings-doc: end -->

`trust_commands`, `no_update_check`, `no_base_state` and `no_local_points` show the other way round
in the app ("Mods need your OK for car commands", "Check for updates when home Wi-Fi connects", "Turn
on the car's Wi-Fi", "Use points mapped on this car"). `ble`, `ota_updates`, `home_wifi` and `testing_maps`
are also on when `hmgapi.json` says `"ble"`, `"updates"`, `"home_wifi"` or `"testing_maps"` is `true`, and
`no_base_state` when it says `"base": false`; turning one off with the command clears that too.
`safe` is the same switch as `hmgapid engine safe on|off`.

## What isn't a setting

These are kept by HMG-API too, but they aren't settings. They hold no choice that a key could
name, or HMG-API keeps them for its own use:

- **Whether a mod is on** (`hmgapid enable|disable <id>`): the mod list.
- **Answers to mods' car commands** (`hmgapid allow cmd.<mod>.<command> on`,
  `nocmd.<mod>.<command>`, `commands_reset`): one per mod and command, given when you install or
  update the mod, at "Apply these changes?", or in Mods.
- **★ key choices**: the car's own, per profile. HMG-API only adds mods' actions to the car's lists.
- **Saved home Wi-Fi networks** (`hmgapid wifi ...`), and the Connect now form's last minutes
  (`hmgapid wifi now <minutes>` takes them each time; the app remembers what was last typed).
- **The hooks' on switch and boot guard** (`hook/enable`, `hook/disable`): the installer's and
  the boot guard's, not the owner's.
- **Mods' audio effects the crash guard turned off** (`hmgapid engine audio-effects on` puts them
  back): the guard's record of what crashed the audio server.
- **What the app remembers for itself**: a notice the owner hid, the last restart it asked for.
