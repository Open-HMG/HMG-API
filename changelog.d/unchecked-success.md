- **An install that can't save its record or uninstaller fails instead of saying "installed".**
  Both are written to /data before anything on /system changes, so a full or read-only /data
  stops the install with /system untouched. If /data stops taking files during the install, it
  fails, the hooks of a new install stay off, and the message names the two ways out: the
  install again, or the USB stick's uninstall. Off-car only.
