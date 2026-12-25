- **The hotspot comes back after a restart again.** When the head unit restarted while home Wi-Fi
  was on, HMG-API put the car's hotspot back as soon as Android's Wi-Fi service appeared. That
  service then loads and unloads the Wi-Fi driver once to check it ("Load & Unload Driver to check
  module status"), which took the new hotspot down with it: Android went on saying the hotspot was
  starting, and Wi-Fi stayed off until the next drive. Seen on a US EV6 (260903) after every such
  restart. Home Wi-Fi now waits until Android has finished booting (and 30 s of uptime) before it
  switches anything, and a hotspot that still doesn't come back is tried again every 30 s, up to 10
  times, each try stopping it first so Android's "starting" is reset. The projection hotspot that
  mods ask for waits the same way. Off-car only.
