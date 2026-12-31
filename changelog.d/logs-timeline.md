- **The Logs tab shows what HMG-API does, not only what went wrong.** HMG-API's Wi-Fi keeper
  (home Wi-Fi, the second hotspot), network keeper and hmgapid (services started, exited or
  given up, requests refused, mods turned on or off, settings saved) now write their lines to
  HMG-API's log too, and the engine says what it installed, removed, applied or changed
  (setting names, never their values). The Logs tab has Wi-Fi, Network and Services filters,
  and says so at the top when the log keeper isn't running, the reason a log can look empty.
  The Car Report and the problem log show the log keeper's state and the same warnings from
  hmgapid as the Logs tab, and keep network names out of the Wi-Fi keeper's lines; the Car
  Report leaves out both keepers' times too. What a hotspot start says of itself (home Wi-Fi
  moved to 5 GHz, back to the car's own hotspot) is in the log once, no longer a second time
  inside the keeper's line about that start. Off-car only.
