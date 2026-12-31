HMG-API @VERSION@ - uninstalling with a USB stick
=================================================

For a head unit with HMG-API on it, when the HMG-API app won't open and ADB isn't
on. It works the way the install stick does: the head unit's own update software
reads the stick, and HMG-API's uninstall runs at the restart after that. If the
app works, use it instead: HMG-API > Settings > Uninstall.

Every file and setting HMG-API or its mods changed goes back to stock. HMG-API's
data (mods, settings, backups) stays in /data/hmgapi, so installing again later
picks up where you left off.

If you wrote this stick from the .img.xz download, it's ready: go to step 1.

If you unpacked the .tar.xz, copy everything in this folder to the top level of an
empty USB stick formatted as exFAT, with a Master Boot Record (MBR) partition
table, as for the install stick. Don't reuse a stick with a car software update on it, and don't put the
install stick's files on the same stick: delete everything else first.

Then, with the car in P:

  1. Put the stick into the head unit's USB port.

  2. Restart the head unit with the stick left in (the reset pinhole, or switch
     the car off, open the driver's door, wait for the screen to go dark, and
     switch it on again). Wait about three minutes. A message that no update
     files were found is expected. The head unit writes
     HMGAPI-usbentry-ready.txt onto the stick; if that file isn't there, leave
     the stick in and restart once more. Still nothing? With ADB over USB on, the
     USB port reads no stick: turn it off where it was turned on (HMG-API's ADB
     mod, NEMESIS Manager or Engineering Mode).

  3. Take the stick out. Leave it out.

  4. Restart the head unit again, in P.

  5. Wait about two minutes after the screen comes up. HMG-API says
     "uninstalling", then "HMG-API is uninstalled".

  6. Restart the head unit once more, in P. It's stock again.

If a message says "don't restart the head unit", don't: ask for help at
github.com/Open-HMG/HMG-API first. If the uninstall fails, put a USB stick in
within ten minutes: HMG-API copies its log onto it as HMGAPI-usbentry.log. Send
that file with a report at github.com/Open-HMG/HMG-API/issues.

NEMESIS: on a head unit that has NEMESIS this stick changes nothing. If HMG-API
is older than 1.1.0, update it to 1.1.0 first: an older one's uninstall can stop
the head unit from starting (github.com/Open-HMG/HMG-API/issues/397). Then use
NEMESIS Manager: Wipe NEMESIS, and restart.

What it puts on the head unit at step 2, as the install stick does, and removes
again when it's done:

  /data/local/tmp/MAT/matagent      what runs the uninstall at the next restart
  /data/local/tmp/MAT/matagent.md5  its checksum, checked before anything runs
  /data/local/tmp/MAT/payload.tgz   this release's uninstaller, used when the
                                    head unit's own is missing or older
  /data/app/hmgapi-entry.apk        a small app that starts the one above, once,
                                    and is removed as soon as it has
