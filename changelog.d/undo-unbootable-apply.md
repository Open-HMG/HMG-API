- **A change to system files that stops Android from starting is undone by itself.** Before,
  safe mode turned mods off but left their system files changed, so a head unit with a broken
  one stayed stuck. Now, when the boot guard steps in, HMG-API puts the files back as they
  were at the last good start, even when no part of Android runs, turns off the mods that
  changed them, and restarts once when the car is parked. The app says what was undone; turn
  a mod on again in Mods and apply to retry it. Over adb:
  `hmgapid sh 'sh /data/hmgapi/boot.sh undo'`. Off-car only.
