- **Hook points for turn-by-turn's distance bar and AR HUD check.** The car navigation's
  warning frame, in both its forms (`framework.NavigationCluster.updateTbtTrapInfo`, 17
  ints, and `updateTbtTrapInfoNew` with `framework.NaviTbtTrapInfo`, its Parcel constructor
  `.new` and `.barGraphLevel`), and the owner's AR HUD view
  (`framework.UsmManager.getHudArView`). Phone Turn-by-Turn reaches them by name today
  (projection-tbt #7); with these it goes through the maps like every other point. The names
  aren't obfuscated. They're found in the Creta Electric India 260430 and 260902 stock files:
  260902 takes them from `maps/base`, and 260430 from its framework name set, which all
  three Indian 260430 maps share. On the other 50 maps they're listed
  missing until the car's stock tree (`map-car.py`, the Map check) or a Car Report from a
  newer HMG-API maps them, so a build without one of them doesn't fail its map. Tested
  off-car only.
- **Creta Electric India 260902:** with these six points the map finds 388 of 429 hook points
  (382 of 423 without them). The 21 points newer than its last on-car check (15 EV, sensor
  and GPM Bluetooth points, 6 for turn-by-turn) come out the same from the stock files but
  haven't been checked on the car yet. The 41 it doesn't list are the 28 obfuscated ★-key
  and split-screen points and #293's 13, which its stock files have but the map doesn't list
  yet.
