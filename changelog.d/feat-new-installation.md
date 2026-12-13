- **A USB stick that installs HMG-API on a head unit with nothing on it first.** Until now an
  install needed a way in that most owners don't have: adb, Engineering Mode's DSP update, or
  NEMESIS. Unzip `hmgapi-<version>-usbentry.zip` onto an empty stick formatted as exFAT with a Master
  Boot Record partition table (the README says how), then, in P: put
  the stick in; restart the head unit with it in (the dash reset pinhole is the quickest way)
  and wait about three minutes; take the stick out and leave it out; restart again; wait about
  two minutes while HMG-API installs and shows its progress; put the stick back in for a
  minute for a recovery copy (optional, below); then restart once more. No computer, no adb,
  no Engineering Mode. With the stick still in at the second restart the install doesn't
  start (the head unit holds the new files open), and the next restart with it out tries
  again. The stick
  must be in **before** the head unit starts: the car's own update program looks at a stick
  once per start, so one pushed into a running unit is never read - leave it in and restart
  again. The install ends in the same place every other route does, so it installs the same
  thing and uninstalling still puts back the stock bytes. This is now the only route the
  install guide gives owners; the adb and DSP sticks stay for maintainers and testers.
  Use an empty stick: a car software update left on it is read instead, and HMG-API's files
  are never looked at. Off-car tested, and on an emulated head unit.
  Once it's installed, HMG-API asks for the stick back for a minute and puts a recovery copy
  on it (`HMGAPI-RESCUE/app_process`, the unit's stock file, only a build HMG-API knows), so
  the install stick is also the stick that starts a head unit whose `app_process` was lost.
  Skipping it is fine: Settings makes a recovery stick later.
- **Where this route comes from, and what is different about it.** The way in - the car's own
  update program reading a stick as the unit starts, and the property that makes the unit run
  a factory service - was documented by NEMESIS and ships there as its Option 2, contributed
  by **sin**. HMG-API's route is built on that, and `NOTICE.md` records which parts. What is
  different here: no car software update is needed to make a stick, every byte on it is
  HMG-API's own; it carries a package name for every Gen5W brand, region and variant (260 of
  them), so every supported car finds the one meant for it, including Singapore and the
  General builds import cars run; the stick builder refuses to place a flashable image or a
  signed package descriptor on a stick, so a stick can never offer the head unit firmware;
  the agent runs from its own factory slot with its own package descriptor and its own
  install steps; on a unit with NEMESIS the install doesn't start and nothing is changed
  (nothing shows on the screen either: remove NEMESIS first, NEMESIS Manager's Wipe NEMESIS,
  as the install guide says); and it ends in HMG-API's usual installer, so the stock checksum
  gate, the one-time backup and the uninstall that restores the stock bytes all apply.
