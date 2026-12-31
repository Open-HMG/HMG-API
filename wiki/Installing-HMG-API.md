# Installing HMG-API

HMG-API installs from a USB stick. No computer, no ADB, no Engineering Mode, and
nothing has to be on the head unit first.

Takes about 15 minutes, most of it waiting. Park the car, keep it in P, and leave it
switched on until the end. [Uninstalling](Uninstalling) puts every file back exactly
as it was.

**Download** `hmgapi-<version>.img.xz` from the
[Releases](https://github.com/Open-HMG/HMG-API/releases) page, about 2 MB. It's the one file
you need, for installing and for updating. (`hmgapi-<version>-update.zip` beside it is what the
app downloads by itself; you don't need it.) 2.0.0-beta.1 and older have only a zip: see
[Or copy the files](#or-copy-the-files).

**Put the car in P first, and keep it there until the install is done and the head unit
has restarted.** Shifting into reverse while an install runs can cut it off half done.
Once HMG-API is installed it checks the gear itself: restarts, applying changes and
updates only start in P (on a car that gives no gear reading, the app asks you first).
Uninstalling always runs, so you can always get back to stock.

## Put it on a stick

The download is a whole USB stick in one file. A USB image writer puts it on yours, with the
right format, so there's nothing to format, unpack or copy. Use a stick of 1 GB or more.

> **This erases everything on the stick.** Pick the right drive in the writer, and unplug other
> USB drives first if you're not sure which one it is.

1. Get a USB image writer: [Rufus](https://rufus.ie) (Windows),
   [balenaEtcher](https://etcher.io) or
   [USBImager](https://gitlab.com/bztsrc/usbimager) (Windows, Mac, Linux).
2. Choose `hmgapi-<version>.img.xz` as it is, then your stick, and start. If the writer
   doesn't take it or stops partway, unpack it once with [7-Zip](https://www.7-zip.org) (on a
   Mac, double-click it) and choose the `.img`.
3. Unplug the stick and plug it back in. It should have `README.txt` and many files named
   `new_system_package_…` on it. If the computer offers to format the stick, say no and write it
   again.

The stick then shows as about 450 MB, whatever its real size. To use all of it for something
else later, give it a new partition: in Rufus choose *Boot selection* **Non bootable** and
start, or erase the stick itself in Mac's Disk Utility.

A stick with HMG-API's recovery copy on it (the `HMGAPI-RESCUE` folder) loses that when you
write it. Step 6 below puts it back.

### Or copy the files

`hmgapi-<version>.7z` has the same files, for copying by hand. An up-to-date Windows 11 unpacks
it by itself: right-click it, then **Extract All…**. On Windows 10, use
[7-Zip](https://www.7-zip.org). On a Mac, double-click it, or use [Keka](https://www.keka.io) if
that doesn't open it.
Don't unpack the `new_system_package_….tar` files inside: the car reads those as they are.
For 2.0.0-beta.1 and older, unzip `hmgapi-<version>.zip` instead.

Put the files onto the top level of an **empty** USB stick formatted as **exFAT** with a
**Master Boot Record (MBR)** partition table:

- **Windows:** in File Explorer, right-click the stick, **Format…**, *File system*
  **exFAT**, **Quick Format**, **Start**. Windows keeps the stick's partition table,
  which is MBR on almost every stick.
- **Mac:** **Disk Utility**, **View > Show All Devices**, select the stick itself, **Erase**,
  *Format* **ExFAT**, *Scheme* **Master Boot Record**. The default scheme (GUID) is not
  read.
- NTFS and the Mac formats (Mac OS Extended, APFS) are not read.

Use an empty stick, and don't reuse one that has a car software update on it. If a
manufacturer update file is still there, the head unit reads that instead and never
looks at HMG-API's files. On some cars a leftover update file can also offer to
update the car's own control units, which is not something this stick should ever be
able to start. Delete anything else first — a file whose name starts with `G5W_`
especially.

## Install it

With the car in P:

1. **Put the stick into the head unit's USB port.**

2. **Restart the head unit, with the stick left in.** Wait about three minutes.

   Why the restart: on some cars, the US Ioniq 6 among them, the head unit reads the
   stick only if it is in the port while the head unit starts. Put into a head unit
   that is already running, the stick is ignored there — no error, no message,
   nothing. Other cars read it either way, but a restart with the stick in works on
   every car, so that is the one way given here.

   Most of these cars switch the head unit on as soon as you unlock the car or open a
   door, so by the time you can reach the USB port it is already running. Restarting
   it with the stick in is the easy way round that:

   - If your car has a **reset pinhole** (a pin-sized hole in the dash near the
     screen — check the owner's manual, it is not on every car), press it with a
     straightened paperclip. The screen goes black and comes back.
   - Otherwise switch the car off, open the driver's door, wait for the screen to go
     dark, then switch the car on again.

   While the head unit reads the stick, it may say that it is reading the USB stick,
   and then that no update files were found. **That is expected:** HMG-API isn't a
   car software update, so the head unit's own update has nothing to do. Give it about
   three minutes. Nothing on the head unit has been changed yet.

   The head unit also writes `HMGAPI-usbentry-ready.txt` onto the stick. If that file
   isn't there, the head unit didn't read the stick: leave the stick in and restart
   once more, the same way. Taking it out and putting it back into a running unit
   will not work. Nothing has been changed, so a retry costs nothing but the restart.

   Still no file after a few restarts? If the car doesn't find a stick with music on it
   either, the USB port may be in computer mode: see
   [Troubleshooting](Troubleshooting#the-car-reads-no-usb-stick-and-no-phone). Otherwise
   your car may not read this stick yet: it isn't confirmed on every car
   ([#468](https://github.com/Open-HMG/HMG-API/issues/468)). Use the
   [Engineering Mode stick](Installing-with-Engineering-Mode) instead, and tell us your
   car in #468.

3. **Take the stick out.** Leave it out — with it still in, the head unit reads it
   again and holds the new files open, and the install waits for another restart.

4. **Restart the head unit again**, either way from step 2.

5. **Wait about two minutes after the screen comes up.** HMG-API installs and shows
   its progress on the screen: the step it is on, and the result. Leave it alone
   while it says it is installing — don't switch the car off and don't press the
   reset pinhole. That is the one moment the head unit is part-way through replacing
   its own files.

6. **Put the stick back in for a minute** when it says it is installed. HMG-API puts
   a recovery copy on it (the `HMGAPI-RESCUE` folder) and says when it's done. Take
   the stick out and keep it, with the folder on it: if HMG-API's start file on the
   head unit is ever damaged so that the screen never comes up, putting this stick in
   lets the head unit start again. You can skip this step: **HMG-API → Settings →
   Recovery stick** makes one later.

7. **Restart the head unit once more.** HMG-API is then on, and its tile is in the
   app menu.

If the install fails at step 5, HMG-API says so on the screen. Put the stick back in
**within ten minutes**: HMG-API copies its log onto it as `HMGAPI-usbentry.log`. Send
that file with a report at [Issues](https://github.com/Open-HMG/HMG-API/issues). The
log is also at `/data/hmgapi/usbentry.log` on the head unit (HMG-API's **Logs** tab
doesn't show it).

If **nothing shows at all** at step 5, the install didn't start, and nothing was
changed. If the stick was still in, take it out and restart the head unit: the install
starts then. On a head unit with NEMESIS, see below.

## If the head unit has NEMESIS on it

HMG-API is never installed alongside NEMESIS: the two change the same core files, and
keeping both has been behind the worst failures we've seen. The stick changes nothing
on a head unit that has NEMESIS: the install doesn't start, so nothing shows at step 5.

Remove NEMESIS first, then install HMG-API, in that order and with a restart in
between. That way anything NEMESIS's removal leaves behind shows up before HMG-API is
installed, and isn't mixed up with the install:

1. **Turn off ADB over USB**, if it's on: in NEMESIS Manager (**ADB over USB**), or in the ADB
   mod if you have it. While it's on, the USB port is in computer mode and reads no stick, so the
   install stick can't work, and once NEMESIS is gone its switch is gone too. Then plug in
   any USB stick with music on it and check that the car finds it.
2. **NEMESIS Manager → Wipe NEMESIS.**
3. **Restart the head unit** once, and let it start fully.
4. **Install HMG-API with the stick**, from step 1 of [Install it](#install-it).

**Wiped already, and the car reads no stick and no phone?** The port may still be in computer
mode: see [Troubleshooting](Troubleshooting#the-car-reads-no-usb-stick-and-no-phone).

The same goes for a head unit with **HMG-API 1.x and NEMESIS** together: HMG-API 2.0
doesn't update it while NEMESIS is there. Wipe NEMESIS and restart first. The wipe
uninstalls HMG-API 1.x too, and the stick then installs HMG-API 2.0 fresh. Afterwards,
check **HMG-API → Mods** and get any mod that's missing again from **Get mods**.

**NEMESIS installed after HMG-API 2.0:** from the next start on, a banner under the app's
header says **NEMESIS is installed too**; tap **What to do** for the two ways out. HMG-API
changes nothing by itself, but it can't be updated until one of the two is gone. To keep
HMG-API: **NEMESIS Manager → Wipe NEMESIS**. To keep NEMESIS: **HMG-API → Settings →
Uninstall**. Restart the head unit afterwards.

> [!WARNING]
> **HMG-API older than 1.1.0 with NEMESIS 1.17?** Update HMG-API to
> [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) *before* the wipe.
> The wipe runs HMG-API's own uninstall, and before 1.1.0 that uninstall can leave a
> head unit that doesn't start Android
> ([#397](https://github.com/Open-HMG/HMG-API/issues/397)).

**The stick also stops when NEMESIS's removal didn't finish:** LivePatch's links into
`/data` still on the head unit (a restart after the wipe takes them down).
`HMGAPI/install.log` on the stick names the first one; open an issue at
[Issues](https://github.com/Open-HMG/HMG-API/issues) with that line. Two things a wipe can
leave don't stop it, because nothing runs them without NEMESIS, so `install.log` only notes
them: `/system/bin/app_process.real` (a wipe leaves it when LivePatch's script wasn't at
`app_process`; HMG-API checks it like `app_process`, and its uninstall puts it back as it
was), and NEMESIS's own folder, `/data/nemesis`.

> [!CAUTION]
> **If the stick or HMG-API's progress screen says "don't restart the head unit"**, an older HMG-API's uninstall has
> already run under NEMESIS and the head unit may not start again after a restart
> ([#397](https://github.com/Open-HMG/HMG-API/issues/397)). The stick doesn't restart it, and
> you shouldn't either. Install
> [HMG-API 1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) first, which
> repairs it, then Wipe NEMESIS, restart, and use this stick. If the toast doesn't mention
> 1.1.0 (no NEMESIS on the unit, or another cause), open an issue at
> [Issues](https://github.com/Open-HMG/HMG-API/issues) with the stick's log
> (`HMGAPI/install.log`, or `HMGAPI-usbentry.log`) before any restart. The same goes when
> the progress screen says it after an install or uninstall: it has no **Restart now** button then.

**A mod you only have as a NEMESIS package download:** see
[Installing and removing mods](Installing-and-removing-mods#a-mod-you-have-as-a-nemesis-package).

## After installing

Open **HMG-API** from the app menu (or put it on a ★ key). The bar at the top says
whether HMG-API's hooks are on for your car:

- **Hooks on**: everything works. Add mods
  ([Installing and removing mods](Installing-and-removing-mods)).
- **Hooks off for this car**: HMG-API still works (mods' files, settings, apps and
  services), but mods that change the car's own apps wait for your car's hook map.
  Make a [Car Report](Car-Report) and send it: that's what's needed to add your car.

**No HMG-API tile in the app menu?** The tile and the ★ choice are added by HMG-API's
hooks, so a car without a hook map yet doesn't get them. HMG-API opens its own app
once after an install, so you should see it then; if you need it again later and have
no tile, a Car Report is the way to get your car's map added.

**Wi-Fi is made available for mods.** On every head unit with Wi-Fi, HMG-API turns on the
car's Wi-Fi hotspot feature (some cars ship with it off, so they never offer Wi-Fi) and makes
the car's own Wi-Fi client available. HMG-API doesn't switch the radio on: you, home Wi-Fi or
a mod do, and a wireless CarPlay and Android Auto mod brings its hotspot up at start. On the
older Hyundai and Kia software the car turns its Wi-Fi client back on if it was still on
before a restart. Uninstalling puts both back as they were. To keep Wi-Fi as
the car had it, turn off **HMG-API → Settings → Wi-Fi → Make the car's Wi-Fi available**
(then apply and restart); mods that need Wi-Fi may then not work.

A USB stick left in the port can start wired Android Auto and keep wireless from
connecting, so keep it out once you're done.

## Updating later

Updates come through the app: **HMG-API → Mods → Updates**, over home Wi-Fi. They keep
your mods and settings, and show the same progress screen. Without home Wi-Fi in reach of
the car, use a stick:

- **With the app:** put the new release's `hmgapi-<version>-update.zip` in an
  `HMGAPI/updates/` folder on a stick, plug it in, and tap **Check the USB stick** in Updates.
  A stick made for an install works too: it has the same file on it.
- **Without the app:** follow the install steps above with the new release's stick: they
  update an installed HMG-API the same way.

An update puts in only HMG-API's own changes. Changes you made and haven't applied yet (a mod
installed, removed or turned off, a setting) wait for you: the progress screen's last line, and
a line near the end of the install log, say how many and whose, and why a mod can't apply when
that's the reason. Open HMG-API and tap **Apply changes** with the car in P, then restart if it asks.
A first install, one over 1.x, or one after a firmware update applies everything, and so does
the next install after one whose apply didn't go through.

**Take the stick out before the restart that finishes the update.** Left in, the head unit
reads the whole stick again as it starts, and that start only says HMG-API is already
installed.

The full stick also repairs a head unit whose system files a firmware update removed.

Mods aren't on the stick: get them from **Get mods**, or put a mod's own release zip in
`HMGAPI/updates/` on the stick ([Installing and removing mods](Installing-and-removing-mods)).
