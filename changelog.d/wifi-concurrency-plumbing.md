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
- **The second hotspot runs with the network wireless CarPlay and Android Auto give the phone.**
  `WifiAp projection-config <file>` writes the projection network's name, key, band, channel and
  Apple's element from Android's own hotspot settings to an owner-only file (never printed), by the
  map's names on that build; `ap2 up` uses it, and falls back to the car's last hotspot settings
  with a warning. hostapd's config is written as the values are (a `$` or backslash in a key stays).
- **ap2 mode: the projection hotspot only on wlan1.** While it's in use the stock wlan0 hotspot is
  never started, and the car's client stays on (wlan1 needs it), idle when home Wi-Fi isn't wanted
  and joined again when it is; turning home Wi-Fi off leaves wlan1 alone. Without ap2, nothing
  changes. `ap2 up` follows the client's real channel width, read with the new read-only
  `hmgapid wifi wl get chanspec [interface]` (root and shell only).
- `client24` puts the network's own band limit back after `client5` (none: cleared), and falls back
  to every channel only if an empty list is refused. Off-car only.
