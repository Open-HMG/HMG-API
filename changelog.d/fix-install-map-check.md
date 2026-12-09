- **HMG-API turns on without NEMESIS or adb on cars whose map isn't verified yet** (a 2024
  Ioniq 5, US 260903, installed from a USB stick: no tile after restarts). Hooks ran with an
  unverified (`mapped` or `probed`) map only after `engine verify-map` passed on the car, and
  only the HMG-API app could run it, whose tile needs the hooks; NEMESIS owners got in through
  NEMESIS Manager's Launch. Now a map whose stock files match the car runs unchecked, and only a
  failed `verify-map` on that car turns it off, with no override. **That means hooks now run on
  cars whose map nobody has checked on a car (35 of the 39 maps today)**; the boot guard turns
  them off if Android stops starting. The installer checks the map itself before the restart
  (`engine install-check`), and when the map
  isn't verified or there's none it leaves a Car Report, on the USB stick too for a stick
  install (`HMG-API reports`).
- **The HMG-API app opens by itself once after an install or update**, so owners see its
  status (hooks on or off and why, the map, the Car Report) without the tile, NEMESIS or adb.
  It waits for Android and for the app's own install, gives the launcher and projection apps
  20 s, then opens only on an explicit "in P" checked right before opening (HMG-API's vehicle
  service, else the car's own system service, so cars with no map too); no reading is never
  taken for P. If opening fails, or nothing says P within the hour, it tries again at the next
  start.
