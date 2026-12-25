- **Home Wi-Fi no longer takes the car's Wi-Fi when the car's power status can't be read.** An
  unreadable status counted as "off", so after 30 seconds wireless CarPlay and Android Auto could
  lose the car's Wi-Fi while driving, and home Wi-Fi turned on with Connect now didn't end when
  you shifted out of P. It now leaves the car's Wi-Fi alone until the status can be read; Connect
  now still works in P. Off-car only.
- **Home Wi-Fi gives way to wireless CarPlay and Android Auto while you sit in the car.** When
  you get home and stay in the car, home Wi-Fi took the car's Wi-Fi after 30 seconds and
  CarPlay or Android Auto ended. While the car's screen is still on, it now waits for a phone
  that's using the car's Wi-Fi, for up to 30 minutes. A mod can also ask for the car's Wi-Fi back
  when you tap its button (the Wireless mod's Reconnect): home Wi-Fi lets go, usually within
  seconds, and stays away for up to 30 minutes, less if you get out, the screen goes off or you
  tap Connect now. If HMG-API is downloading, the mod is told so and can ask you first; a plain
  check for updates doesn't count, and is left for later. The Wi-Fi page says when the car's
  Wi-Fi is kept for them. For mod authors: `hmgapi.hook.Wifi.takeForProjection`. Off-car only.
