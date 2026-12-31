- **Home Wi-Fi no longer cuts the car's own mobile data.** While home Wi-Fi was switched on
  (joined or not, parked or driving), a firewall rule meant only for mods dropped everything the
  car itself sent over IPv4 mobile data, so Bluelink, Kia Connect and Genesis Connected
  Services, live traffic and charger data stopped working. These head units' kernels match every
  packet there, not just the mods'. Mods are still kept off mobile data. Checked with the stock
  kernel on an emulated head unit, not on a car yet.
