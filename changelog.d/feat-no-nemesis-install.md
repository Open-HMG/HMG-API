- **HMG-API no longer installs through NEMESIS.** No NEMESIS downloads in a release
  (`hmgapi-<v>-nemesis.zip`, `-nemesis-package.zip`, mods' NEMESIS packages), no NEMESIS package
  of HMG-API or of a mod, and the engine never lists HMG-API or its mods in NEMESIS. The mod SDK
  drops `mknemesismod.sh`, `nemesis-meta.py` and `nemesis-version.py`, and the mod workflow no
  longer builds NEMESIS packages. Install from the USB stick; over adb, `hmgapi-adb.sh` needs
  HMG-API running already (it no longer borrows NEMESIS's root). On a unit that already has both
  from HMG-API 1.x, the listings 1.x made keep working until the owner moves off NEMESIS:
  `engine nemesis-sync` keeps their uninstall hooks current and unlists mods removed in HMG-API,
  and uninstalling a listing in NEMESIS Manager still removes the mod, or HMG-API. A mod's own
  NEMESIS package (made for 1.x) no longer installs it: the engine refuses and says the mod's zip
  is inside it (`mod/package.zip`), for `HMGAPI/updates` on a USB stick.
- **Mod SDK: `hmgapi-mod`, a mod's whole loop in one command.** The SDK's `bin/hmgapi-mod` wraps its
  tools: `new` (a mod folder, its test, the SDK pin and CI), `build`, `check`, `test`
  (with the plan test), `package` (the signed package), and `deps`, which
  gets the mods `"requires"` names from HMG-API's catalogue, checks each download's SHA-256
  and author key, and caches it. On a head unit over adb: `install --adb` (install, apply,
  wait for adb after adbd's restart, restart the unit), `logs` (HMG-API's log file, not
  logcat's few seconds) and `settings get|set` (pushed as a file, so the JSON keeps its
  quotes); each with `--dry-run`.
