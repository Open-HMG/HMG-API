- **Mods' services can load native libraries again (#378).** Since the firewall that keeps mods
  off the car's mobile data, a mod's service ran with two different groups, and Android then
  dropped its library path: `System.loadLibrary` failed ("not found; tried []"), and with it
  parts of Android such as the equalizer. A service now runs in the firewall's group only. The
  firewall works as before, and a mod's service can no longer switch back to the car's own
  group. Off-car only.
