- **A mod's Android setting goes back to what it was.** Android's settings can't be read while
  Android is down, and the command that reads them doesn't say so in a way HMG-API noticed: an
  apply then recorded its error text as the stock value, and rolling back a cut-off apply at
  boot said the setting was back when it wasn't. A setting that wasn't set before was never
  unset either: Android 4.4's `settings` has no `delete`. Now a setting that can't be read is
  left alone, with a warning, until Android is up, a rollback at boot finishes once it is, and
  an uninstall with no screen names the settings it couldn't put back. No mod in the catalogue
  changes one. Off-car tested only.
