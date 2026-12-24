- **HMG-API never restarts a head unit that wouldn't start Android again.** `hmgapid reboot`,
  which every restart in the app goes through (Restart now, the progress screen, after an
  update), now runs the same check as the installers and the USB sticks first: if the next
  start would run no zygote (HMG-API's wrapper with no stock `app_process` it can run, an empty
  `app_process`, or LivePatch's script with nothing behind it, #397), it refuses with exit 78,
  whatever the gear, and the app says "Don't restart the head unit" and to ask for help. Before,
  the progress screen said "Restart the head unit yourself" when a restart failed, and the
  update's Restart now said nothing at all when one was refused; it now says why, as Restart
  unit does. The restart HMG-API waits to do after rolling back a cut-off apply stops at 78
  instead of trying again while parked, and the app's "Restart needed" becomes "Don't restart:
  ask for help first". The mod SDK's `hmgapi-mod install` fails with the same advice. A
  truncated or wrong-architecture `app_process` (one a write cut off part-way, say) no longer
  counts as one Android can start: the check, in `hmgapid` and in the installers and USB sticks,
  now reads the binary's header and makes sure its loaded parts are all in the file. Off-car
  tested only.
