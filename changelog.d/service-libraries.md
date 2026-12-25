- **Mods' services can load native libraries again (#378).** Since the firewall that keeps mods
  off the car's mobile data, a mod's service ran with two different groups, and Android then
  dropped its library path: `System.loadLibrary` failed ("not found; tried []"), and with it
  parts of Android such as the equalizer. A service's own group is now the firewall's. The
  firewall works as before, and a service that isn't root can no longer switch back to a group
  that gets past it. Off-car only.
