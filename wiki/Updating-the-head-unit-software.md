# Updating the head unit software

How to take a new head unit software version (an update over the air, or from the
Navigation Updater) on a car that has HMG-API. For updating HMG-API itself, see
[Updating HMG-API](Installing-HMG-API#updating-later).

## Over the air: the update won't install on a changed system

On the one car we've seen so far (below), an over-the-air update carries the system as a
**delta**: it patches the system partition block by block, from the exact software it was
made for. Before writing anything, the head unit's recovery checks the whole partition
against that source. Any change ever made to the partition fails the check, even once
every file is back to stock: uninstalling HMG-API (and NEMESIS) doesn't make it pass.

When it fails, nothing is changed: the recovery stops with error 175, the head unit
restarts on the software it had, and the update downloads again later.

Seen on a Creta Electric India (`SU2IEV.IND`): its over-the-air updates from 241211 to
260902 were all deltas, and the 260902 one failed this way after a full uninstall. Other cars' updates
are probably the same; a Navigation Updater (USB) update is a full image and doesn't
have this check.

## The way through

1. **Uninstall HMG-API and its data**: in the app, Settings → Uninstall with "Also delete
   my mods and settings", or over adb ([Uninstalling](Uninstalling)). It also deletes
   HMG-API's backups of the old software's files, which the next install shouldn't
   use. Your mods and their settings go too.
2. **Uninstall NEMESIS**, if you have it (Settings → Remove NEMESIS and all packages).
3. **Put the system back to the factory image** with the Navigation Updater's USB update
   for the software you already have. The head unit accepts the same version (seen on the
   Creta Electric). It takes about 20 minutes and carries on with the car off as long as
   the stick stays in; user profiles, Bluetooth pairings and the Digital Key stay.
4. **Take the update over the air.** It downloads in the background and asks before it
   installs. A download that keeps failing (poor signal) stops after a while without a
   message; restarting the head unit (not just the car) starts it again.
5. **Install HMG-API again.** New software needs its own hook map: once Car Reports
   open again after HMG-API 2.0, make a [Car Report](Car-Report). While they're paused,
   one sent is closed without being read.

If the Navigation Updater already has the new version, use it instead of steps 3 and 4:
it's a full image, so it installs over a changed system, and you're on the new software
in one step.

HMG-API blocks over-the-air updates by default while its hooks are on (app → Settings →
Updates), so the update doesn't download at all. With its hooks off (no map for your
software yet) it doesn't block them: the car's own switch decides, Settings → General →
Install Infotainment System Updates Automatically. That switch may read off even if you never
turned it off: HMG-API turns it off while its hooks are on and leaves it that way after they
stop. Only uninstalling HMG-API puts your own setting back.

## Before you update

New software can change the apps HMG-API hooks. Until your car's new software has a map
in [Supported cars](Supported-cars), HMG-API runs with its hooks off, and mods that
change the car's own apps wait. Mods check the software they support on their own.
