HMG-API @VERSION@ - installing from a USB stick
==============================================

For a head unit with nothing installed yet. It needs no ADB, no Engineering Mode
and no over-the-air updates: the head unit's own update software reads the stick,
and HMG-API installs at the restart after that.

If you wrote this stick from the .img.xz download, it's ready: go to step 1.

If you unpacked the .tar.xz, copy everything in this folder to the top level of an
empty USB stick formatted as exFAT, with a Master Boot Record (MBR) partition
table. Leave the new_system_package_ files packed: the car reads them as they are.

  On a Mac, Disk Utility's Erase: Format ExFAT, Scheme Master Boot Record. The
  default scheme (GUID) is not read. On Windows, Format with exFAT keeps the
  stick's partition table, which is MBR on almost every stick. NTFS and the Mac
  formats are not read either.

  Use an empty stick, and don't reuse one that has a car software update on it.
  If a manufacturer update file is still on the stick, the head unit reads that
  instead and never looks at these files. On some cars a leftover update file
  can also offer to update the car's own control units, which is not something
  this stick should ever be able to start. Delete anything else on the stick
  first - a file whose name starts with G5W_ especially.

Then, with the car in P:

  1. Put the stick into the head unit's USB port.

  2. Restart the head unit, with the stick left in, and wait about three
     minutes.

     Why the restart: on some cars, the US Ioniq 6 among them, the head unit
     reads the stick only if it is in the port while the head unit starts. Put
     into a head unit that is already running, the stick is ignored there - no
     error, no message, no file on the stick. Other cars read it either way, but
     a restart with the stick in works on every car, so that is the one way
     given here.

     Most of these cars switch the head unit on as soon as you unlock the car or
     open a door, so by the time you can reach the USB port it is already
     running. Restarting it with the stick in is the easy way round that:

       - If your car has a reset pinhole (a pin-sized hole in the dash near the
         screen - check the owner's manual, it is not on every car), press it
         with a straightened paperclip. The screen goes black and comes back.

       - Otherwise: switch the car off, open the driver's door, and wait for the
         screen to go dark - the head unit stays on for a while after the car is
         switched off. Then switch the car on again.

     While the head unit reads the stick, it may say that it is reading the
     USB stick, and then that no update files were found. That is expected:
     HMG-API isn't a car software update, so the head unit's own update has
     nothing to do. Give it about three minutes. Nothing on the head unit has
     been changed yet.

     The head unit also writes HMGAPI-usbentry-ready.txt onto the stick. If that
     file isn't there, the head unit didn't read the stick. Leave the stick in
     and restart the head unit once more, the same way. Taking it out and
     putting it back into a running unit will not work. Nothing has been
     changed, so a retry costs nothing but the restart.

  3. Take the stick out. Leave it out.

  4. Restart the head unit, in P - either way from step 2.

  5. Wait about two minutes after the screen comes up. HMG-API installs, and
     says so on the screen.

  6. When it says it is installed, put the stick back in for a minute. HMG-API
     puts a recovery copy on it (the HMGAPI-RESCUE folder) and says when it's
     done. Take the stick out and keep it, with the folder on it. If HMG-API's
     start file on the head unit is ever damaged so that the screen never comes
     up, putting this stick in lets the head unit start again. You can skip
     this step: HMG-API's Settings can make a recovery stick later.

  7. Restart the head unit once more, in P. HMG-API is then on, and its tile is
     in the menu.

Keep the car in P from step 1 to the end.

While it says it is installing, leave it alone: don't switch the car off, and
don't press the reset pinhole. That is the one part of this where the head unit
is part-way through replacing its own files, and cutting it off there can leave
it unable to start. Restarting is safe everywhere else in this list - before the
install there is nothing to interrupt, and HMG-API puts back what it changed if
a later step goes wrong.

Why the stick has to come out at step 4: with it still in, the head unit reads
it again and holds the new files open, so nothing can start them, and the
install waits for the next restart. HMG-API notices this and leaves everything
alone rather than wasting the attempt, so a forgotten stick costs one restart.

If the install fails at step 5, HMG-API says so on the screen. Put the stick
back in within ten minutes: HMG-API copies its log onto it as
HMGAPI-usbentry.log. Send that file with a report at
github.com/Open-HMG/HMG-API/issues. The log is also at
/data/hmgapi/usbentry.log on the head unit (HMG-API's Logs tab doesn't show it).

If nothing shows at all at step 5, the install didn't start, and nothing was
changed. If the stick was still in, take it out and restart the head unit: the
install starts then. On a head unit with NEMESIS, see below.

Only for the cars and firmware HMG-API supports (see the compatibility page).
On a car it doesn't know it stays off and says why; nothing is changed.

NEMESIS: HMG-API is never installed alongside it. On a head unit that has
NEMESIS this stick changes nothing: the install doesn't start, so nothing shows
at step 5. Remove NEMESIS first: if HMG-API older than 1.1.0 is on the head
unit, update it to 1.1.0 before anything else, since the wipe runs its uninstall,
and before 1.1.0 that can stop the head unit from starting
(github.com/Open-HMG/HMG-API/issues/397). Then turn off ADB over USB if it's on
(in NEMESIS Manager, or in the ADB mod): while it's on, the USB port reads no
stick, and after the wipe NEMESIS's switch is gone. Check that the car finds a
stick with music on it. Then NEMESIS Manager: Wipe NEMESIS, restart, and use the
stick.

What it puts on the head unit at step 2, and nothing else:

  /data/local/tmp/MAT/matagent      what installs HMG-API at the next restart
  /data/local/tmp/MAT/matagent.md5  its checksum, checked before anything runs
  /data/local/tmp/MAT/payload.tgz   HMG-API itself, checked before it's used
  /data/app/hmgapi-entry.apk        a small app that starts the one above, once,
                                    and is removed as soon as it has

Nothing goes onto /system until the install itself runs, and every file it
replaces there is backed up first, with HMG-API's uninstall putting the exact
original bytes back.
