# Troubleshooting

## Stuck on the boot animation, no home screen, or an app keeps crashing

Most of what follows works without the car's screen, over adb. **Turn adb on before you
need it**, while everything works: the [adb mod](Community-mods) (or NEMESIS's Enable ADB),
then check from a computer that `adb shell hmgapid ping` answers `ok`. adb keeps working
when Android doesn't start (adbd runs before it), and it doesn't ask for keys. While adb
over USB is on, the USB port is in computer mode and
[doesn't read sticks or phones](#the-car-reads-no-usb-stick-and-no-phone).

**1. Safe mode: every mod off, nothing removed.** No mod's hooks, services (the ones that
start at boot too), apps or network rules; HMG-API and its app stay on, so you can turn
it off again. adb stays reachable: the adb mod's rule for adb over the hotspot is the one
network rule kept. The mods' changes to system files stay as they are when you turn it on
(when the boot guard does, see [below](#the-last-change-is-undone)).

```
adb shell "hmgapid engine safe on"
```
```
adb shell "hmgapid reboot"
```

Services, apps and network rules stop within seconds; the hooks after the restart, and so do
the programs mods run in place of stock ones (but adb's). If the
engine can't run at all, the file does the same:
`adb shell "hmgapid sh ': > /data/hmgapi/SAFE'"`. With the screen: HMG-API → Settings →
Safe mode. HMG-API also turns safe mode on by itself when Android fails to start several
times in a row (see [The head unit restarted over and over](#the-head-unit-restarted-over-and-over)).

If the head unit starts normally in safe mode, a mod is the cause: turn off the one you
added or changed last (Mods tab, or `adb shell "hmgapid disable <id>"`), then turn safe
mode off and restart:

```
adb shell "hmgapid engine safe off"
```

Turning it off also resets the boot guard's counters, so HMG-API's hooks get another try.

**If the last change to system files is the cause** and HMG-API hasn't undone it yet (see
[below](#the-last-change-is-undone)), this puts the files back as they were at the last good
start and turns off the mods that changed them. It works when nothing of Android runs:

```
adb shell "hmgapid sh 'sh /data/hmgapi/boot.sh undo'"
```

then, in P, `adb shell "hmgapid reboot --gear-unknown-ok"` (with Android down it can't read the
gear). If the power goes while it runs, HMG-API finishes it at the next start and restarts once
more, in P.

**2. Only the hooks off** (HMG-API's own too: no tile, no ★ choice, no update block):

```
adb shell "hmgapid sh ': > /data/hmgapi/hook/disable'"
```

then restart. Back on: `adb shell "hmgapid sh 'rm /data/hmgapi/hook/disable'"`. Installing
HMG-API again, from any stick, turns them back on too. This leaves mods' services, apps and
network rules running; use safe mode first.

**`hmgapid: not running`?** HMG-API's daemon didn't start. Use NEMESIS's root instead (a
copy of its tool, so it goes through NEMESIS's daemon):

```
adb shell "cp /system/xbin/nemesis /data/local/tmp/nemesis-d"
```
```
adb shell "/data/local/tmp/nemesis-d root -c ': > /data/hmgapi/SAFE'"
```

**A USB stick can't do this.** The stick is mounted by Android (its storage service asks
for the mount once Android is up), so a file on it would only be seen after Android has
started: too late for a head unit stuck on the boot animation. The steering-wheel keys are read by
Android too. Without adb, the boot guard is what turns safe mode on.

**`/data` full.** Apps stop, settings don't save, the car's own apps crash. See how full it is:

```
adb shell df /data
```
```
adb shell "hmgapid sh 'du -s /data/hmgapi/* /data/hmgapi/logs/*'"
```

HMG-API keeps each mod service's log at 256 KB (and a `.1`) while it runs, at most 256 KB
of output a minute, and its own log the same way. Releases before 1.1.0 only checked a log
when its service started, so a service that logged in a loop could fill `/data`. Stop it
(`adb shell "hmgapid disable <id>"`, or safe mode), then empty its log:
`adb shell "hmgapid sh ': > /data/hmgapi/logs/<id>/<name>.log; rm -f /data/hmgapi/logs/<id>/*.1'"`.
Car Reports and problem logs are in `/data/hmgapi/public/reports/` (the newest 5 and 3 are
kept); `adb pull` them first if you still need them. `hmgapid.log` grew without a limit
before 2.0; 2.0 keeps it at 256 KB (and a `.1`), and empties one that grew past that.

**Back to stock.** Uninstall over adb, no screen needed:
`adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"`.
Every file HMG-API or its mods changed goes back to the stock bytes. A few steps need
Android up (the HMG-API app and the mods' apps out, the ★ keys back); with Android down
those are skipped. If it stops with a FAIL line:
[When the uninstall stops](Uninstalling#when-the-uninstall-stops).

## The install didn't work

**No `HMGAPI-usbentry-ready.txt` on the stick after step 1:** the head unit didn't read it, and
nothing was changed. Leave the stick in and restart the head unit again; on some cars, putting it
into a running head unit does nothing. Still no file:

- Write the stick again, or check that it's exFAT with an MBR partition table and has nothing else
  on it.
- Try a stick with music on it. If the car doesn't find that either, see
  [The car reads no USB stick and no phone](#the-car-reads-no-usb-stick-and-no-phone).
- Your car may not read this stick yet. Use the
  [Engineering Mode stick](Installing-with-Engineering-Mode), and tell us your car in
  [#468](https://github.com/Open-HMG/HMG-API/issues/468).

**The file is there, but nothing shows after the second restart:** nothing was changed. If the
stick was still in, take it out and restart again. If NEMESIS is on the head unit, HMG-API doesn't
install: see [If the head unit has NEMESIS on it](Installing-HMG-API#if-the-head-unit-has-nemesis-on-it).

**It says the install failed:** put the stick back in within ten minutes. HMG-API copies its log
onto it as `HMGAPI-usbentry.log`; send that with an
[issue](https://github.com/Open-HMG/HMG-API/issues). If the screen says not to restart the head
unit, don't.

**It says something NEMESIS's removal leaves is still there:** restart once more after the wipe and
try again. If it still says so, open an issue with the log.

**The stick now shows as about 450 MB:** that's the size of the image. To get the rest back, in Rufus
choose *Boot selection* **Non bootable** and start, or erase the stick in Mac's Disk Utility.

## The HMG-API app isn't there, or there's no tile for it

- **No tile, no ★ choice:** those come from HMG-API's hooks, which need your car's hook
  map. After an install or update the app opens once by itself at the first restart
  (with the car in P). If the tile was there before, the boot guard may have turned the hooks
  off: see [The hooks are off](#the-hooks-are-off). Installing the same release again with the
  USB stick opens the app too (your mods stay).
  Over adb: `adb shell "hmgapid sh 'sh /data/hmgapi/open.sh'"`.
- **The app didn't install** (a message says so; `/data/hmgapi/install.log` has the
  reason): restart the head unit and HMG-API tries again. The adb command above also
  installs it first and then opens it.

## After a firmware update: "HMG-API's system files are gone", or uninstall fails

A firmware update from the Navigation Updater (USB) puts the head unit's system files
back to stock. HMG-API's own files and the mods' changes to system files go with it;
HMG-API's data (mods, settings) stays. (An update over the air doesn't install on a changed
system: see [Updating the head unit software](Updating-the-head-unit-software).)

- **To keep using HMG-API:** install it again with the USB stick. It notices the update, drops
  its backups of the old firmware and starts from the new firmware's files; your mods
  apply again on them (each one's own checks say if it supports the new firmware).
- **To remove it:** uninstall it as usual ([Uninstalling](Uninstalling)).

1.0.2 and 1.1.0-beta.1 can't uninstall after a firmware update (NEMESIS says
"Operation failed"): install HMG-API 1.1.0 or newer over it first, then uninstall
it if you want to.

## After a factory reset: a mod won't apply, or "maybe not stock"

A factory reset deletes HMG-API's stock copies and its list of changed system files, but not
the changes themselves. What to do: [Uninstalling](Uninstalling#after-a-factory-reset).

## The top bar says "Hooks off for this car"

HMG-API still works; only the parts of mods that change the car's own apps wait.
- **No hook map for this car or software:** make a [Car Report](Car-Report), or try
  Settings → Hook map → "Map this car from its files".
- **The map isn't checked on this car yet:** Settings → Hook map → "Check the map on
  this car", then restart.

## A mod is red

It doesn't run on your car; the Mods tab says why. Usually a hook point your car's
map doesn't have yet: make a [Car Report](Car-Report).

## A mod's car command does nothing

A mod's car commands need your OK. HMG-API asks when you install or update the mod
(in "Apply these changes?"); a mod installed over adb hasn't been asked. Open **Mods**,
pick the mod, and switch its commands on under "Hook points and car commands".

## The head unit restarted over and over

HMG-API's boot guard steps in by itself when either happens:

- Android has to start again three times in one boot of the head unit with
  HMG-API's hooks: it crashed or hung each time. Any time counts, not only while
  it starts: a phone connecting, CarPlay starting, an hour into a drive. Once
  Android has stayed up an hour, the count starts again, so crashes days apart
  don't add up.
- Six starts in a row with the hooks don't get to the home screen (the head unit
  restarted or was switched off before, or it hung on a black screen).

A start counts as good once the home screen has been up for 30 seconds. A hang
before Android gets going (no system server after two minutes) is stopped and
counts as a failed start.

The first time, it turns **safe mode** on: no mod runs, and HMG-API's own hooks
(its tile, its ★ choice) get one more try. The top bar says "Safe mode: mods off".
Turn off or remove the mod you added or changed last, then turn safe mode off
(Settings → Safety) and restart; that resets the boot guard too. Over adb:

```
adb shell "hmgapid engine safe off"
```

### The last change is undone

Safe mode turns mods off but doesn't touch system files. So when the boot guard steps in and
mods changed system files since the last good start, HMG-API also puts those files back as
they were then, and turns off the mods that changed them. It restarts once more when the car
is parked. After that restart the app opens by itself, once, with the car in P. A banner in it
says which mods, until you turn safe mode off or apply a change; `adb shell "hmgapid engine
status"` says it too. Several applies since the last good start are undone together, as Android
never started with any of them.

If HMG-API can't read the car's gear, it doesn't restart by itself. After 10 minutes the app
opens without the restart if the car's own system says P; restart the head unit from it. If
nothing says P, no message comes up: restart the head unit yourself with the car parked. The app
then opens at the first start that can read P.

Something else may have been the cause. To try a mod again, turn it on in Mods and apply. If
Android fails again, that change is undone again, also when you left safe mode on: the undo sets
the boot guard's counters back to 0.

HMG-API keeps the files it replaced until Android has started and stayed up for two minutes,
in a start after the one you applied in. It doesn't undo by itself:

- a crash that begins later than that: turn the mod off yourself
- a file the unit needs before Android begins to start: nothing counts failed starts then
- mods' Android settings: these stay until your next apply
- anything while HMG-API's hooks are off, as nothing counts failed starts then (an apply warns
  about it): use the adb command [above](#stuck-on-the-boot-animation-no-home-screen-or-an-app-keeps-crashing)
- anything after a firmware update, which already replaced the system files

### The hooks are off

If Android still fails in safe mode, the guard turns HMG-API's hooks off too, and
they stay off through restarts until you reset it. HMG-API's tile and ★ choice are gone
then, so with the car in P the app opens by itself, once (and once more if the head unit then
restarts by itself to finish putting back an unfinished apply). It says "Hooks off: boot
guard" at the top; tap it (or **What happened**) to see which limit was reached, then **Reset
and restart**. If the app can't open (the car's gear can't be read, for one), a message on the
screen says so instead.

**If you closed the app without resetting it**, install the same release (or a newer one)
again with either USB stick: it resets the guard, and your mods, settings and safe mode stay
as they are. For 2.0.0-beta.1 and older, use the [Engineering Mode](Installing-with-Engineering-Mode)
stick: the other one only said that HMG-API was already installed. While adb over USB is on, the
port reads no stick: use the adb command below, or turn adb over USB off first. With NEMESIS on
the head unit the install is refused: wipe NEMESIS and restart first. Over adb:

```
adb shell hmgapid engine boot-guard reset
```

and restart the head unit. Turning safe mode off resets the guard too. A
[Car Report](Car-Report) helps find which mod.

The guard keeps its count of failed starts in a file. If that file is empty or damaged (power
lost while it was written, a full `/data`), it can't tell and keeps the hooks off too: the app
opens the same way, says that the count can't be read, and the same reset puts it right.

Releases before 1.1.0 have no safe mode: reset the counter by reinstalling HMG-API, or
`adb shell "hmgapid sh 'echo 0 > /data/hmgapi/hook/starts; rm -f /data/hmgapi/hook/boot'"`.

## A mod isn't doing anything

- Is it switched on, and did you **Apply changes**?
- Look at the plan for a `problem` line about it.
- Its log: the Mods tab, or the Logs tab.

## Apply says a mod's file "can't be read", "is empty" or "is all zeros"

The mod's files were damaged, most likely by the head unit losing power soon after the mod
was installed (older HMG-API versions allowed that). Nothing is changed until it's sorted
out. Install the same mod again and tap **Apply changes**. If the catalogue shows it as
installed, so there's no Install button, or HMG-API says the files no longer say whose it
is, tap **Remove** under the mod first (its settings are kept), then install it. To apply
the other mods without it, turn it off.

If it's the mod's *saved settings* that can't be read, installing it again doesn't help:
turn the mod off, or delete the file the message names (in `/data/hmgapi`) over adb. The
mod's settings then go back to their defaults.

## Android Auto won't connect wirelessly with a USB stick in

A stick in the port can make the head unit start wired Android Auto and refuse
wireless until it times out. Take the stick out; if it stays stuck, restart the head
unit.

## The car reads no USB stick and no phone

With adb over USB on, the USB port is in computer mode: the car reads no USB stick and no
phone plugged into it, so no HMG-API stick works and wired CarPlay and Android Auto don't
start. The setting stays until something puts it back, also after the program that turned
it on is gone.

- **With the ADB mod on:** turn off its **ADB over USB**, then apply.
- **With HMG-API, and not the ADB mod's doing:** a banner under the app's header
  says **USB port in computer mode**. Tap **Set it back** there, and once more to confirm. With
  **What to do** instead, HMG-API can't put it back on your car: tap it to see where you can.
  Over adb: `adb shell hmgapid engine usb-port` shows the port's mode on its `now` line (`host,adb`
  is the car's own, `adb` is computer mode), and `adb shell hmgapid engine usb-port reset` puts it back; an adb
  connection ends with it.
- **With NEMESIS:** turn off **ADB over USB** in NEMESIS Manager. Do it before a Wipe NEMESIS.
- **With neither on the head unit any more:** turn adb over USB off in Engineering Mode's ADB
  settings. Many cars don't show them. Then make a [Car Report](Car-Report) and
  [open an issue](https://github.com/Open-HMG/HMG-API/issues/new/choose) with it.

Unplug the stick or phone and plug it in again afterwards, and restart the head unit if it
still isn't read. A [Car Report](Car-Report) has the setting too, on its **USB port** line.

## NEMESIS Manager shows hmgapi/boot as "stopped" (HMG-API 1.x)

That's normal. `hmgapi/boot` (Services) starts HMG-API when NEMESIS starts, then
exits; HMG-API keeps running in its own daemon. Start and Stop there change
nothing: HMG-API starts once per restart, from whichever comes first, this or its
own boot hook.

## NEMESIS says "daemon not running" for a minute or two after a restart (HMG-API 1.x)

That was HMG-API 1.0.0 and 1.0.1 holding up NEMESIS's start. Update HMG-API to
1.0.2 or newer.

## Sending a report

Make a [Car Report](Car-Report) and open an issue ([Getting help](Getting-help)).
