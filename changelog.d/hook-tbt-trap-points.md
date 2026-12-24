- **Hook points for turn-by-turn's distance bar and AR HUD check.** The car navigation's
  warning frame, in both its forms (`framework.NavigationCluster.updateTbtTrapInfo`, 17
  ints, and `updateTbtTrapInfoNew` with `framework.NaviTbtTrapInfo`, its Parcel constructor
  `.new` and `.barGraphLevel`), and the owner's AR HUD view
  (`framework.UsmManager.getHudArView`). Phone Turn-by-Turn reaches them by name today
  (projection-tbt #7). These points let the mod use the car's map instead. The six entries
  are in the framework name sets used by 52 of 54 builds, including Creta Electric India
  260430 and 260902. The two EV6 maps based on Car Reports (India 260430 and Korea
  260902) list them as missing pending confirmation. Tested off-car only.
