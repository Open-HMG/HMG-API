- **Uninstall from the app.** Settings → Uninstall runs the same uninstaller as the USB stick
  and adb (`/data/hmgapi/uninstall.sh`), after a confirmation, with an option to delete the
  mods and settings too (`--purge`). Its steps show on the progress screen, and the app removes
  itself at the last one; restart the head unit afterwards. Over hmgapid it's
  `engine uninstall-hmgapi [--purge]`, which lets go of the engine lock first, since the
  uninstaller runs engine commands of its own. Off-car tested only.
