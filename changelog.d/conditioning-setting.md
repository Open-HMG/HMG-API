- **New vehicle command `conditioning_setting on|off`** and hook point
  `framework.HevService.batteryConditioningSetting` (`IHEVService.setBatteryConditioning(int)`,
  2 on, 1 off): turns the owner's Battery Conditioning setting (EV settings) on or off the way
  the EV settings screen does. Changing the preconditioning preference in the Bluelink app can
  leave it off, and `conditioning` refuses to start then. Read first, nothing sent when it
  matches, once per 10 s, read back; `off` asks the owner first, and a mod's is refused while
  conditioning runs or can't be read. Found from a US Ioniq 5 log (260507). The point is in `maps/base` and
  every framework name set (the method is in each stock framework the maintainers have: US,
  Canada, Korea, India); the EV6 India 260430, EV6 Korea 260902 and Creta Electric India
  260902 maps, with no stock tree to check, list it missing and the unit maps it itself. Tested off-car only
  (`docs/vehicle-commands.md` 9).
