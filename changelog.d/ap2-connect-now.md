- **Connect now next to a phone on the second hotspot doesn't break its sound up all the time.** It
  looks for your network for about 10 seconds in each minute, for 5 minutes, then only on the
  hotspot's own channel. Off-car only.
- **Back, and the end of Connect now's minutes, end home Wi-Fi next to the second hotspot too.** With
  the car on they did nothing, and only a restart ended it. Wireless CarPlay and Android Auto keep
  their hotspot. HMG-API's app shows Back as soon as home Wi-Fi is on, not only once it's connected.
  Off-car only.
- **Networks can be added, corrected and forgotten while home Wi-Fi is on.** This was refused, and
  next to the second hotspot a new network or key only counted after a restart. The app says so when
  a change still needs one. Forgetting the last one ends Connect now, so the car's hotspot comes back.
  Off-car only.
- **A phone isn't dropped for nothing when home Wi-Fi joins on 2.4 GHz.** The second hotspot restarted
  to follow it, paused home Wi-Fi and came back on the channel it had. HMG-API now decides first.
  On 2.4 GHz the phone still drops once as home Wi-Fi joins, and once more when you shift out of P,
  and Connect now says so. Off-car only.
- **The second hotspot keeps its addresses until the next restart.** With a home router on
  192.168.0.x it had to move each time home Wi-Fi joined, and on a US Ioniq 5 Android Auto then failed
  until the app was restarted. It now starts on 192.168.77.x, avoids what your home network uses, and
  stays there. If they still meet, home Wi-Fi waits for that restart, and the app says so; "Move the
  hotspot" there (`hmgapid wifi move`) moves it at once. Restart the head unit after this update:
  Android Auto may not connect before that. Off-car only.
- **Your hotspot, Start, no longer turns the car's own hotspot off for nothing.** Before the restart
  that brings the second hotspot, it said it was up, and a few seconds later there was no hotspot at
  all. It's now refused until then, with the reason. Off-car only.
- **The problem log has the end of the home Wi-Fi log**, without network names, keys or addresses.
  Off-car only.
- **The second hotspot started again right after it was stopped waits for the old one to end.** It
  waited one second whatever happened; a hotspot program that took longer made the new start fail.
  Off-car only.
