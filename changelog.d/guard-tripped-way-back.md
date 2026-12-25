- **When the boot guard has turned HMG-API's hooks off, the app opens by itself and the USB
  stick turns them back on.** The tile and the ★ choice go with the hooks, so there was no way
  to the reset. Now the app opens once for each time the guard does this, with the car in P,
  and its first screen says what happened and has **Reset and restart**; when it can't open
  (no gear reading), a message on the screen says what to do. If the head unit then restarts by
  itself to finish putting back an unfinished apply, the app opens once more. The USB-entry
  stick of the same release no longer stops with "already installed" while the hooks are off: it
  installs again, which resets the guard and turns the hooks back on (a `hook/disable` set by
  hand goes too; safe mode stays as it is). A failed-start count that is empty or damaged, which
  also keeps the hooks off, is no longer shown as "OK": the app says it can't be read and offers
  the same reset, and an install writes that file whole or not at all. Off-car only.
