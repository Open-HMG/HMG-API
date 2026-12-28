- **HMG-API can search for Wi-Fi networks on request, and connect to the one you pick.** The list of
  networks was empty until home Wi-Fi had been on, and home Wi-Fi doesn't go on with nothing saved,
  so a new owner had to type the network's name. `hmgapid wifi scan` now searches at once, with the
  car in P (on or off) and home Wi-Fi switched on, also with nothing saved. The hotspot for wireless
  CarPlay and Android Auto stays up in ap2 mode, or comes back afterwards without it; with a phone
  on it, HMG-API asks first. `hmgapid wifi use <network>` connects to one saved network and no other
  for that time (forgetting that network ends it), and `hmgapid wifi current` says which one is
  joined. Hidden networks no longer show up as lines of odd characters. When only a restart gets the
  car to use a saved or forgotten network, HMG-API's answer now starts that line with
  `after-restart:`, for apps and scripts. Off-car only.
