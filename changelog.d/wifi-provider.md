- **A mod can provide home Wi-Fi (`"wifi": {"provider": true}`).** While one is enabled (at most
  one; a second is refused as a conflict), HMG-API's built-in home Wi-Fi keeper yields so the mod
  can manage parked keep-awake and client/AP switching itself (with Settings > Wi-Fi showing
  `Managed by <mod>`), while `net.sh` still sets up group 2951, mark `0x2951`, table 95 and the
  mobile-data block for every `"wifi": {"home": true}` consumer mod. `state/wifi.sh` exposes
  `client on|off`, `route-up`, `route-down` and `status` for the provider's root service, keeping
  the projection AP boot keeper and radio guard rails (60 s status freshness, car off or in P, and
  leftover client cleanup) active alongside it (#517). Tested off-car only.
