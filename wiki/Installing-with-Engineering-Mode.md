# Installing with Engineering Mode

Use this only if your car doesn't read the [USB stick](Installing-HMG-API): the head unit
never writes `HMGAPI-usbentry-ready.txt` onto it, however many times you restart with it in.
That route isn't confirmed on every car yet
([#468](https://github.com/Open-HMG/HMG-API/issues/468)); please tell us your car there.

This way needs **Engineering Mode**, the head unit's service menu. It installs the same
HMG-API, and [Uninstalling](Uninstalling) puts every file back exactly as it was.

Park the car, put it in P and keep it there until the head unit has restarted.

1. **Download** `hmgapi-<version>-usb.zip` from the same
   [release](https://github.com/Open-HMG/HMG-API/releases) as the stick.
2. **Unzip it onto the top level of an empty USB stick** formatted as **FAT32**.
3. **Plug the stick into the car's USB port.**
4. **Open Engineering Mode → USB Copy → DSP → Update OTA.** The screen says
   "HMG-API … installing", then "HMG-API installed, restarting". The OTA screen then
   shows error 684: that's expected, and nothing is undone.
5. **Take the stick out** once the head unit has restarted. Left in, it can start wired
   Android Auto.

What happened is in `HMGAPI/install.log` on the stick. Keep the stick: its
`HMGAPI-RESCUE` folder is your head unit's recovery copy (see
[Installing HMG-API](Installing-HMG-API)).

**On a head unit with NEMESIS** this stick changes nothing, as the USB stick doesn't:
see [If the head unit has NEMESIS on it](Installing-HMG-API#if-the-head-unit-has-nemesis-on-it).

**If the stick says "don't restart the head unit"**, don't: see the caution on
[Installing HMG-API](Installing-HMG-API#if-the-head-unit-has-nemesis-on-it).
