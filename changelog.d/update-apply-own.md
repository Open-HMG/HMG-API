- **An update from 2.x applies only HMG-API's own changes.** The install ran a full apply, so an
  owner's pending changes (mods installed, removed or turned off, settings, staged mod updates)
  went in mid-install: apps rebuilt, services restarted, and a USB setting could drop the adb
  link the install came over. An update from 2.x now applies only HMG-API's own (`engine apply
  --own`: the base state, home Wi-Fi's client). A file HMG-API shares with mods (featurexml.cfg)
  is built from the mods' changes as last applied, which the engine now records, so a mod the
  new release leaves out, or one turned off but not applied, keeps its feature lines. A file
  already as the mods want it (a mod asking only for what the base state gives, which the app's
  Apply has nothing to change for) stays, nothing waits for it, and its record names the mod. A pending
  mod's problem (a refused prop, a missing file, a change that can't be read) waits with it
  instead of stopping the install, a problem on a file HMG-API's own changes build too included.
  What waits is one line on the progress screen's result and near the end of install.log, naming
  the mods and why one can't apply, also when the install's apply is refused out of P. A first
  install, one over 1.x or after a firmware update, and the next install after one whose full
  apply didn't go through (stopped at any point after it began, or after an uninstall that
  stopped), still apply everything. Off-car only.
