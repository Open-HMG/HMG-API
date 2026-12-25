- **A change to system files that stops Android from starting is undone by itself.** Before,
  safe mode turned mods off but left their system files changed, so a head unit with a broken
  one stayed stuck. Now, when the boot guard steps in, HMG-API puts the files back as they
  were at the last good start, even when no part of Android runs, turns off the mods that
  changed them, and restarts once when the car is parked. The app says what was undone; turn
  a mod on again in Mods and apply to retry it, and HMG-API undoes that too if it fails again.
  Over adb: `hmgapid sh 'sh /data/hmgapi/boot.sh undo'`. Off-car only.
- **An uninstall on a head unit that doesn't start undoes the last change first** when HMG-API's
  engine can't run. If it still has to stop, it names the command to try before copying files by
  hand. Off-car only.
- **An Apply warns when HMG-API's hooks are off**, as nothing undoes a change by itself then.
- **After an Apply that was cut off and whose record is damaged**, the changed files go back as
  they were at the last good start. Before, they stayed changed. Off-car only.
- An install or uninstall waits while HMG-API is putting files back.
