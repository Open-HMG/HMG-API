- **A progress screen for installs, updates and uninstalls.** The HMG-API app shows the step
  (6 for an install or update, 4 for an uninstall), a bar, "keep the car in P", and the result:
  who restarts the head unit (the USB stick does it by itself; otherwise a Restart now button),
  or why it failed and where the full log is. A run that stopped halfway (a power cut) says so.
  `install.sh` and `uninstall.sh` write `/data/hmgapi/public/progress` on every route (USB stick,
  the app's Updates, adb) and open the screen only with Android up, the app installed and the
  car in P by a reading (the stock gear reading, else HMG-API's), never over the reverse camera.
  An update reinstalls the app under the screen, so the screen opens again from the new app.
  With the screen up, the USB stick shows no success toast on top of it; before the app is
  installed (a first install), its toasts are all there is, as before. Off-car tested only.
