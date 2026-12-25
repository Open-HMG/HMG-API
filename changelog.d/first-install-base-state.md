- **A first install applies the base state (#626).** The car's Wi-Fi is made available for mods
  by an apply at the end of the install. On a first install that apply was refused, because the
  engine couldn't read the gear yet, although the installer had already checked it; the owner had
  to open the app and tap Apply changes, and only `install.log` said so. The installer's own gear
  check now counts for it: the car read as in P, or it gave no reading and the install went on
  with its warning (with Android up). A car that reads "not in P" by then is still refused. When
  the apply is refused, the progress screen and the log say that the Wi-Fi setup still waits for
  Apply changes, and HMG-API can read the gear after the restart. Off-car only.
