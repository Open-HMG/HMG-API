- **Uninstall from the app.** Settings → Uninstall runs the same uninstaller as the USB stick
  and adb (`/data/hmgapi/uninstall.sh`), after a confirmation, with an option to delete the
  mods and settings too (`--purge`). Its steps show on the progress screen, and the app removes
  itself at the last one; restart the head unit afterwards. It only starts with the car in
  P: the USB stick and adb warn out of P and go on, but this is one tap on the screen. On a car
  that gives no gear reading, the app says to use adb (`hmgapid engine uninstall-hmgapi
  --gear-unknown-ok`, in P) or the stick. Over hmgapid it's `engine uninstall-hmgapi [--purge]
  [--gear-unknown-ok]`, which lets go of the engine lock first, since the uninstaller runs
  engine commands of its own; with an apply or install running it says so at once. Off-car
  tested only.
