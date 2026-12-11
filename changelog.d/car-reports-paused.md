- **Car Reports are paused until 2.0.** 2.0 changes how car maps are made and every car is
  being remapped, so new car maps aren't being taken for now. A Car Report sent now (the form,
  or the app's QR code, which still fills it in) is answered and closed automatically. Setting
  the repository variable `CAR_REPORTS_OPEN` to `true` opens them again, with no other change.
  New hook points are paused too: the hook request form is gone until 2.0's mapping
  run-through is done.
