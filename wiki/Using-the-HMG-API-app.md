# Using the HMG-API app

Open **HMG-API** from the app menu (or put it on a ★ key).

**No HMG-API tile in the app menu?** The tile and the ★ choice are added by HMG-API's
hooks, so a car without a hook map yet doesn't get them. After an install or update the
app opens once by itself at the first restart (with the car in P); otherwise, over adb:
`adb shell "hmgapid sh 'sh /data/hmgapi/open.sh'"` (it installs the app first if it's
missing).

## The rail and the header

On the left, a rail of icons: **Mods**, **Get mods**, **Settings**, **Car Report** and
**Logs** (Get mods shows how many updates are waiting). At its top is HMG-API's mark, the
logo's H, whose centre light says how HMG-API is doing at a glance:

| Centre light | Meaning |
|---|---|
| 🟢 green | all good |
| 🟡 yellow | changes not applied yet, or a restart needed |
| 🔴 red | a problem: HMG-API's hooks aren't running, or the boot guard turned them off |
| ⭕ hollow | safe mode is on: no mod runs |
| cells lighting in turn | an install, update or uninstall is running |

Over each screen, the header:

- **The screen's name**, HMG-API's version and your car. A map for many cars lists them all, cut
  with "…" when they're too long; Settings, Hook map has the whole list.
- **Status**: whether HMG-API's hooks are on for your car, **In P** or **Not in P** (the gear,
  as HMG-API's P check reads it; nothing on a car that gives no reading), **Safe mode: mods
  off**, **N changes not applied** (switches or settings saved but not applied yet) and
  **Restart needed** (a mod with code was turned on or off, or a setting that takes effect at
  the next start). Ones that don't fit on a narrow screen are left out, never the first;
  **Don't restart: ask for help first** comes before all others.
- **Restart unit** and **Apply changes** (shows what will change, then applies it).

With safe mode on, or after the boot guard turned the hooks off, a banner under the header
says so on every screen, with the way out. After HMG-API undid a change Android didn't start
with, the app opens by itself once, and the banner says which mods were turned off, until you
turn safe mode off or apply a change.

Two more have a banner there, until they're sorted out: **USB port in computer mode** (the car
[reads no USB stick and no phone](Troubleshooting#the-car-reads-no-usb-stick-and-no-phone); its
button is **Set it back**) and **NEMESIS is installed too**
([keep one of the two](Installing-HMG-API#if-the-head-unit-has-nemesis-on-it)).

HMG-API's tile in the app menu shows the same H. While something waits for you (safe mode
on, updates found) its centre is hollow.

**Restart unit** and **Apply changes** don't run while HMG-API is being installed, updated or
uninstalled: try again once that has finished.

## Mods

![Mods](images/mods.png)

Every installed mod as a card with its switch and its state:

| Colour | Meaning |
|---|---|
| 🟢 green | on and running |
| 🟡 yellow | a conflict: two mods replace the same thing, or one says it can't run with the other; turn one off |
| 🔴 red | not running on this car (it needs a hook point your car's map doesn't have yet), a mod it needs is missing or off, or an error. It says why; a [Car Report](Car-Report) helps get a missing hook point added |
| ⚪ grey | off |

Pick a mod to see its switch, its status, how many of the hook points it asks for load on
your car ("12 of 14 here"), what it changes (files, settings, the hotspot), and a row for
each hook point and car command it uses: **Loaded**, **Limited to watch** (your car's map
lets mods only watch that point, so the mod's hook there stays off), **Never runs here** (the
app isn't on your car), **Shared** with another mod. Then its settings, and **View log**
(HMG-API's lines for it and its services' output), **What it changes** and **Remove**. A mod that does more alongside another one lists it there ("Works with …"), with what
it adds and whether that one is on.

When a car command has no answer yet (a mod installed over adb, or after **Forget my answers**),
a line at the top of the list says so ("1 car command is waiting for your OK"); **Answer** asks
for it there.

## Get mods

The catalogue on the left (mods the HMG-API project lists, downloaded over home Wi-Fi), as
cards with a search box and filters (works on this car, all, updates, installed, not
installed); tap a card for everything about it. Updates on the right: newer versions of your
mods and of HMG-API, **Update all** (a mod that can't be updated is left as it is, and the
result says why; the others are updated), and **Check the USB stick** (HMG-API releases and mod
zips in `HMGAPI/updates/` on a USB stick). While you're offline, **Connect to Wi-Fi** connects
to a saved network; with none saved yet, or home Wi-Fi off, it opens **Settings > Wi-Fi**. The
catalogue shows up to three cards per row and the USB list up to two. You can install a
single ZIP on its own. Installs start only with the car in P.

## Settings

![Settings](images/settings.png)

- **Vehicle**: whether mods need your OK for car commands (seat heat, charge door,
  ambient light…), which you give when you install or update a mod ("Apply these
  changes?") or in **Mods**, and **Forget my answers**. Nothing pops up while you drive;
  giving back what a mod took never needs it. When the car counts as parked (for mods that tidy
  up when you leave), the startup notice and ambient light switches.
- **Wi-Fi**: home Wi-Fi (the switch, where it is now, **Connect now** and **Back**, how long it
  stays on when you connect here, and **Move the hotspot** when your network uses the hotspot's
  addresses), and one list of networks: the one you're on, saved ones in range, the others by
  strength, then saved ones out of range. The switch takes effect by itself in a few seconds; it
  only needs applying and a restart when **Make the car's Wi-Fi available** is off. **Scan** looks
  again; with a phone on wireless CarPlay or Android Auto it asks first. Without the second hotspot (below),
  a scan turns the car's Wi-Fi off for about half a minute, and HMG-API only notices a phone that's using it at
  that moment. The page looks by itself when you open it in P only when that doesn't turn the car's Wi-Fi off; else it
  says to tap **Scan**. Tap a new
  network to type its password and connect; tap a saved one to **Connect**, **Change password** or
  **Forget** it. **My network isn't listed** takes a name you type, also a hidden network's.
  Connecting shows how far it is and can be stopped. Typing needs the car in P. The first time home Wi-Fi connects, HMG-API offers
  **Restart now** when the second hotspot (below) waits for a restart. The car's own Wi-Fi switch is
  here too. With the car off but
  its screen still on, home Wi-Fi waits while your phone uses wireless CarPlay or Android Auto,
  or a mod's Reconnect asked for them back, for up to 30 minutes. **Second hotspot
  for wireless CarPlay and Android Auto** keeps home Wi-Fi connected next to projection (ap2
  mode): on by default on tcc803x head units; on others it's off and asks you to confirm before
  turning on, as it isn't tested there yet. **Start it after home Wi-Fi first connects** (off by
  default) makes it wait while you set up home Wi-Fi, then start with the next restart; until then
  the car's own hotspot is used. A line under the switch says when the second hotspot still waits,
  with **Restart now** when that's all it takes. **Your hotspot (ap2 mode)** starts and stops your
  own hotspot and shows the key HMG-API made for it
  ([ap2 mode](https://github.com/Open-HMG/HMG-API/blob/main/docs/wifi-ap2.md)).
- **Phone projection**: what mods change in Android Auto and CarPlay.
- **Updates**: the automatic check when home Wi-Fi connects, downloading mod updates ahead,
  the car's own over-the-air updates (blocked by default, so an update can't replace what
  HMG-API and your mods depend on; USB and dealer updates still work), and the USB stick.
- **Hook map**: your car's map, a check of it, mapping your car from its own software,
  and trying maps that haven't been checked on a car yet.
- **Safety**: safe mode, every mod off at once without removing anything (no mod's hooks,
  services, apps or network rules), to see whether a mod is behind a problem. HMG-API and
  the app stay on; the header says "Safe mode: mods off" while it's on. HMG-API turns it
  on by itself if Android keeps failing to start with mods. See
  [Troubleshooting](Troubleshooting#stuck-on-the-boot-animation-no-home-screen-or-an-app-keeps-crashing).
  Below it, the boot guard's state (with **Reset and restart** when it has turned the hooks
  off), and the car's safety functions no mod may touch (the rear camera, 360 view and
  guide lines, the emergency call): there's no switch for those.
- **Recovery stick**: **Make a recovery stick** copies this head unit's own stock `app_process`
  to `HMGAPI-RESCUE/` on every USB stick plugged in. If the head unit ever stops at the logo
  because HMG-API's copy of that file was lost, plug the stick in and switch the car on.
- **Uninstall**: **Uninstall HMG-API…** puts every change back to stock and removes HMG-API,
  this app too ("Also delete my mods and settings" deletes HMG-API's data as well). Restart
  the head unit once it's done.
- **About**.

## Car Report

![Car Report](images/report.png)

See [Car Report](Car-Report).

## Logs

![Logs](images/logs.png)

HMG-API's log since the head unit started: everything, HMG-API itself, mods, or only
warnings and errors.

## Apply changes: the plan

Switching a mod on or off and changing its settings are saved at once, and many mods
pick the change up right away. Anything that changes files waits for **Apply
changes**, which first shows what will change, grouped: warnings, mod updates, system
files, settings, hook limits, network and notes. The first check after adding mods can take
several minutes; **Hide** lets you use the app meanwhile, and the result shows when it's done.
Nothing in the car changes before you confirm. In the engine's own words (adb, `hmgapid
engine plan`), for example:

```
app      dev.example.player (app/Player.apk) [player]
service  dashcam/recorder as root, at boot, restarted if it stops [dashcam]
vehicle  reads gear.park, speed [dashcam]
vehicle  may charge_door (gear in P; once every 5 s) [chargeport]
button   map hold (instead of the car's) -> tells its app dev.example.OPEN_DOOR [chargeport]
panel    "Battery" (dev.example/.BatteryWidget) in the side panel [battery]
projection Android Auto density 200 [aadpi]
```

`problem` lines are things HMG-API won't do, with the reason. Nothing else is
affected. If the plan says a restart is needed, the app offers it.
