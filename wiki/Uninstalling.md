# Uninstalling

Uninstalling puts every file and setting HMG-API or its mods changed back to the
stock bytes, and removes the mods' apps.

- **The HMG-API app:** Settings → Uninstall → **Uninstall HMG-API…** ("Also delete my
  mods and settings" deletes HMG-API's data too: mods, settings, backups). The steps show
  on the progress screen; at the last one the app removes itself. It only starts with the
  car in P. On a car where HMG-API can't read the gear, use adb (`adb shell hmgapid engine
  uninstall-hmgapi --gear-unknown-ok`, with the car in P) or the USB stick below.
- **USB stick:** add an empty file named `UNINSTALL` to the `HMGAPI` folder of the
  install stick and use the Engineering Mode route (`UNINSTALL-PURGE` also deletes
  HMG-API's data: mods, settings, backups).
- **NEMESIS** (HMG-API 1.x installed through it): uninstall "HMG-API" in NEMESIS
  Manager, or use the USB stick.
- **adb:** `./hmgapi-adb.sh uninstall` (`--purge` also deletes HMG-API's data).

Restart the head unit afterwards.

**No screen** (stuck on the boot animation, no home screen): the USB and NEMESIS routes
need the car's screen, adb doesn't. With adb on (turn it on while things work: the
[adb mod](Community-mods) or NEMESIS's Enable ADB), `./hmgapi-adb.sh uninstall` from the
adb zip works with Android down, or run the uninstaller it uses directly:

```
adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"
```

then `adb shell "hmgapid reboot"`. The files go back to stock either way; the steps that
need Android (removing the HMG-API app and turning the mods' apps off, the ★ keys back to
None) are skipped while it's down. Before uninstalling, try safe mode, which turns every
mod off without removing anything: [Troubleshooting](Troubleshooting#stuck-on-the-boot-animation-no-home-screen-or-an-app-keeps-crashing).

**After a firmware update:** the update already put the system files back to stock,
and the uninstall leaves the new firmware's files as they are. Settings mods changed
stay as they are then; to put those back too, install HMG-API again first, then
uninstall it. See [Troubleshooting](Troubleshooting#after-a-firmware-update-hmg-apis-system-files-are-gone-or-uninstall-fails).
To take an over-the-air update, see [Updating the head unit software](Updating-the-head-unit-software).
