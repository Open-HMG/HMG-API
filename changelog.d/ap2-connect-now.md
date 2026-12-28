- **Connect now joins with the car on, in P, next to the second hotspot.** About 10 seconds after it
  started, HMG-API took "on" for driving and stopped looking for your network until the car was
  switched off. It now keeps trying for the whole time you gave it while the car stays in P. With a
  phone on the hotspot it looks for about 10 seconds in each minute, so sound isn't broken up all
  the time. Off-car only.
- **Back, and the end of Connect now's minutes, end home Wi-Fi next to the second hotspot too.** With
  the car on they did nothing, and only a restart ended it. Wireless CarPlay and Android Auto keep
  their hotspot. HMG-API's app shows Back as soon as home Wi-Fi is on, not only once it's connected.
  Off-car only.
- **Networks can be added, corrected and forgotten while home Wi-Fi is on.** This was refused, and
  next to the second hotspot a new network or key only counted after a restart. The app says so when
  a change still needs one. Off-car only.
- **A phone isn't dropped for nothing when home Wi-Fi joins on 2.4 GHz.** The second hotspot restarted
  to follow it, paused home Wi-Fi and came back on the channel it had. HMG-API now decides first. In P
  after Connect now, home Wi-Fi stays and the hotspot shares its channel. Off-car only.
- **The second hotspot keeps its addresses until the next restart.** With a home router on
  192.168.0.x it had to move each time home Wi-Fi joined, and on a US Ioniq 5 Android Auto then failed
  until the app was restarted. It now starts on 192.168.77.x, avoids what your home network uses, and
  stays there. If they still meet, home Wi-Fi waits for that restart, and the app says so; "Move the
  hotspot" there (`hmgapid wifi move`) moves it at once. Restart the head unit after this update:
  Android Auto may not connect before that. Off-car only.
- **Your hotspot, Start, no longer turns the car's own hotspot off for nothing.** Before the restart
  that brings the second hotspot, it said it was up, and a few seconds later there was no hotspot at
  all. It's now refused until then, with the reason. Off-car only.
- **The second hotspot no longer keeps a CPU core busy.** Its address server (dnsmasq) used a whole
  core from boot on a US Ioniq 5. Off-car only.
- **The problem log has the end of the home Wi-Fi log**, without network names, keys or addresses.
  Off-car only.
