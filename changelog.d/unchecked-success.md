- **An install that can't save its record or uninstaller fails instead of saying "installed".**
  Both are written to /data before anything on /system changes, so a full or read-only /data
  stops the install with /system untouched. If /data stops taking files during the install, it
  fails, the hooks of a new install stay off, and the message names the two ways out: the
  install again, or the USB stick's uninstall. Off-car only.
- **Home Wi-Fi says when it's joined but not working, and when a network wasn't saved.** If a
  route, the mods' DNS servers or their DNS redirect can't be put in, its status is "failed"
  (joined, no internet for mods) instead of "up", the keeper's log says which step once, nothing
  half set up stays, and it tries again at every check. Adding or forgetting a network on a full
  /data now says it wasn't saved, and Android's Wi-Fi config stays as it was. Off-car only.
- **Apps left stopped after a cut-off apply get a second try, and a failure is said.** At start,
  starting GPM, DiPO, iAP2 or navigation again (stopped while their files changed) is tried once
  more a minute later; failing again, HMG-API's log says which apps stay off, the Car Report lists
  it, and the next start tries again. A failed recover, mods' binds, native sites or local map
  check at start now also leave a line in HMG-API's log, not only in their own files. Off-car only.
