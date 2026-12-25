- **hmgapid: Wi-Fi interface and flow-control ops, for a hotspot next to the car's own Wi-Fi
  client.** `hmgapid wifi iface list | add <parent> <name> | del <name>` lists, adds and removes
  wireless interfaces (MAC addresses shown by their last two bytes only); an added interface is
  always created as a station with its parent's MAC, locally administered, since one created as a
  station and switched to AP by hostapd comes up while one created directly as an AP doesn't. If
  the driver leaves the new interface's MAC all zero, the op says so. `hmgapid wifi dhd get <name>`
  and `set proptx|ptxmode <n>` read and set the driver's flow control: the hotspot's WPA handshake
  fails unless proptx is off. Root and shell only; nothing in HMG-API uses them yet. Off-car only.
