- **Wi-Fi ap2 mode: home Wi-Fi and the hotspot at the same time, on by default on tcc803x
  units, off in the app; other units keep the car's own hotspot.** The car's Wi-Fi client stays
  on and the hotspot (wireless CarPlay and Android Auto, or your own) runs next to it on a second
  interface, so home Wi-Fi can stay joined during projection and while driving. The switch is in
  HMG-API's app (Settings > Wi-Fi, "Second hotspot for wireless CarPlay and Android Auto"), live;
  on other units it's off by default and turning it on asks to confirm (not yet tested there).
  Over adb: `hmgapid allow wifi_ap2 on|off`. At a restart the car's own start of its hotspot is
  held until the second one is up, so a phone connects once; if the second hotspot fails to start
  3 times in a row, the car's own is used until the next restart. The car's own Wi-Fi settings no
  longer stop the projection hotspot when their page opens, and their Enable Hotspot no longer
  turns the car's Wi-Fi client off while the hotspot on tether needs it. Comes from extensive
  on-car testing. The radio has one channel, so the
  hotspot shares home Wi-Fi's; projection wants 5 GHz, so at its start home Wi-Fi moves to its
  network's 5 GHz side or pauses. Your own hotspot gets no mobile data unless you turn that on,
  and a password made for you if it has none; those two switches are temporary until settings land.
  What it does, how to turn it on and off, and its limits: `docs/wifi-ap2.md`. Wireless Android
  Auto checked on a US EV6; the rest off-car only.
- **hmgapid: Wi-Fi interface and flow-control ops, for a hotspot next to the car's own Wi-Fi
  client.** `hmgapid wifi iface list | add <parent> <name> | del <name>` lists, adds and removes
  wireless interfaces (MAC addresses shown by their last two bytes only); an added interface is
  always created as a station with its parent's MAC, locally administered, since one created as a
  station and switched to AP by hostapd comes up while one created directly as an AP doesn't. If
  the driver leaves the new interface's MAC all zero, the op says so. `hmgapid wifi dhd get <name>`
  and `set proptx|ptxmode <n>` read and set the driver's flow control: the hotspot's WPA handshake
  fails unless proptx is off. Root and shell only; ap2 mode (below) uses them. Off-car only.
- **Home Wi-Fi: a second hotspot on tether next to the car's own client, for testing.** Root-only
  verbs of the home Wi-Fi keeper's script: `ap2 up [CH WIDTH]` turns the driver's proptx off, adds
  tether (giving it an address when the driver leaves it all zero), picks the hotspot's subnet (the
  stock 192.168.0.0/24 only when no address or route on the unit overlaps it, else 192.168.77.0/24,
  172.20.77.0/24 or 10.247.77.0/24), starts hostapd with the car's own hotspot settings (name, key,
  security, Apple's element) on the client's channel, or on its own when the client isn't joined,
  and DHCP for it. `ap2 down` undoes it (the driver's `proptx` stays off while
  ap2 mode is on); `ap2 status` gives both links on one line.
  `client5` moves the car's client to its network's 5 GHz side (at least -70 dBm, not a radar
  channel), in memory only, and goes back when the gateway doesn't answer; `client24` lifts that
  again. The saved networks are never touched. Not reachable from the app. Off-car only.
- **The second hotspot runs with the network wireless CarPlay and Android Auto give the phone.**
  `WifiAp projection-config <file>` writes the projection network's name, key, band, channel and
  Apple's element from Android's own hotspot settings to an owner-only file (never printed), by the
  map's names on that build; `ap2 up` uses it, and falls back to the car's last hotspot settings
  with a warning. hostapd's config is written as the values are (a `$` or backslash in a key stays).
  Off-car only.
- **ap2 mode: the projection hotspot only on tether.** While it's in use the stock wlan0 hotspot is
  never started, and the car's client stays on (tether needs it), idle when home Wi-Fi isn't wanted
  and joined again when it is; turning home Wi-Fi off leaves tether alone. Without ap2, nothing
  changes. `ap2 up` follows the client's real channel width, read with the new read-only
  `hmgapid wifi wl get chanspec [interface]` (root and shell only). Off-car only.
- `client24` puts the network's own band limit back after `client5` (none: cleared), and falls back
  to every channel only if an empty list is refused. Off-car only.
- **Wireless CarPlay and Android Auto on the hotspot on tether (ap2 mode: on by default on tcc803x units).**
  In ap2 mode the projection apps' start and stop of their access point become
  the home Wi-Fi keeper's `ap2 up` and `ap2 down` (new hook points on Android's Wi-Fi service:
  `framework.WifiService.setWifiApEnabledForConnectivity`, `setWifiApEnabled`,
  `getWifiApEnabledState`, `getWifiApMode`; mapped on every build). What they read back is that
  hotspot's own state, from the keeper's `public/ap2.json`: starting, then on, or failed when it
  didn't come up, with Android's hotspot broadcast for each step; never on without the hotspot.
  Android Auto takes the hotspot's address and MAC from the interface named wlan0, so in its process
  tether answers to that name (`framework.NetworkInterface.getDisplayName`). `hmgapid ap2 up|down|status`
  is what system_server may run for this, nothing more (the HMG-API app may run it too, and
  `ap2 plain`, below). Without the switch, everything stays stock. Off-car only.
- **The keeper runs it by itself in ap2 mode.** A mod's projection ask brings the hotspot up on tether
  (tried again each minute if it fails). A projection start with home Wi-Fi on 2.4 GHz or a radar
  (DFS) channel moves home Wi-Fi to its network's 5 GHz side, or pauses it so the hotspot takes its
  own 5 GHz channel; both are undone when the projection hotspot stops, and a pause also when the car parks. When home Wi-Fi moves to
  another channel, the hotspot follows (a phone on it drops for a moment). Home Wi-Fi may stay up
  while driving; once it's lost on the road, the client stops searching until the car parks.
  Off-car only: CarPlay's own session code may still look for wlan0, which is the Wireless mod's to
  handle.
- **ap2 mode: the car's firewall opened for the hotspot on tether.** On cars with the stock whitelist
  firewall (the Ioniq 6), which drops everything new on an interface it doesn't know, tether gets what
  the stock hotspot gets on wlan0 while the hotspot is up there (DHCP, DNS and Bonjour in, everything
  out) and the ports wireless CarPlay and Android Auto use (IPv4 from the hotspot's own subnet, IPv6
  link-local). They go in as the hotspot starts, before a phone can ask for an address, and come out
  when it stops; HMG-API's network keeper keeps them in memory like the mods' rules and puts them back
  after the stock firewall loads. In ap2 mode a mod's
  `"network"` rules for `"hotspot"` mean tether and its subnet, never wlan0 (the car's Wi-Fi client
  then). Cars without that firewall get no rules of their own. The keeper also waits for the stock
  firewall by the name its service has on these cars, and no longer swaps places with home Wi-Fi's
  127.x guard every 10 s. Off-car only.
- **ap2 mode: the projection apps hear of the keeper's own changes too.** When the keeper starts, stops
  or restarts the hotspot on tether by itself (a mod's projection ask, home Wi-Fi moving to another
  channel, a failed start and its retry), system_server sends the apps the same Wi-Fi hotspot broadcasts
  Android's own Wi-Fi service sends (starting then on or failed, stopping then off, a restart as both),
  sticky as the stock ones are. A start or stop the apps asked for themselves is still told once.
  `public/ap2.json` gains `gen`, the count of hotspot starts, so a restart between two looks is told
  too. Off-car only.
- **ap2 mode: the hotspot follows home Wi-Fi's width too.** When home Wi-Fi changes width on the same
  channel (149 at 80 MHz to 149 at 40 MHz, say), the hotspot on tether is started again at the new width,
  as it already was for a new channel; the keeper keeps the width each start used and compares the
  client's against it (2.4 GHz is always 20 MHz, so a width change there moves nothing). Off-car only.
- **ap2 mode: the owner's own hotspot on tether too.** In ap2 mode, Settings' Enable Hotspot starts the
  hotspot on tether with its own name, key and security (never the projection network's, and no Apple
  element), never on wlan0, which stays the car's Wi-Fi client; it follows home Wi-Fi's channel like the
  projection hotspot. As on a stock car there is one hotspot at a time: asking for one while one is up or
  starting does nothing, and turning either off turns off whichever is up. Android's hotspot mode and the
  hotspot broadcasts now say which one it is (`ap_mode`, as the stock ones do; the projection apps only
  start projection when it says the projection hotspot), and `ap2.json` gains `apmode`. Off-car only.
- **Your hotspot in ap2 mode: data off by default, a key made for you, open only if you choose.** It
  never uses the car's mobile data unless you turn that on (`hmgapid allow hotspot_data on`, for now):
  then it shares the car's hotspot connection the way the stock one does, only for your hotspot, never
  the projection one, and mods still can't use mobile data through it. A car without a hotspot plan
  says so and the hotspot stays local only. If your hotspot's settings have no password, HMG-API makes a
  WPA2 key, keeps it (the same after a restart) and shows it to you with `hmgapid ap2 status` or in
  HMG-API's app (Home Wi-Fi page, Show key); an open hotspot only with `hmgapid allow hotspot_open on`.
  Your own password is always used as it is. You can start and stop it from the app or with
  `hmgapid ap2 plain` / `ap2 down`, also on cars where Settings hides it. Off-car only; mobile data
  needs a car with a hotspot plan to check.
- **ap2 mode: the car's Wi-Fi stays on, and the hotspot comes back after a driver reload.** In ap2 mode
  HMG-API never turns the car's Wi-Fi client off (turning it off can reload the Wi-Fi driver and take
  tether with it): not when the hotspot stops, not after a restart with home Wi-Fi on, and it never starts
  the wlan0 hotspot then. If the driver reloads anyway (tether gone, its flow-control setting back, or
  hostapd gone while the hotspot should be up), the keeper says so and rebuilds it, at most once a
  minute, and the apps are told as for a restart. Off-car only.
- **ap2 mode: fixes from a review.** Switching ap2 mode off now takes the hotspot on tether down within
  about 10 s and tells the apps it's off (no restart needed); so does stopping the keeper or
  uninstalling. A stop always wins over a start that's still running, and an ap2 change cut off
  halfway no longer blocks the next ones. The hotspot's config is where hostapd can read it, the
  car's client is checked to be on before tether is used, tether's MAC never matches another
  interface's, and the owner's own hotspot gets no CarPlay or Android Auto ports. HMG-API's own Wi-Fi
  tool, and calls without the Wi-Fi permission, go to Android's own service as they are. Only
  system_server and root may start the projection hotspot; the app may start, stop and look at the
  owner's own; nothing starts tether while ap2 mode is off. The key file and the hotspot connection no
  longer use Java file APIs the head unit lacks. Off-car only.
