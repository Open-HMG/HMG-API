- **hmgapid: Wi-Fi interface and flow-control ops, for a hotspot next to the car's own Wi-Fi
  client.** `hmgapid wifi iface list | add <parent> <name> | del <name>` lists, adds and removes
  wireless interfaces (MAC addresses shown by their last two bytes only); an added interface is
  always created as a station with its parent's MAC, locally administered, since one created as a
  station and switched to AP by hostapd comes up while one created directly as an AP doesn't. If
  the driver leaves the new interface's MAC all zero, the op says so. `hmgapid wifi dhd get <name>`
  and `set proptx|ptxmode <n>` read and set the driver's flow control: the hotspot's WPA handshake
  fails unless proptx is off. Root and shell only; nothing in HMG-API uses them yet. Off-car only.
- **Home Wi-Fi: a second hotspot on wlan1 next to the car's own client, for testing.** Root-only
  verbs of the home Wi-Fi keeper's script: `ap2 up [CH WIDTH]` turns the driver's proptx off, adds
  wlan1 (giving it an address when the driver leaves it all zero), picks the hotspot's subnet (the
  stock 192.168.0.0/24 only when no address or route on the unit overlaps it, else 192.168.77.0/24,
  172.20.77.0/24 or 10.247.77.0/24), starts hostapd with the car's own hotspot settings (name, key,
  security, Apple's element) on the client's channel, or on its own when the client isn't joined,
  and DHCP for it. `ap2 down` undoes it, proptx included; `ap2 status` gives both links on one line.
  `client5` moves the car's client to its network's 5 GHz side (at least -70 dBm, not a radar
  channel), in memory only, and goes back when the gateway doesn't answer; `client24` lifts that
  again. The saved networks are never touched. Not reachable from the app. Off-car only.
