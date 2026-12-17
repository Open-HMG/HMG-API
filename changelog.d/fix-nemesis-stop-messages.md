- **On a unit with NEMESIS and an older HMG-API, the stop says what to do first.** The install
  reads which HMG-API release is on the unit. Older than 1.1.0 (or a release it can't tell): the
  message, and now the USB stick's toast too, says to update to 1.1.0 before Wipe NEMESIS, since
  the wipe runs that release's uninstall (#397). On 1.1.0: wipe, restart, install, then get any
  missing mod from Get mods. On a unit where an older uninstall already ran under NEMESIS (its
  wrapper with no stock copy behind it), the message and the toast start with "don't restart the
  head unit": install 1.1.0 now, which repairs it, then wipe. Off-car tested only.
- **A leftover `app_process.real` with NEMESIS gone no longer stops the install.** A Wipe NEMESIS
  leaves it when LivePatch's script wasn't at `app_process`, and nothing runs it without NEMESIS,
  so `install.log` notes it (`warning:`), as for `/data/nemesis`. The install checks it like
  `app_process` (refused when it isn't a known stock build), puts its wrapper there too, and the
  uninstall gives it its stock bytes back. Links from `/system` into `/data` still stop it.
  Off-car tested only.
