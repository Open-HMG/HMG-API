- **Every setting now says how it works.** Each setting, HMG-API's own and every mod's, says
  its type and default, whether it's per driver profile, when a change takes effect (at once,
  after Apply changes, or after a restart), and whether the HMG-API app shows it or only the
  command does. The app says under each setting when a change takes effect, and asks for a
  restart where one is needed. A new command reads and changes any of them by key:
  `hmgapid setting list|get|set|reset` (for example `hmgapid setting set hmgapi park_rule 300`).
  A save in the app keeps the values set with the command, including those the app doesn't
  show; before, any change in the app put them back to their defaults. Mods in the older
  settings format keep working: HMG-API reads them as far as it can (the app now shows their
  `boolean` and `int` settings as switches and number fields; a `list`, `object` or `json`
  setting is the command's only, plain-value choices and unknown scopes are read as before),
  and `tools/upgrade-settings.sh` (in the SDK, `bin/upgrade-settings.sh`) moves a mod to the
  new one. The guide is `docs/settings.md`. Off-car only.
- **Mod settings can follow the driver profile.** A mod's author can make a setting
  per-profile (`"scope": "profile"` in `settings.json`), so Guest, Profile 1 and Profile 2
  each keep their own value. Every profile starts at the default, and Guest always uses the
  defaults. The HMG-API app marks such settings "this profile" and saves them for the profile
  the car is on. Guest works as it does in the car's own apps: when Guest logs off its values
  go back to defaults, and when Guest is copied to Profile 1 they're copied over. Both show
  in HMG-API's log. A setting a mod update makes per-profile keeps the owner's value for
  Profile 1 and Profile 2, even if settings are saved before the car says its profile or before
  the update's values have moved, and the app won't save a form opened before then, or across
  a profile switch (even one in the middle of a save), into the profile the car says: it says
  the change wasn't saved and shows that profile's values. When a catalogue mod replaces
  another, per-profile values are carried over too, profile by profile. On a car
  that never says which profile it's on, per-profile settings become one value for everyone
  after 3 minutes, so they can still be changed. For mod authors there are `mod.profile()`,
  `onProfileChanged`, `onGuestCleared`, `onGuestCopiedToProfile1`, an optional switch
  handshake, `api.profile()` and `hmgapid profile`. Checked on an emulated head unit and off-car; not on a car yet.
- **A removed mod's steering-wheel ★ action no longer comes back.** HMG-API set it back to
  "None" in a way the car didn't save for the profile, so the removed mod's action returned
  the next time that profile was picked. It now clears it the way the car's Button Settings
  does, and checks every profile's ★ choices again after each profile switch. Seen on an
  emulated head unit.
