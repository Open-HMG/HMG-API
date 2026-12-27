- **An install that can't save its record or uninstaller fails instead of saying "installed".**
  Both are written to /data before anything on /system changes, so a full or read-only /data
  stops the install with /system untouched. If /data stops taking files during the install, it
  fails, the hooks of a new install stay off, and the message says what's on the unit (a record
  or none, the hooks on or off) and names the two ways out: the install again, or the USB
  stick's uninstall. Off-car only.
- **Home Wi-Fi says when it's joined but not working, and when a network wasn't saved.** If a
  route or the mods' DNS servers can't be put in at two checks in a row, its status is "failed"
  (joined, no internet for mods) instead of "up", the keeper's log says which step once, nothing
  half set up stays, and it tries again at every check; a single refused check doesn't cut a
  connection that's up. A refused DNS redirect for mods' services is said once and leaves the
  rest up. When home Wi-Fi goes down, its DNS servers go too, so mods' lookups never go out on
  mobile data. The app's update check says "failed" in those words. Adding or forgetting a
  network on a full /data now says it wasn't saved, and Android's Wi-Fi config stays as it was.
  Off-car only.
