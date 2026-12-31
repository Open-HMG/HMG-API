# Uninstalling

Uninstalling puts every file and setting HMG-API or its mods changed back to the
stock bytes, and removes the mods' apps. After a factory reset it can't do all of that:
[see below](#after-a-factory-reset).

- **The HMG-API app:** Settings → Uninstall → **Uninstall HMG-API…** ("Also delete my
  mods and settings" deletes HMG-API's data too: mods, settings, backups). The steps show
  on the progress screen; at the last one the app removes itself. It only starts with the
  car in P. On a car where HMG-API can't read the gear, use adb (`adb shell hmgapid engine
  uninstall-hmgapi --gear-unknown-ok`, with the car in P).
- **The uninstall stick**, when the app won't open and adb isn't on:
  `hmgapi-<version>-uninstall.img.xz` from the [Releases](https://github.com/Open-HMG/HMG-API/releases)
  page. [Write it to a stick](Installing-HMG-API#put-it-on-a-stick) as for an install (this erases
  the stick; `-uninstall.tar.xz`, or `-uninstall.zip` for 2.0.0-beta.1, has the files to copy) and
  follow its `README.txt`: the same steps as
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

then, in P, `adb shell "hmgapid reboot --gear-unknown-ok"` (with Android down it can't read the
gear). The steps that need Android (removing the HMG-API app and turning the mods' apps off, the
★ keys back to None) are skipped while it's down. If it stops with a FAIL line, see
[below](#when-the-uninstall-stops). Before uninstalling, try safe mode, which turns every
mod off without removing anything: [Troubleshooting](Troubleshooting#stuck-on-the-boot-animation-no-home-screen-or-an-app-keeps-crashing).
An Android setting a mod changed can't go back with Android down either: the uninstall names it,
with its stock value.

**After a firmware update:** the update already put the system files back to stock,
and the uninstall leaves the new firmware's files as they are. Settings mods changed
stay as they are then; to put those back too, install HMG-API again first, then
uninstall it. See [Troubleshooting](Troubleshooting#after-a-firmware-update-hmg-apis-system-files-are-gone-or-uninstall-fails).
To take an over-the-air update, see [Updating the head unit software](Updating-the-head-unit-software).

## When the uninstall stops

The uninstall first puts back what your mods changed, also when an Apply was cut off (the power
went, for example). If that doesn't work, it stops with a line that starts with FAIL and says
why, and HMG-API stays installed, because it has the stock copies:

- **With Android up,** nothing of HMG-API is removed. Do what the line says, usually restart
  and uninstall again.
- **With Android down,** the file Android starts from (`app_process`) goes back to stock all
  the same, and HMG-API's hooks are off. Before that, HMG-API also tries to put back what your
  mods changed since the last good start, which works without any part of Android. Restart, in P
  (`adb shell "hmgapid reboot --gear-unknown-ok"`): at every start HMG-API tries
  again to undo an Apply that was cut off. Then uninstall again.

"Also delete my mods and settings" (`--purge`) keeps HMG-API's data while something in it is
still needed: a changed file or a stopped app that isn't back yet. The uninstall says so.
Usually a restart and another uninstall settle it. If the warning says that a file *may* still be
changed, the record of the cut-off Apply is damaged and neither helps. Installing the head unit's
own firmware again (the same version, by USB) puts every system file back. To delete the data
without that, while HMG-API is installed:

```
adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh --purge --keep-nothing'"
```

This also deletes the last stock copies on the head unit. If HMG-API is already uninstalled,
install it again first, because the command needs it.

**Android still doesn't start?** First undo the last change, over adb. (The uninstall tries that
too; if it worked, this says there's nothing to undo.)

```
adb shell "hmgapid sh 'sh /data/hmgapi/boot.sh undo'"
```

It puts the system files back as they were at the last good start and removes the ones that mods
added since. Then restart, in P (`adb shell "hmgapid reboot --gear-unknown-ok"`), and uninstall
again.

If that doesn't help, put the stock copies back yourself. This lists them:

```
adb shell "hmgapid sh 'ls -R /data/hmgapi/stock/system'"
```

Leave `bin/app_process` (already stock), `etc/install-recovery.sh` and `etc/qb_runtime.sh`
(they start HMG-API, which you need for these commands), and anything with `.old-` in its name
(from an earlier install, maybe an older firmware's). For each of the others, here
`lib/example.so`:

```
adb shell "hmgapid remount rw"
adb shell "hmgapid sh 'cd /system/lib && cp /data/hmgapi/stock/system/lib/example.so example.so.new && chmod 644 example.so.new && sync && mv example.so.new example.so'"
```

Use `chmod 755` instead of `644` for a file in `bin` or `xbin`.

A file that a mod **added** has no stock copy, so it isn't in that list: delete it. The first
command shows the files HMG-API changed, with `"stock": "absent"` under the added ones; the
second deletes one, here `lib/added.so`:

```
adb shell "hmgapid sh 'grep -e /system/ -e absent /data/hmgapi/state/files.json'"
adb shell "hmgapid sh 'rm /system/lib/added.so'"
```

Then, in P, `adb shell "hmgapid reboot --gear-unknown-ok"`.

**A warning that a file may still be changed** means its stock copy was damaged too. Installing
the head unit's own software again, the same version, puts it back
([how](Updating-the-head-unit-software#the-way-through), step 3).

## After a factory reset

**Uninstall HMG-API before a factory reset** (before selling the car, for example). A
factory reset deletes HMG-API's data, and with it the stock copies and the list of system
files that HMG-API and your mods changed. It doesn't touch the system files themselves, so
HMG-API and those changes are still there, and the head unit still starts.

If the reset is already done:

1. **Uninstall with the uninstall stick**, or install HMG-API again and uninstall it. (The
   adb command above needs a file that the reset deleted, so it only works after installing
   again. If the stick says there's no stock `app_process` backup, install and uninstall too.)
   The file Android starts from (`app_process`) goes back to stock, and HMG-API's own
   files go, its two Wi-Fi feature files too (it knows them by their content).
2. **Install the head unit's own software again**, the same version, with the Navigation
   Updater's USB stick
   ([how](Updating-the-head-unit-software#the-way-through), step 3). That puts back every
   system file, also those that mods changed before the reset. HMG-API can't tell those from
   stock ones any more, so it leaves them as they are. The uninstall says so, and names
   `featurexml.cfg` when it has lines commented out (some may be the firmware's own).

**To keep using HMG-API**, install it again. It works, but a mod that you had before the reset
can be refused with "/data was wiped (a factory reset?)": its files are still on the head
unit, and their stock copies are gone. Install the head unit's own software again (step 2),
then HMG-API and your mods.
