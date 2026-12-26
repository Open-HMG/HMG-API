- **The hotspot comes back after a restart again.** When the head unit restarted while home Wi-Fi
  was on, HMG-API put the car's hotspot back as soon as Android's Wi-Fi service appeared. That
  service then loads and unloads the Wi-Fi driver once to check it ("Load & Unload Driver to check
  module status"), which took the new hotspot down with it: Android went on saying the hotspot was
  starting, and Wi-Fi stayed off until the next drive. Seen on a US EV6 (260903) after every such
  restart. Home Wi-Fi now waits until Android has finished booting (and 30 s of uptime) before it
  switches anything, once each boot, so an app install later doesn't pause it. The projection
  hotspot that mods ask for waits the same way. A hotspot that still doesn't come back is tried
  again every 30 s, up to 10 times for each failure. Each try looks first: a hotspot that's on by
  then, in either mode, is left as it is, and one stuck at "starting" is stopped and started again.
  Stopping the hotspot now always reaches Android's Wi-Fi service, even when the hotspot reads off:
  after a failed start Android could keep it "on" with nothing behind it, and the car's Wi-Fi client
  couldn't start. If the client doesn't go off when the car is on, it's tried again rather than
  left running. Off-car only.
