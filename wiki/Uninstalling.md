# Uninstalling

Uninstalling puts every file and setting HMG-API or its mods changed back to the
stock bytes, and removes the mods' apps.

- **The HMG-API app:** Settings → Uninstall → **Uninstall HMG-API…** ("Also delete my
  mods and settings" deletes HMG-API's data too: mods, settings, backups). The steps show
  on the progress screen; at the last one the app removes itself. It only starts with the
  car in P. On a car where HMG-API can't read the gear, use adb (`adb shell hmgapid engine
  uninstall-hmgapi --gear-unknown-ok`, with the car in P).
- **The uninstall stick**, when the app won't open and adb isn't on:
  `hmgapi-<version>-uninstall.zip` from the [Releases](https://github.com/Open-HMG/HMG-API/releases)
  page. Unzip it onto an empty stick and follow its `README.txt`: the same steps as
  [installing](Installing-HMG-API) (stick in, restart, stick out, restart), and HMG-API says when
  it's uninstalled. HMG-API's data (mods, settings, backups) stays. It does nothing on a head
  unit with NEMESIS.
- **NEMESIS** (HMG-API 1.x installed through it): if it's older than 1.1.0, update it to
  [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) first: before 1.1.0,
  HMG-API's uninstall under NEMESIS can leave a head unit that doesn't start Android
  ([#397](https://github.com/Open-HMG/HMG-API/issues/397)). Then uninstall "HMG-API" in
  NEMESIS Manager, or Wipe NEMESIS, which uninstalls it too.
- **adb:** `adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"` (add `--purge` after
  `uninstall.sh` to also delete HMG-API's data: mods, settings, backups).

Restart the head unit afterwards.

**No screen** (stuck on the boot animation, no home screen): the app, the uninstall stick and
NEMESIS need Android to start, adb doesn't. With adb on (turn it on while things work: the
[adb mod](Community-mods)), run HMG-API's uninstaller over adb, which works with Android
down:

```
adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"
```

then `adb shell "hmgapid reboot"` (with Android down, in P: `hmgapid reboot --gear-unknown-ok`). The files go back to stock either way; the steps that
need Android (removing the HMG-API app and turning the mods' apps off, the ★ keys back to
None) are skipped while it's down. If the uninstall can't run because a changed system file
stops every app from starting, undo the last change first:
`adb shell "hmgapid sh 'sh /data/hmgapi/boot.sh undo'"`. Before uninstalling, try safe mode, which turns every
mod off without removing anything: [Troubleshooting](Troubleshooting#stuck-on-the-boot-animation-no-home-screen-or-an-app-keeps-crashing).

**After a firmware update:** the update already put the system files back to stock,
and the uninstall leaves the new firmware's files as they are. Settings mods changed
stay as they are then; to put those back too, install HMG-API again first, then
uninstall it. See [Troubleshooting](Troubleshooting#after-a-firmware-update-hmg-apis-system-files-are-gone-or-uninstall-fails).
To take an over-the-air update, see [Updating the head unit software](Updating-the-head-unit-software).
