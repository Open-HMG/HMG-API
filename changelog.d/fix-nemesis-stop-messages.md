- **On a unit with NEMESIS and an older HMG-API, the stop says what to do first.** The install
  reads which HMG-API release is on the unit. Older than 1.1.0 (or a release it can't tell): the
  message, and now the USB stick's toast too, says to update to 1.1.0 before Wipe NEMESIS, since
  the wipe runs that release's uninstall (#397). On 1.1.0: wipe, restart, install, then get any
  missing mod from Get mods. On a unit where an older uninstall already ran under NEMESIS (its
  wrapper with no stock copy behind it), the message and the toast start with "don't restart the
  head unit": install 1.1.0 now, which repairs it, then wipe. Off-car tested only.
- **The USB sticks no longer restart (or ask for a restart of) a head unit that wouldn't start
  again.** Before any restart, both sticks check that the next start would run Android: an
  HMG-API wrapper in `app_process` (or in `app_process.real` under NEMESIS) needs a stock copy
  it can run. Only 2.0's wrapper falls back to the `/data` backup; 1.x's wrappers have none. An
  empty or missing `app_process`, or LivePatch's script with no `app_process.real`, fails too.
  The DSP stick restarted after every result before, including #397's window, a car out of P,
  a stick with no payload and an `UNINSTALL` stick. Now it says "don't restart the head unit"
  and leaves the restart alone. The USB-entry stick doesn't set itself up to run again either.
  Its toasts also say 1.1.0 before the wipe, as the DSP stick's do, and show the LivePatch and
  leftover toasts, which the plain NEMESIS toast used to hide. The same check runs when an
  install or uninstall finishes, on every route: if the next start wouldn't run Android, the
  progress screen says "don't restart the head unit" with no **Restart now** button, the
  install's last line and the USB-entry stick's toast say the same, the DSP stick shows only
  its "don't restart" toast (not "installed, restarting" before it), and the USB-entry stick
  doesn't ask for itself back for the recovery copy. Off-car tested only.
- **A leftover `app_process.real` with NEMESIS gone no longer stops the install.** A Wipe NEMESIS
  leaves it when LivePatch's script wasn't at `app_process`, and nothing runs it without NEMESIS,
  so `install.log` notes it (`warning:`), as for `/data/nemesis`. The install checks it like
  `app_process` (refused when it isn't a known stock build), puts its wrapper there too, and the
  uninstall gives it its stock bytes back. Links from `/system` into `/data` still stop it.
  Off-car tested only.
