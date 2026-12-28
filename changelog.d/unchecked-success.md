- **An install that can't save its record or uninstaller fails instead of saying "installed".**
  Both are written to /data before anything on /system changes, so a full or read-only /data
  stops the install with /system untouched, and each is checked against the download's file list.
  The record goes in as the very last step, after the hooks are turned on and the hook maps are
  in, and the uninstaller goes in after the scripts it needs, so an install cut short never leaves
  a unit that looks installed but isn't, or an uninstaller that can't start (the USB stick's
  uninstall then uses its own). If /data stops taking files during the install, it fails, and the
  message says what's on the unit (a record or none, the hooks on, off, or kept off by the boot
  guard or the off switch) and names the two ways out: the install again, or the USB stick's
  uninstall. Off-car only.
- **Home Wi-Fi says when it's joined but not working, and when a network wasn't saved.** If a
  route or the mods' DNS servers can't be put in at two checks in a row, its status is "failed"
  (joined, no internet for mods) instead of "up", the keeper's log says which step once, nothing
  half set up stays, and it tries again at every check; a single refused check doesn't cut a
  connection that's up. A refused DNS redirect for mods' services is said once and leaves the
  rest up. When home Wi-Fi goes down, its DNS servers go too, so mods' lookups never go out on
  mobile data, and the car's own lookups go back to its mobile data DNS. A network change between
  two checks, or a full /data at the first join, no longer leaves it stuck on "failed" or
  "searching". While it's "failed", the Wi-Fi page shows Back to the car's Wi-Fi, as when it's up,
  and the app's update check says "failed" in those words. Adding or forgetting a
  network on a full /data now says it wasn't saved, and Android's Wi-Fi config stays as it was.
  Off-car only.
