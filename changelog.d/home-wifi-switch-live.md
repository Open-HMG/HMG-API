- **Home Wi-Fi turns on and off with its switch.** On a fresh install the switch did nothing:
  Connect now said "home Wi-Fi is off", and Apply changes said "Nothing to change", because the
  car's Wi-Fi was already made available at install and nothing told HMG-API to start home Wi-Fi.
  Now the switch (and `hmgapid allow home_wifi on|off`) takes effect by itself within a few
  seconds, with nothing to apply and no restart. It still needs Apply changes and a restart with
  "Make the car's Wi-Fi available" off, and the app, the command and Connect now say so. The second
  hotspot for wireless CarPlay and Android Auto starts with the restart after home Wi-Fi first
  connects; the car's own hotspot is used until then. Off-car only.
- **Connect now says what to do when home Wi-Fi was only just switched on**, instead of "off". With
  home Wi-Fi switched off, it now says so; it could answer "home Wi-Fi on for 30 minutes" while
  nothing happened. Off-car only.
- **Switching home Wi-Fi off while it's connected gives the hotspot time to come back.** HMG-API
  stopped it for good after 5 seconds, which could be before the car's own hotspot was back on; it
  now has 45. Off-car only.
- **Uninstalling with home Wi-Fi on waits until it has ended.** The uninstall started putting the
  hotspot back itself after 7 seconds, while home Wi-Fi could still be doing the same. It now waits
  for home Wi-Fi to finish, up to 50 seconds. Off-car only.
