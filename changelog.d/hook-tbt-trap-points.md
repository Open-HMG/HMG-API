- **Hook points for turn-by-turn's distance bar and AR HUD check.** The car navigation's
  warning frame, in both its forms (`framework.navigation_cluster.update_tbt_trap_info`, 17
  ints, and `update_tbt_trap_info_new` with `framework.navi_tbt_trap_info`, its Parcel
  constructor `.new` and `bar_graph_level`), and the owner's AR HUD view
  (`framework.usm_manager.hud_ar_view`). Phone Turn-by-Turn reaches them by name today
  (projection-tbt #7); with these it goes through the maps like every other point. The names
  aren't obfuscated, so they're in `maps/base`, found in the Creta Electric India 260430 and
  260902 stock files. On the other 38 maps they're listed missing until the car's stock tree
  (`map-car.py`, the Map check) or a Car Report from a newer HMG-API maps them, so a build
  without one of them doesn't fail its map. Tested off-car only.
- **Creta Electric India 260902:** with these six points the map finds 388 of 429 hook points
  (382 of 423 without them). The 21 points newer than its last on-car check (13 EV and sensor
  points, the 2 GPM Bluetooth points, 6 for turn-by-turn) come out the same from the stock
  files but haven't been checked on the car yet. The 41 it doesn't list are the 28 obfuscated
  ★-key and split-screen points and #293's 13, which its stock files have but the map doesn't
  list yet.
