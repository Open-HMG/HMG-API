- **An update from 2.x applies only HMG-API's own changes.** The install ran a full apply, so an
  owner's pending changes (mods installed, removed or turned off, settings) went in mid-install:
  apps rebuilt, services restarted, and a USB setting could drop the adb link the install came
  over. An update from 2.x now applies only HMG-API's own (`engine apply --own`: the base state,
  home Wi-Fi's client), and one line says how many of your changes wait for Apply. A first
  install, or one over 1.x, still applies everything. Off-car only.
