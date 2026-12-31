# Changelog

## Unreleased

## 2.0.0-beta.2 (2026-12-31)

- **One more trusted mod author:** AwsomeFox (Car Sound).
- **A second chance to restore Android settings after an interrupted Apply.** If Android
  finishes starting before its settings are available, HMG-API now tries again a minute
  later, even when no apps are waiting to restart. Tested off-car only.
- **Show pre-releases (Settings > Updates).** Turn it on and Get mods lists the mods' betas,
  marked "(pre-release)", alongside HMG-API's own betas in Updates. The betas come from the
  catalogue's new `catalog/prerelease/` folder (`tools/catalog.py add --prerelease`). With the
  switch off, only final releases are shown, but a mod you're already testing a beta of still
  gets that version's next betas and then its final. A catalogue beta that can't go in never
  hides the final that can. Older HMG-API releases never read the folder.
  Off-car only.
- **Home Wi-Fi no longer cuts the car's own mobile data.** While home Wi-Fi was switched on
  (joined or not, parked or driving), a firewall rule meant only for mods dropped everything the
  car itself sent over IPv4 mobile data, so Bluelink, Kia Connect and Genesis Connected
  Services, live traffic and charger data stopped working. These head units' kernels match every
  packet there, not just the mods'. Mods are still kept off mobile data. Checked on a US
  Ioniq 5 (260903): Bluelink works with home Wi-Fi on.
- **Car Reports show more of the network.** They now include the `nat` and `mangle` firewall
  counters (only `filter`'s before), the network summary says how many packets HMG-API's own
  rules dropped or refused (per table and chain, and which tables couldn't be read), and the
  end of the Wi-Fi keeper's log goes in, without network names, IP addresses, dates or clock
  times. Beta 1's rule that cut the car's own mobile data while home Wi-Fi was on (#702) was
  in `mangle`: a report showed the rule, but not how many packets it dropped. Off-car only.
- **The Logs tab shows what HMG-API does, not only what went wrong.** HMG-API's Wi-Fi keeper
  (home Wi-Fi, the second hotspot), network keeper and hmgapid (services started, exited or
  given up, requests refused, mods turned on or off, settings saved) now write their lines to
  HMG-API's log too, and the engine says what it installed, removed, applied or changed
  (setting names, never their values). The Logs tab has Wi-Fi, Network and Services filters,
  and says so at the top when the log keeper isn't running, the reason a log can look empty.
  The Car Report and the problem log show the log keeper's state and the same warnings from
  hmgapid as the Logs tab, and keep network names out of the Wi-Fi keeper's lines; the Car
  Report leaves out both keepers' times too. What a hotspot start says of itself (home Wi-Fi
  moved to 5 GHz, back to the car's own hotspot) is in the log once, no longer a second time
  inside the keeper's line about that start. Off-car only.

## 2.0.0-beta.1 (2026-12-28)

- **HMG-API's own background work no longer slows the head unit for minutes.** After a mod with
  native patches for the car's Android Auto library (EV routing) was installed, HMG-API searched
  that library for minutes on one full core, and every change made meanwhile (a mod turned on, a
  setting saved) left another copy of the engine waiting behind it: about 15 were seen on an
  Ioniq 5, 35 MB each. The search now does about a sixth of the work when the mod's patches fit
  the car's library (when they don't, it can still take minutes), runs at the lowest priority and
  no longer holds up anything else, and what it found waits up to an hour for a long apply instead
  of being lost; and changes are passed on to running apps by one process at a time, any number of
  them together, with nothing lost when one fails, hangs or the unit restarts in it. Off-car
  checked only.
- **Changes made soon after the head unit started no longer wait for minutes.** After each change
  HMG-API tells the running apps, and it waited until Android had delivered that, behind
  everything Android sends at a start. Until then the next change, such as switching home Wi-Fi off, or
  an apply had to wait: over six minutes on a busy emulated head unit. It no longer waits for it:
  half a second there.
- **Apps can read a mod's file in a folder of its own on `/system`.** When a mod added a file in
  a folder the head unit doesn't have (`/system/etc/<mod>/...`), HMG-API made that folder for root
  only, so no app could open the file. New folders are now open to every app, like the stock ones
  beside them, before the file goes in, and they go away with the last file in them: when the mod
  is removed, on uninstall, and when a change is undone (before, the empty folder stayed). A folder
  an earlier version left closed is listed as a change and opened by the next apply, also when the
  mod is only put back now. A folder an earlier version left is only opened, never removed, because
  it can't be told from an empty stock one: it stays, empty, also after an uninstall, which gives it
  back the mode, owner and label it was found with. Seen on a US Ioniq 5; the fix is tested off-car
  only.
- **An install that can't save its record or uninstaller fails instead of saying "installed".**
  Both are written to /data before anything on /system changes, so a full or read-only /data
  stops the install with /system untouched, and each is checked against the download's file list.
  The record goes in as the very last step, after the hooks are turned on and the hook maps are
  in, and the uninstaller goes in after the scripts it needs, so an install cut short never leaves
  a unit that looks installed but isn't, or an uninstaller that can't start (the USB stick's
  uninstall then uses its own). If /data stops taking files during the install, it fails, and the
  message says what's on the unit (a record or none, the hooks on, off, or kept off by the boot
  guard or the off switch) and names the two ways out: the install again, or the USB stick's
  uninstall. Off-car only.
- **Home Wi-Fi says when it's joined but not working, and when a network wasn't saved.** If a
  route or the mods' DNS servers can't be put in at two checks in a row, its status is "failed"
  (joined, no internet for mods) instead of "up", the keeper's log says which step once, nothing
  half set up stays, and it tries again at every check; a single refused check doesn't cut a
  connection that's up. A refused DNS redirect for mods' services is said once and leaves the
  rest up. When home Wi-Fi goes down, its DNS servers go too, so mods' lookups never go out on
  mobile data, and the car's own lookups go back to its mobile data DNS. A network change between
  two checks, or a full /data at the first join, no longer leaves it stuck on "failed" or
  "searching". While it's "failed", the Wi-Fi page shows Back to the car's Wi-Fi, as when it's up,
  and the app's update check says "failed" in those words. Adding or forgetting a
  network on a full /data now says it wasn't saved, and Android's Wi-Fi config stays as it was.
  Off-car only.
- **An update from 2.x applies only HMG-API's own changes.** The install ran a full apply, so an
  owner's pending changes (mods installed, removed or turned off, settings, staged mod updates)
  went in mid-install: apps rebuilt, services restarted, and a USB setting could drop the adb
  link the install came over. An update from 2.x now applies only HMG-API's own (`engine apply
  --own`: the base state, home Wi-Fi's client). A file HMG-API shares with mods (featurexml.cfg)
  is built from the mods' changes as last applied, which the engine now records, so a mod the
  new release leaves out, or one turned off but not applied, keeps its feature lines. A file
  already as the mods want it (a mod asking only for what the base state gives, which the app's
  Apply has nothing to change for) stays, nothing waits for it, and its record names the mod. A pending
  mod's problem (a refused prop, a missing file, a change that can't be read) waits with it
  instead of stopping the install, a problem on a file HMG-API's own changes build too included.
  What waits is one line on the progress screen's result and near the end of install.log, naming
  the mods and why one can't apply, also when the install's apply is refused out of P. A first
  install, one over 1.x or after a firmware update, and the next install after one whose full
  apply didn't go through (stopped at any point after it began, or after an uninstall that
  stopped), still apply everything. Off-car only.
- **A change to system files that stops Android from starting is undone by itself.** Before,
  safe mode turned mods off but left their system files changed, so a head unit with a broken
  one stayed stuck. Now, when the boot guard steps in, HMG-API puts the files back as they
  were at the last good start, even when no part of Android runs, turns off the mods that
  changed them, and restarts once when the car is parked. After that restart the app opens by
  itself, once, with the car in P, and says what was undone. Turn a mod on again in Mods and
  apply to retry it, and HMG-API undoes that too if it fails again. When HMG-API can't read the
  gear it doesn't restart by itself: the app then opens without it, if the car's own system says P.
  Over adb: `hmgapid sh 'sh /data/hmgapi/boot.sh undo'`; cut off by a power cut, it's finished at
  the next start. Off-car only.
- **An uninstall on a head unit that doesn't start undoes the last change first** when HMG-API's
  engine can't run. If it still has to stop, it names the command to try before copying files by
  hand. Off-car only.
- **An Apply warns when HMG-API's hooks are off**, as nothing undoes a change by itself then.
- **After an Apply that was cut off and whose record is damaged**, the changed files go back as
  they were at the last good start. Before, they stayed changed. Off-car only.
- An install or uninstall waits while HMG-API is putting files back.
- **A mod's setting can't restart Android while driving.** A setting or property a mod changes
  can name services to restart and a second property to set, and both ran without the P check:
  one naming the zygote, or `sys.powerctl`, restarted Android or the head unit in any gear.
  Those are now refused, with the reason, and an apply that restarts any other service than
  adb's starts only in P, as one that changes system files does. No mod in the catalogue does
  either; the ADB mod's switches work as before, in any gear. Off-car tested only.
- **A mod's Android setting goes back to what it was.** Android's settings can't be read while
  Android is down, and the command that reads them doesn't say so in a way HMG-API noticed: an
  apply then recorded its error text as the stock value, and rolling back a cut-off apply at
  boot said the setting was back when it wasn't. A setting that wasn't set before was never
  unset either: Android 4.4's `settings` has no `delete`. Now a setting that can't be read is
  left alone, with a warning, until Android is up, a rollback at boot finishes once it is, and
  an uninstall with no screen names the settings it couldn't put back. No mod in the catalogue
  changes one. Off-car tested only.
- **A mod's replaced program that hangs the head unit is given up after two starts.** HMG-API
  puts the stock program back when a mod's (a bind) doesn't stay up, but one that hung or
  restarted the whole unit left no trace, so it was tried again at every start. Each try is now
  on record before it begins, and after two in a row that never finished the stock program
  stays. Safe mode now leaves mods' binds out too, except adb's, which is how a unit with no
  screen is mended. A mod's program that would restart Android's media, network, storage or
  app install service at every start is refused. The only bind known today is an adb mod's. Off-car checked only.
- **A failed apply always rolls its files back.** If the list of mods' replaced programs
  (binds) couldn't be written back, a full `/data` say, the rollback of the system files was
  skipped until the next start. Off-car tested only.
- **Home Wi-Fi no longer saves a network with a password as open.** Adding a network with no key
  saved it as an open network, so if the key didn't arrive (an empty field, or a key lost on its
  way in) the car never joined it and only kept searching. Now a network that home Wi-Fi last saw
  with a password (by its strongest signal, as the app shows it), or one already saved with a key,
  needs its key and says so; a network it saw open still saves open, and forgetting a saved one
  first still allows an open one. WEP and company sign-in (WPA Enterprise) networks, which home
  Wi-Fi can't join, are refused with a message. The first network ever added, before home Wi-Fi
  has seen any, is taken as given. For adding networks over adb, `HMGAPI_WIFI_PSK_FILE` can name a
  file holding the key on its first line: it's taken as it is (a Windows line ending dropped),
  where a key in a command line is read again by a shell and a `$` in it is lost; an empty key
  file is refused. Off-car only.
- **Wi-Fi ap2 mode: home Wi-Fi and the hotspot at the same time, on by default on tcc803x
  units, off in the app; other units keep the car's own hotspot.** The car's Wi-Fi client stays
  on and the hotspot (wireless CarPlay and Android Auto, or your own) runs next to it on a second
  interface, so home Wi-Fi can stay joined during projection and while driving. The switch is in
  HMG-API's app (Settings > Wi-Fi, "Second hotspot for wireless CarPlay and Android Auto"), live;
  on other units it's off by default and turning it on asks to confirm (not yet tested there).
  Over adb: `hmgapid allow wifi_ap2 on|off`. At a restart the car's own start of its hotspot is
  held until the second one is up, so a phone connects once; if the second hotspot fails to start
  3 times in a row, the car's own is used until the next restart. The car's own Wi-Fi settings no
  longer stop the projection hotspot when their page opens, and their Enable Hotspot no longer
  turns the car's Wi-Fi client off while the hotspot on tether needs it. Comes from extensive
  on-car testing. The radio has one channel, so the
  hotspot shares home Wi-Fi's; projection wants 5 GHz, so at its start home Wi-Fi moves to its
  network's 5 GHz side or pauses. Your own hotspot gets no mobile data unless you turn that on,
  and a password made for you if it has none; those two switches are temporary until settings land.
  What it does, how to turn it on and off, and its limits: `docs/wifi-ap2.md`. Wireless Android
  Auto checked on a US EV6; the rest off-car only.
- **hmgapid: Wi-Fi interface and flow-control ops, for a hotspot next to the car's own Wi-Fi
  client.** `hmgapid wifi iface list | add <parent> <name> | del <name>` lists, adds and removes
  wireless interfaces (MAC addresses shown by their last two bytes only); an added interface is
  always created as a station with its parent's MAC, locally administered, since one created as a
  station and switched to AP by hostapd comes up while one created directly as an AP doesn't. If
  the driver leaves the new interface's MAC all zero, the op says so. `hmgapid wifi dhd get <name>`
  and `set proptx|ptxmode <n>` read and set the driver's flow control: the hotspot's WPA handshake
  fails unless proptx is off. Root and shell only; ap2 mode (below) uses them. Off-car only.
- **Home Wi-Fi: a second hotspot on tether next to the car's own client, for testing.** Root-only
  verbs of the home Wi-Fi keeper's script: `ap2 up [CH WIDTH]` turns the driver's proptx off, adds
  tether (giving it an address when the driver leaves it all zero), picks the hotspot's subnet (the
  stock 192.168.0.0/24 only when no address or route on the unit overlaps it, else 192.168.77.0/24,
  172.20.77.0/24 or 10.247.77.0/24), starts hostapd with the car's own hotspot settings (name, key,
  security, Apple's element) on the client's channel, or on its own when the client isn't joined,
  and DHCP for it. `ap2 down` undoes it (the driver's `proptx` stays off while
  ap2 mode is on); `ap2 status` gives both links on one line.
  `client5` moves the car's client to its network's 5 GHz side (at least -70 dBm, not a radar
  channel), in memory only, and goes back when the gateway doesn't answer; `client24` lifts that
  again. The saved networks are never touched. Not reachable from the app. Off-car only.
- **The second hotspot runs with the network wireless CarPlay and Android Auto give the phone.**
  `WifiAp projection-config <file>` writes the projection network's name, key, band, channel and
  Apple's element from Android's own hotspot settings to an owner-only file (never printed), by the
  map's names on that build; `ap2 up` uses it, and falls back to the car's last hotspot settings
  with a warning. hostapd's config is written as the values are (a `$` or backslash in a key stays).
  Off-car only.
- **ap2 mode: the projection hotspot only on tether.** While it's in use the stock wlan0 hotspot is
  never started, and the car's client stays on (tether needs it), idle when home Wi-Fi isn't wanted
  and joined again when it is; turning home Wi-Fi off leaves tether alone. Without ap2, nothing
  changes. `ap2 up` follows the client's real channel width, read with the new read-only
  `hmgapid wifi wl get chanspec [interface]` (root and shell only). Off-car only.
- `client24` puts the network's own band limit back after `client5` (none: cleared), and falls back
  to every channel only if an empty list is refused. Off-car only.
- **Wireless CarPlay and Android Auto on the hotspot on tether (ap2 mode: on by default on tcc803x units).**
  In ap2 mode the projection apps' start and stop of their access point become
  the home Wi-Fi keeper's `ap2 up` and `ap2 down` (new hook points on Android's Wi-Fi service:
  `framework.WifiService.setWifiApEnabledForConnectivity`, `setWifiApEnabled`,
  `getWifiApEnabledState`, `getWifiApMode`; mapped on every build). What they read back is that
  hotspot's own state, from the keeper's `public/ap2.json`: starting, then on, or failed when it
  didn't come up, with Android's hotspot broadcast for each step; never on without the hotspot.
  Android Auto takes the hotspot's address and MAC from the interface named wlan0, so in its process
  tether answers to that name (`framework.NetworkInterface.getDisplayName`). `hmgapid ap2 up|down|status`
  is what system_server may run for this, nothing more (the HMG-API app may run it too, and
  `ap2 plain`, below). Without the switch, everything stays stock. Off-car only.
- **The keeper runs it by itself in ap2 mode.** A mod's projection ask brings the hotspot up on tether
  (tried again each minute if it fails). A projection start with home Wi-Fi on 2.4 GHz or a radar
  (DFS) channel moves home Wi-Fi to its network's 5 GHz side, or pauses it so the hotspot takes its
  own 5 GHz channel; both are undone when the projection hotspot stops, and a pause also when the car parks. When home Wi-Fi moves to
  another channel, the hotspot follows (a phone on it drops for a moment). Home Wi-Fi may stay up
  while driving; once it's lost on the road, the client stops searching until the car parks.
  Off-car only: CarPlay's own session code may still look for wlan0, which is the Wireless mod's to
  handle.
- **ap2 mode: the car's firewall opened for the hotspot on tether.** On cars with the stock whitelist
  firewall (the Ioniq 6), which drops everything new on an interface it doesn't know, tether gets what
  the stock hotspot gets on wlan0 while the hotspot is up there (DHCP, DNS and Bonjour in, everything
  out) and the ports wireless CarPlay and Android Auto use (IPv4 from the hotspot's own subnet, IPv6
  link-local). They go in as the hotspot starts, before a phone can ask for an address, and come out
  when it stops; HMG-API's network keeper keeps them in memory like the mods' rules and puts them back
  after the stock firewall loads. In ap2 mode a mod's
  `"network"` rules for `"hotspot"` mean tether and its subnet, never wlan0 (the car's Wi-Fi client
  then). Cars without that firewall get no rules of their own. The keeper also waits for the stock
  firewall by the name its service has on these cars, and no longer swaps places with home Wi-Fi's
  127.x guard every 10 s. Off-car only.
- **ap2 mode: the projection apps hear of the keeper's own changes too.** When the keeper starts, stops
  or restarts the hotspot on tether by itself (a mod's projection ask, home Wi-Fi moving to another
  channel, a failed start and its retry), system_server sends the apps the same Wi-Fi hotspot broadcasts
  Android's own Wi-Fi service sends (starting then on or failed, stopping then off, a restart as both),
  sticky as the stock ones are. A start or stop the apps asked for themselves is still told once.
  `public/ap2.json` gains `gen`, the count of hotspot starts, so a restart between two looks is told
  too. Off-car only.
- **ap2 mode: the hotspot follows home Wi-Fi's width too.** When home Wi-Fi changes width on the same
  channel (149 at 80 MHz to 149 at 40 MHz, say), the hotspot on tether is started again at the new width,
  as it already was for a new channel; the keeper keeps the width each start used and compares the
  client's against it (2.4 GHz is always 20 MHz, so a width change there moves nothing). Off-car only.
- **ap2 mode: the owner's own hotspot on tether too.** In ap2 mode, Settings' Enable Hotspot starts the
  hotspot on tether with its own name, key and security (never the projection network's, and no Apple
  element), never on wlan0, which stays the car's Wi-Fi client; it follows home Wi-Fi's channel like the
  projection hotspot. As on a stock car there is one hotspot at a time: asking for one while one is up or
  starting does nothing, and turning either off turns off whichever is up. Android's hotspot mode and the
  hotspot broadcasts now say which one it is (`ap_mode`, as the stock ones do; the projection apps only
  start projection when it says the projection hotspot), and `ap2.json` gains `apmode`. Off-car only.
- **Your hotspot in ap2 mode: data off by default, a key made for you, open only if you choose.** It
  never uses the car's mobile data unless you turn that on (`hmgapid allow hotspot_data on`, for now):
  then it shares the car's hotspot connection the way the stock one does, only for your hotspot, never
  the projection one, and mods still can't use mobile data through it. A car without a hotspot plan
  says so and the hotspot stays local only. If your hotspot's settings have no password, HMG-API makes a
  WPA2 key, keeps it (the same after a restart) and shows it to you with `hmgapid ap2 status` or in
  HMG-API's app (Home Wi-Fi page, Show key); an open hotspot only with `hmgapid allow hotspot_open on`.
  Your own password is always used as it is. You can start and stop it from the app or with
  `hmgapid ap2 plain` / `ap2 down`, also on cars where Settings hides it. Off-car only; mobile data
  needs a car with a hotspot plan to check.
- **ap2 mode: the car's Wi-Fi stays on, and the hotspot comes back after a driver reload.** In ap2 mode
  HMG-API never turns the car's Wi-Fi client off (turning it off can reload the Wi-Fi driver and take
  tether with it): not when the hotspot stops, not after a restart with home Wi-Fi on, and it never starts
  the wlan0 hotspot then. If the driver reloads anyway (tether gone, its flow-control setting back, or
  hostapd gone while the hotspot should be up), the keeper says so and rebuilds it, at most once a
  minute, and the apps are told as for a restart. Off-car only.
- **ap2 mode: fixes from a review.** Switching ap2 mode off now takes the hotspot on tether down within
  about 10 s and tells the apps it's off (no restart needed); so does stopping the keeper or
  uninstalling. A stop always wins over a start that's still running, and an ap2 change cut off
  halfway no longer blocks the next ones. The hotspot's config is where hostapd can read it, the
  car's client is checked to be on before tether is used, tether's MAC never matches another
  interface's, and the owner's own hotspot gets no CarPlay or Android Auto ports. HMG-API's own Wi-Fi
  tool, and calls without the Wi-Fi permission, go to Android's own service as they are. Only
  system_server and root may start the projection hotspot; the app may start, stop and look at the
  owner's own; nothing starts tether while ap2 mode is off. The key file and the hotspot connection no
  longer use Java file APIs the head unit lacks. Off-car only.
- **A file damaged while it's being installed can't get onto the head unit.** The installer checks
  its files against its list, `MANIFEST`, before it changes anything. But when it then copied each
  one to `/system`, it compared the copy only with the file as it was at that moment, so a stick
  that went bad in between could still put a damaged file in, the one that starts Android included.
  Each copy is now compared with the list. If it doesn't match, the install stops and that
  file on the head unit stays as it was. The list is read once, so the copies go by the same list
  that was checked. Off-car only.
- **Wi-Fi ap2 mode on tcc897x units: Apple's element for wireless CarPlay.** The car's hotspot
  software on these units has no setting for the element iPhones look for, and the car's own
  settings keep it empty. In ap2 mode HMG-API now takes it from the car's own framework and adds
  it to the hotspot on `tether` through the Wi-Fi driver, once the hotspot is up. It comes off
  before any other hotspot starts there, so your own hotspot never carries it. If the driver
  can't take it, HMG-API says so and sends nothing of the car's to the driver. On tcc803x units
  nothing changes. New for maintainers:
  `hmgapid wifi ie add|del <interface>` (root and adb only; the element is never shown). Off-car
  only so far: needs a check on a tcc897x car with wireless CarPlay.
- **Update all updates the mods it can.** When one mod couldn't be updated (its author's signing
  key had changed, its download failed, or its zip couldn't be read), nothing was installed for
  any mod. Now that mod stays as it is, with any that needs its new version, the screen says which
  ones and why, and the others are updated. When GitHub can't be reached, it stops after two
  failed downloads instead of trying every mod. If a downloaded mod turns out to need another one,
  you're still asked first. Off-car only.
- **The car's own mapper finds a hidden method whose code only moved.** For a method only a
  pattern in the stock code can find, the mapper on the car (used for a build no map covers)
  compares the method's code with what other maps record. An obfuscated build can name its
  fields in another order, which moves where unchanged code reads a field, so the same
  method stopped matching: on the Korean Tucson's 261103 build, one split-screen hook point.
  Maps now also keep each such method's code without those offsets (`opsig`), and when no
  method matches exactly, the mapper takes the one method of the right shape with that code,
  under the name other maps give it. Two look-alike methods, or another name, still leave the
  point out, as before. Every map with a stock tree carries it; no point any map had changes.
  Off-car only.
- **Updating from 1.1.0: no false warning about `qb_runtime.sh`, and the uninstall puts it back
  exactly.** HMG-API 1.1.0 and older wrote the lines of this boot script back with the shell's
  `echo`, which on the head unit turns the text `\x1b` (a terminal colour code) into the byte it
  stands for. So after an update from 1.1.0 the install warned that the file "isn't a stock
  version HMG-API knows… other lines in it run at every start", although nothing else had
  touched it, and the uninstall took HMG-API's lines out but left those bytes changed. Both now
  recognise that rewrite of a stock copy: no warning, and the uninstall puts the stock bytes
  back. A file with any other change still gets the warning and is left as it is. Seen on an
  emulated head unit; not yet on a car.
- **Connect now works with the second hotspot.** With the car on in P, Connect now could
  search for a few seconds, then pause home Wi-Fi for projection and stop searching "while
  driving", until the driver left the car or the head unit restarted. Connect now now counts as
  parked while it lasts: home Wi-Fi searches and joins, and on 2.4 GHz the hotspot shares its
  channel. Shifting out of P ends it, as it does without the second hotspot. Its message no
  longer says wireless CarPlay and Android Auto go off meanwhile, as they stay on there.
  Found on a US EV6; the fix is checked off-car.
- **The second hotspot no longer keeps a CPU core busy.** With the projection hotspot running
  beside home Wi-Fi, its address server (dnsmasq) used a whole core from the moment the car
  started, which may add to stuttering screens. Seen on a US Ioniq 5 (260903). The fix is off-car
  only: checked on an emulated head unit with 260903's own programs.
- **Two more trusted mod authors in 2.0:** Isaac Wisdom (Bluetooth PAN) and zpoon (Kilowatch).
  Their mods now install as by a known author, not as an unknown one.
- **The second hotspot comes back after a stop.** With the second hotspot on, stopping it and
  starting it again in the same boot (switching to your own hotspot and back) failed twice and
  then fell back to the car's own hotspot until the next restart. The Wi-Fi driver refused to
  switch its flow control off a second time. It now stays off for the rest of the boot, and is
  put back only when the car's own hotspot takes over. Seen to work on a US EV6.
- **The second hotspot's interface is named `tether`, for wireless CarPlay.** CarPlay's own code
  tells what kind of link it's on from the interface's name: `wlan0` and `tether` are Wi-Fi, any
  other name it takes for a wired link. On `wlan1`, an iPhone's wireless CarPlay could be treated
  as one, while Android Auto, which HMG-API already pointed at the hotspot, worked. Where the
  Wi-Fi driver won't make an interface named `tether`, the hotspot uses `wlan1` for that boot and
  the log says so. HMG-API's firewall rules and Android Auto's hotspot address follow whichever
  interface it is (`public/ap2.json` `"iface"`). Not yet tried with an iPhone on a car.
- **Bluetooth Low Energy scanner and GATT central** (`"ble": {"central": true}` in
  `mod.json`, `hmgapi.client.Ble` in `hmgapi-client.jar`): scan for BLE peripherals,
  connect (up to four at once, shared across mods), negotiate ATT MTU and read, write or
  subscribe to 16-bit and 128-bit GATT characteristics without root, alongside Classic
  Bluetooth phone calls and audio. Behind an owner testing switch that is off by default
  (**Settings > Vehicle > Bluetooth LE (testing)**, `settings/allow/ble`, or `"ble": true`
  in `hmgapi.json`): while off, no BLE code runs in `com.android.bluetooth`, BLE mods still
  install and run, `Ble.connect()` answers that BLE is off by owner setting, and the plan
  and Car Report warn without blocking; while on, `@hmgapi-ble` listens so the Car Report
  can also record which Bluetooth controller answered (#173). See "Bluetooth Low Energy" in
  `docs/mod-reference.md`.
- **When the boot guard has turned HMG-API's hooks off, the app opens by itself and the USB
  stick turns them back on.** The tile and the ★ choice go with the hooks, so there was no way
  to the reset. Now the app opens once for each time the guard does this, with the car in P,
  and its first screen says what happened and has **Reset and restart**; when it can't open
  (no gear reading), a message on the screen says what to do. If the head unit then restarts by
  itself to finish putting back an unfinished apply, the app opens once more. The USB-entry
  stick of the same release no longer stops with "already installed" while the hooks are off: it
  installs again, which resets the guard and turns the hooks back on (a `hook/disable` set by
  hand goes too; safe mode stays as it is). A failed-start count that is empty or damaged, which
  also keeps the hooks off, is no longer shown as "OK": the app says it can't be read and offers
  the same reset, and an install writes that file whole or not at all. Off-car only.
- **The app says when NEMESIS is installed next to HMG-API.** NEMESIS put on a head unit that has
  HMG-API 2.0 was only remembered for a later check, and nothing told the owner, while every
  HMG-API update was refused. From the next start on, a banner under the app's header now says
  **NEMESIS is installed too**, and its **What to do** button gives the two ways out: NEMESIS
  Manager > Wipe NEMESIS to keep HMG-API, or HMG-API > Settings > Uninstall to keep NEMESIS.
  HMG-API changes nothing on the unit for it. Off-car tested only.
- **HMG-API says when the USB port is left in computer mode.** adb over USB sets the port
  (`persist.sys.usb.config`) to `adb` instead of the car's own `host,adb`, and the car then reads
  no USB stick and no phone: no HMG-API stick, no wired CarPlay or Android Auto. With the ADB mod
  on that's the owner's choice, but left behind by anything else, nothing said so. `engine plan`
  and `engine status` now warn, and a banner under the app's header says **USB port in computer
  mode**, with a **Set it back** button (`hmgapid engine usb-port reset`), offered only when the
  head unit's own `/default.prop` says `host,adb`. **Check the USB stick** points there when it
  finds no stick because of it. It goes by the mode the port is in now, and by the saved setting when that can't be read. Where
  HMG-API can't put it back, it says where to turn it off, and to ask for help with a Car Report
  if nothing there has the switch. The Car Report has the setting. The install page and the sticks'
  READMEs say to turn ADB over USB off before Wipe NEMESIS. Off-car tested only.
- **The hotspot comes back after a restart again.** When the head unit restarted while home Wi-Fi
  was on, HMG-API put the car's hotspot back as soon as Android's Wi-Fi service appeared. That
  service then loads and unloads the Wi-Fi driver once to check it ("Load & Unload Driver to check
  module status"), which took the new hotspot down with it: Android went on saying the hotspot was
  starting, and Wi-Fi stayed off until the next drive. Seen on a US EV6 (260903) after every such
  restart. Home Wi-Fi now waits until Android has finished booting (and 30 s of uptime) before it
  switches anything, once each boot, so an app install later doesn't pause it. The projection
  hotspot that mods ask for waits the same way. A hotspot that still doesn't come back is tried
  again every 30 s, up to 10 times for each failure. Each try looks first: a hotspot that's on by
  then, in either mode, is left as it is, and one stuck at "starting" is stopped and started again.
  Stopping the hotspot now always reaches Android's Wi-Fi service, even when the hotspot reads off:
  after a failed start Android could keep it "on" with nothing behind it, and the car's Wi-Fi client
  couldn't start. If the client doesn't go off when the car is on, it's tried again rather than
  left running. Off-car only.
- **Home Wi-Fi no longer takes the car's Wi-Fi when the car's power status can't be read.** An
  unreadable status counted as "off", so after 30 seconds wireless CarPlay and Android Auto could
  lose the car's Wi-Fi while driving, and home Wi-Fi turned on with Connect now didn't end when
  you shifted out of P. It now leaves the car's Wi-Fi alone until the status can be read; Connect
  now still works in P. Off-car only.
- **Home Wi-Fi gives way to wireless CarPlay and Android Auto while you sit in the car.** When
  you get home and stay in the car, home Wi-Fi took the car's Wi-Fi after 30 seconds and
  CarPlay or Android Auto ended. While the car's screen is still on, it now waits for a phone
  that's using the car's Wi-Fi, for up to 30 minutes. A mod can also ask for the car's Wi-Fi back
  when you tap its button (the Wireless mod's Reconnect): home Wi-Fi lets go, usually within
  seconds, and stays away for up to 30 minutes, less if you get out, the screen goes off or you
  tap Connect now. If HMG-API is downloading, the mod is told so and can ask you first; a plain
  check for updates doesn't count, and is left for later. The Wi-Fi page says when the car's
  Wi-Fi is kept for them. For mod authors: `hmgapi.hook.Wifi.takeForProjection`. Off-car only.
- **A power cut soon after installing a mod no longer damages it.** The mod's files could
  still be waiting to be written when the power went, and an empty `mod.json` then blocked
  every Apply and even installing the same mod again (#627). A mod's files, from a stick, adb or
  the catalogue, are now all on storage before the mod goes into place, and the old version is
  deleted only after that. Where it has already happened: installing the mod again works (an
  older version or another author's is still refused; if the files no longer say whose the mod
  is, HMG-API asks you to remove it first), Apply names the mod and what to do, and a file
  that's empty or all zeros is never added to `/system` unless the mod is signed with it that
  way. Off-car only.
- **A stick copied badly can't put a damaged start file on the head unit.** The installer
  checks its files against a list, `MANIFEST`, but took an empty, missing or cut-short list as
  "all good". With `app_process` damaged as well, it then wrote that over the file that starts
  Android, and a restart would have left the screen dark. Now a list like that stops the
  install with nothing changed, and the list must name every file the installer uses. The
  replacement for `app_process` must also be HMG-API's own and in one piece, checked at the
  start and again right before it goes in. Copy the stick's files again if you see it.
  Off-car only (#624).
- **After a factory reset, HMG-API can be uninstalled, and no longer calls changed files stock**
  (#625). A factory reset deletes HMG-API's stock copies and its list of changed system files,
  while HMG-API and the changes stay on `/system`. The uninstall stick now works then: the stock
  `app_process` comes from the copy on `/system`, checked against the known builds as before.
  HMG-API's own two Wi-Fi feature files are recognised by their content and removed. Files that
  can't be told from stock ones stay as they are: the install, `engine status` and the uninstall
  say so, name `featurexml.cfg` when it has lines commented out, and say that installing the head
  unit's own firmware again puts every file back. A mod refused over its own
  leftovers says that too. If neither stock copy of `app_process` is left (an install or uninstall
  was cut off before the reset), the uninstall names the way out: install HMG-API again, then
  uninstall it. Off-car only.
- **Two mods that ask for the same feature no longer block every Apply when its file was already
  there** (#625). The same file from two mods, or from a mod and HMG-API, is shared whatever was
  on the head unit before. Off-car only.
- **A first install applies the base state (#626).** The car's Wi-Fi is made available for mods
  by an apply at the end of the install. On a first install that apply was refused, because the
  engine couldn't read the gear yet, although the installer had already checked it; the owner had
  to open the app and tap Apply changes, and only `install.log` said so. The installer's own gear
  check now counts for it: the car read as in P, or it gave no reading and the install went on
  with its warning (with Android up). A car that reads "not in P" by then is still refused. When
  the apply is refused, the progress screen and the log say that the Wi-Fi setup still waits for
  Apply changes, and HMG-API can read the gear after the restart. Off-car only.
- **Uninstalling after an Apply that was cut off puts the changed files back first** (#630). When
  the first Apply was cut off (the power went, for example), the uninstall didn't see that it had
  changed files: it removed HMG-API and left them changed, and with "Also delete my mods and
  settings" their stock copies were gone too. Now it rolls that Apply back first. If that fails, it
  stops with HMG-API still installed and says what to do. With Android down it still puts
  `app_process` back to stock and turns the hooks off. HMG-API's data is kept, with a warning,
  while a changed file or a stopped app still needs it. Off-car only.
- **The uninstall also removes half-written copies of HMG-API's own files** (#630) that a cut-off
  install left on `/system`. Nothing used them. Off-car only.
- **A damaged saved copy no longer leaves a file changed when HMG-API's stock backup is good**
  (#630). Rolling back a cut-off Apply uses that backup when it has the same bytes. If no good copy
  is left, HMG-API names the file instead of saying that nothing had changed. Off-car only.
- **Apps that a cut-off Apply had stopped start again at the next start** (#630). The boot step
  that does it was refused by `hmgapid`, so they stayed off until the next Apply or uninstall.
  The uninstall doesn't leave them off either. Off-car only.
- **Mods can't replace any library Android needs to start.** The list of files a mod may not
  change missed many of them: `libandroid_servers`, `libjavacore`, `libskia`, `libmedia`,
  `libsurfaceflinger`, what `vold`, `netd` and `e2fsck` load, and also `SettingsProvider` and
  `platform.xml`. A mod replacing one of those by mistake could leave the head unit unable to
  start, with nothing said before. Now it's refused, and HMG-API also reads which libraries your
  own head unit's files need, so other software versions are covered. The same goes for
  `/system/vendor/lib`, where Android looks first. A patch made for the exact stock library still
  applies, with a warning, and a file a mod already changed on your unit stays and doesn't block
  other mods. `overrides.allow_critical` still allows one file, at your own risk. The catalogue's
  tools run the same check (off-car only; no catalogue mod we could check changes such a file).
  (#629)
- **Told when ADB over the network still blocks wireless CarPlay and Android Auto.** The car's
  ADB TCP switch gives the internal `eth0` an address in the hotspot's range, and phones then
  get none. Turning the switch off doesn't take that address away, but HMG-API only looked at
  the switch, so the plan and `engine status` said nothing (#453). They now look at the address
  itself, and say that a restart clears it. HMG-API doesn't remove it: someone may be using adb
  over it. Off-car only.
- **A projection hotspot that's on in name only is started again.** Android can say the hotspot
  for wireless CarPlay and Android Auto is on while the program that runs it (`hostapd`) isn't
  there, so the phone finds no network (#386: a USB Wi-Fi adapter plugged in after the start).
  HMG-API left it alone; it now turns it off and on, once, at the start and when a mod attaches a
  phone. If the adapter comes later, it looks again then. Never while a phone is using it, never the owner's own hotspot, never while home Wi-Fi
  has the radio. Off-car only.
- **Installing again after an uninstall and a firmware update takes new backups of the boot
  scripts** (#511). When both firmwares had the same `app_process`, HMG-API kept its backups of
  `install-recovery.sh` and `qb_runtime.sh` from the old one, so a later uninstall could leave
  `qb_runtime.sh` with a line end the new firmware doesn't have. The install now compares each
  backup with the file on the head unit. An old backup is kept beside the new one, with `.old-`
  in its name. Off-car only.
- **No apply and no restart while HMG-API is being installed, updated or uninstalled.** An apply
  started in the middle of an uninstall could change files after they had gone back to stock, and
  leave them changed with their stock copies gone. A restart in the middle of an install (the one
  HMG-API owes after rolling back a cut-off apply, or Restart unit) could cut it off half done.
  Apply and `hmgapid reboot` now refuse with exit 77 until it has finished, and the app says so;
  HMG-API's own waiting restart, and the DSP USB stick's, wait for it. An install that was killed
  holds nothing up. The progress screen keeps what **Restart now** answered on screen: it was
  written over within half a second. When an install's copy fails on a full `/system`, its
  half-written file goes. Off-car tested only.
- **`--purge --keep-nothing` deletes HMG-API's data when `--purge` alone won't.** After an Apply
  that was cut off and whose record is damaged, the uninstall keeps `/data/hmgapi`, because a
  system file may still be changed. Nothing cleared that but installing the firmware again. The
  uninstall's warning now names this way out. Off-car only.
- **Uninstalling again to delete the data works once HMG-API is gone.** After an uninstall that
  kept the data, a second one (from the stick, with `UNINSTALL-PURGE`) stopped with "engine restore
  didn't put every file back", though everything already was. Off-car only.

- **On a unit with NEMESIS and an older HMG-API, the stop says what to do first.** The install
  reads which HMG-API release is on the unit. Older than 1.1.0 (or a release it can't tell): the
  message, and now the USB stick's toast too, says to update to 1.1.0 before Wipe NEMESIS, since
  the wipe runs that release's uninstall (#397). On 1.1.0: wipe, restart, install, then get any
  missing mod from Get mods. On a unit where an older uninstall already ran under NEMESIS (its
  wrapper with no stock copy behind it), the message and the toast start with "don't restart the
  head unit": install 1.1.0 now, which repairs it, then wipe. Off-car tested only.
- **The USB sticks no longer restart (or ask for a restart of) a head unit that wouldn't start
  again.** Before any restart, both sticks check that the next start would run Android: an
  HMG-API wrapper in `app_process` (or in `app_process.real` under NEMESIS) needs a stock copy
  it can run. Only 2.0's wrapper falls back to the `/data` backup; 1.x's wrappers have none. An
  empty or missing `app_process`, or LivePatch's script with no `app_process.real`, fails too.
  The DSP stick restarted after every result before, including #397's window, a car out of P,
  a stick with no payload and an `UNINSTALL` stick. Now it says "don't restart the head unit"
  and leaves the restart alone. The USB-entry stick doesn't set itself up to run again either.
  Its toasts also say 1.1.0 before the wipe, as the DSP stick's do, and show the LivePatch and
  leftover toasts, which the plain NEMESIS toast used to hide. The same check runs when an
  install or uninstall finishes, on every route: if the next start wouldn't run Android, the
  progress screen says "don't restart the head unit" with no **Restart now** button, the
  install's last line and the USB-entry stick's toast say the same, the DSP stick shows only
  its "don't restart" toast (not "installed, restarting" before it), and the USB-entry stick
  doesn't ask for itself back for the recovery copy. Off-car tested only.
- **A leftover `app_process.real` with NEMESIS gone no longer stops the install.** A Wipe NEMESIS
  leaves it when LivePatch's script wasn't at `app_process`, and nothing runs it without NEMESIS,
  so `install.log` notes it (`warning:`), as for `/data/nemesis`. The install checks it like
  `app_process` (refused when it isn't a known stock build), puts its wrapper there too, and the
  uninstall gives it its stock bytes back. Links from `/system` into `/data` still stop it.
  Off-car tested only.
- **Every setting now says how it works.** Each setting, HMG-API's own and every mod's, says
  its type and default, whether it's per driver profile, when a change takes effect (at once,
  after Apply changes, or after a restart), and whether the HMG-API app shows it or only the
  command does. The app says under each setting when a change takes effect, and asks for a
  restart where one is needed. A new command reads and changes any of them by key:
  `hmgapid setting list|get|set|reset` (for example `hmgapid setting set hmgapi park_rule 300`).
  A save in the app keeps the values set with the command, including those the app doesn't
  show; before, any change in the app put them back to their defaults. Mods in the older
  settings format keep working: HMG-API reads them as far as it can (the app now shows their
  `boolean` and `int` settings as switches and number fields; a `list`, `object` or `json`
  setting is the command's only, plain-value choices and unknown scopes are read as before),
  and `tools/upgrade-settings.sh` (in the SDK, `bin/upgrade-settings.sh`) moves a mod to the
  new one. The guide is `docs/settings.md`. Off-car only.
- **Mod settings can follow the driver profile.** A mod's author can make a setting
  per-profile (`"scope": "profile"` in `settings.json`), so Guest, Profile 1 and Profile 2
  each keep their own value. Every profile starts at the default, and Guest always uses the
  defaults. The HMG-API app marks such settings "this profile" and saves them for the profile
  the car is on. Guest works as it does in the car's own apps: when Guest logs off its values
  go back to defaults, and when Guest is copied to Profile 1 they're copied over. Both show
  in HMG-API's log. A setting a mod update makes per-profile keeps the owner's value for
  Profile 1 and Profile 2, even if settings are saved before the car says its profile or before
  the update's values have moved, and the app won't save a form opened before then, or across
  a profile switch (even one in the middle of a save), into the profile the car says: it says
  the change wasn't saved and shows that profile's values. When a catalogue mod replaces
  another, per-profile values are carried over too, profile by profile. On a car
  that never says which profile it's on, per-profile settings become one value for everyone
  after 3 minutes, so they can still be changed. For mod authors there are `mod.profile()`,
  `onProfileChanged`, `onGuestCleared`, `onGuestCopiedToProfile1`, an optional switch
  handshake, `api.profile()` and `hmgapid profile`. Checked on an emulated head unit and off-car; not on a car yet.
- **A removed mod's steering-wheel ★ action no longer comes back.** HMG-API set it back to
  "None" in a way the car didn't save for the profile, so the removed mod's action returned
  the next time that profile was picked. It now clears it the way the car's Button Settings
  does, and checks every profile's ★ choices again after each profile switch. Seen on an
  emulated head unit.
- **One download: `hmgapi-<version>.zip`, for installing and updating.** The USB stick (the
  route that needs nothing on the head unit first) is now named for the release alone.
  Plugged into a unit with an older HMG-API it updates it, and its `HMGAPI/updates/` holds
  the signed update, so the app's Check the USB stick (and a 1.1.0 unit's Check USB updates)
  finds it there too. It doesn't install an older release over a newer one (a stick left in
  after the app updated over Wi-Fi): it says the installed release is newer, that its own
  stick repairs it, and changes nothing. Going back is the uninstall stick, then the older
  stick. A release also has
  `hmgapi-<version>-update.zip`, the same update on its own, which the app's home Wi-Fi
  update downloads by itself, plus the mod SDK and `SHA256SUMS`.
- **Releases no longer carry mods.** Get mods installs them from the catalogue; without home
  Wi-Fi in reach, put a mod's own release zip in `HMGAPI/updates/`. Each release is still
  checked against every catalogue mod first. `tools/release-mods.txt` is gone.
- **The adb (`-adb.zip`) download is no longer in a release, and the Engineering Mode one
  (`-usb.zip`) is no longer listed.** The Engineering Mode stick stays attached for a car
  that doesn't read the USB stick (it isn't confirmed on every car yet, #468): the install
  page points to it when the stick's ready file never appears. Both still build
  (`tools/mkinstallers.sh`) for maintainers and testers. Uninstall is the app's Settings →
  Uninstall, over adb (`adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"`), or the new
  uninstall stick.
- **An uninstall stick: `hmgapi-<version>-uninstall.zip`.** For an owner whose app won't
  open and who has no adb: the same route as the install stick (stick in, restart, stick
  out, restart), with HMG-API's uninstaller in place of the install. It uses the head unit's
  own uninstaller, or its own when that's missing or from an older release, keeps HMG-API's
  data, and never says to restart a head unit that wouldn't start again. With NEMESIS
  installed it changes nothing and says what to do first, as the install stick does. The app's messages
  that named the Engineering Mode stick's `UNINSTALL` file now name this one. The stick's
  `HMGAPI/updates/` update is now `hmgapi-<version>-update.zip`, the name the release gives
  it, so it isn't mixed up with the stick itself. Off-car tested only.
- **Installs check their files in batches.** Before anything changes, an install checks the
  md5 of every payload file and every hook map file, then the maps' copy on `/data` again. It
  ran `md5` once per file, about 2,500 times for the hook maps alone, which was most of an
  install's time in the off-car tests. It now gives `md5` 64 files at a time (Android 4.4's
  toolbox `md5` takes many). A batch whose answer isn't exactly the expected one is checked
  again a file at a time, so a damaged or missing file is still named as before. Off-car only:
  how much quicker an install is on a head unit isn't measured yet.
- **The SDK's plan test finds a mod's cars in one go.** `plan_cars` started the engine once per
  product of every map (459 of them) to ask whether the mod's `"system"` takes it, about 30 s of
  each plan test. `SystemCheck --products` answers all of them in one run (0.2 s), with the same
  cars as before (compared for seven kinds of `"system"`).
- **A tall panel or dialog no longer hides its buttons.** The permission screen (a mod's first
  car command), the Shift-to-P and other confirmations, and the install/update progress screen
  keep their buttons pinned below a scrolling middle, capped at the screen's height. Before, the
  whole panel (or, in the dialogs, everything but a body capped at 58% of the screen) took its
  full height, so on a 720-pixel screen a long plan or a wrapped result pushed the buttons off
  the bottom, out of reach.
- **The progress screen stays whole after the recovery copy.** With the screen up, the USB-entry
  install no longer shows the car's popup over it to say the copy is on the stick (the screen
  says so). Once the copy is made it brings the screen back in front, in case putting the install
  stick back in woke the car's own update program, but only with the car in P by a reading and only
  if the owner hadn't closed the screen; otherwise it shows the popup as before. The screen also
  fills itself in as soon as it opens, and keeps updating while a popup covers it. Seen on a US
  Ioniq 5 with 2.0.0-alpha.1: right after the copy only HMG-API's mark was left, with no restart
  buttons.
- **Smoother scrolling in the app.** The app is drawn by the GPU again. Since 2.0.0-alpha.1 it
  was drawn in software (for red and blue swapped, since fixed), which redrew the whole screen on
  the CPU for each frame of a scroll, the full-screen background glow and the panels' gradients
  worked out pixel by pixel each time. Those two are also drawn once at their size now and copied
  after, so scrolling stays smooth if the app ever has to be drawn in software again.
- **A mod's car commands are allowed when you install it, not by a popup while you drive.**
  "Apply these changes?" now lists each car command a turned-on mod asks for that has no answer
  yet (a new mod, or an update that adds one), each with a switch that starts on; Mods has the
  same switch on every command, to change it at any time. A command you haven't allowed is
  refused, and the vehicle service no longer opens a question on screen: before, a mod's first
  command put one up wherever the car was, moving or in R over the reverse camera. A mod
  installed over adb gets no apply screen: allow its commands in Mods, or, on your own unit,
  `hmgapi-mod install --adb --allow-commands`. While a command waits for an answer (after an adb
  install, or "Forget my answers"), a line at the top of Mods says so and asks. Answers you already gave are kept; Settings →
  Vehicle's switch to allow every mod's commands stays. Off-car only.
- **The USB update list and catalogue show the last row even when it isn't full.**
  A single ZIP could leave the USB page looking empty, and filtering the catalogue
  could hide the last one or two matches. Tested off-car only.
- **HMG-API never restarts a head unit that wouldn't start Android again.** `hmgapid reboot`,
  which every restart in the app goes through (Restart now, the progress screen, after an
  update), now runs the same check as the installers and the USB sticks first: if the next
  start would run no zygote (HMG-API's wrapper with no stock `app_process` it can run, an empty
  `app_process`, or LivePatch's script with nothing behind it, #397), it refuses with exit 78,
  whatever the gear, and the app says "Don't restart the head unit" and to ask for help. Before,
  the progress screen said "Restart the head unit yourself" when a restart failed, and the
  update's Restart now said nothing at all when one was refused; it now says why, as Restart
  unit does. The restart HMG-API waits to do after rolling back a cut-off apply stops at 78
  instead of trying again while parked, and the app's "Restart needed" becomes "Don't restart:
  ask for help first". The mod SDK's `hmgapi-mod install` fails with the same advice. A
  truncated or wrong-architecture `app_process` (one a write cut off part-way, say) no longer
  counts as one Android can start: the check, in `hmgapid` and in the installers and USB sticks,
  now reads the binary's header and makes sure its loaded parts are all in the file. Off-car
  tested only.
- **Gen5W Button Mapper 1.3.5 in the catalogue.** The catalogue lists 1.3.5 (from 1.2.1) from
  its renamed repo, DeFlight/gen5w-button-mapper; `maps/authors.json` lists the new repo under
  the same author key. New Car choices: HUD On/Off, HUD AR/Standard (AR HUDs) and Home screen
  (Android). Tested on a US Ioniq 6 and a US EV6 (260507), NEMESIS only.
- **Get mods doesn't offer mods made only for older HMG-API releases.** Every release reads
  the same catalogue, so 2.0 listed the NEMESIS shortcut (1.x only) as a new mod to install. A
  catalogue entry whose HMG-API range ends below this release is now left out, unless that mod
  is installed already. Off-car only (found on an emulated head unit).
- **Gen5W Button Mapper 1.3.6 in the catalogue.** The catalogue lists 1.3.6 (from 1.2.1) from
  its renamed repo, DeFlight/gen5w-button-mapper; `maps/authors.json` lists the new repo under
  the same author key. New Car choices: Voice (the car's own voice recognition), HUD On/Off,
  HUD AR/Standard (AR HUDs), HUD Bright / HUD Dim (one of the HUD's 20 brightness levels) and
  Home screen (Android). Tested on a US Ioniq 6 and a US EV6 (260507), NEMESIS only.
- **The app stops saying "Don't restart" once a repair has fixed it.** When HMG-API had refused a
  restart because Android wouldn't start again, the app kept its "Don't restart: ask for help
  first" notice until the next start, even after a reinstall or an uninstall put back a stock
  `app_process` and asked for a restart. Any install or uninstall that leaves a zygote to start
  now clears the notice, and "Restart needed" comes back until the head unit restarts. Off-car
  tested only.
- **EV6 India 260430 and Korea's 261103 build mapped from their stock files.** The EV6 India
  map now has 631 of the 632 hook points in 24 apps, where it had 458 from HMG-API's own
  mapper. New: the Korean 261103 build (Tucson, Palisade, Staria, Casper, Venue, Avante N,
  Kona N, Porter II EV), 630 points. That build starts iPhone route updates only by
  component name (`iap2.Iap2Service.startRouteUpdateByName`, mapped), as the 260907 builds
  do; `startRouteUpdate`, by id, is gone from it. Off-car only.
- **Hook point `iap2.Iap2Service.stopRouteUpdateByName`.** The stop that goes with
  `startRouteUpdateByName`: the iPhone stops sending route guidance updates for a component.
  Mapped on every build with stock files (EV6 Korea 260902 has none yet). `startRouteUpdate`
  now says it's never called on any build checked: route updates always start by name, so mods
  should hook `startRouteUpdateByName`. Off-car only.
- **Get mods also leaves out mods made for one exact older HMG-API version.** A catalogue entry
  for exactly `1.1.0`, say, isn't offered on a newer release, as one for `<1.2.0` already wasn't.
  No mod in the catalogue does this today. Off-car only.
- **The NEMESIS shortcut is no longer in the catalogue.** HMG-API and NEMESIS aren't installed
  together, so a menu tile for NEMESIS Manager has no place next to HMG-API. It leaves the
  wiki's Community mods page, and HMG-API releases no longer carry it. 2.0 already couldn't
  install it. A copy that's already installed on 1.x keeps working until its owner removes it.
- **Wi-Fi base state: available; HMG-API doesn't switch the radio on (#528).** The base state
  promised "Wi-Fi powered", but no feature file powers the radio. On most builds the car's
  Wi-Fi service only checks the chip at each start (the driver loads for about a second, then
  unloads), and the client and hotspot stay off; it starts the projection hotspot only when a
  wireless CarPlay or Android Auto feature is on. The older generic Hyundai and Kia software
  skips that check, and turns the car's Wi-Fi client back on if it was still on before a
  restart. Either way the owner, home Wi-Fi or a mod turns the radio on, not the base state.
  The app's switch is now "Make the car's Wi-Fi available", and the plan, the mod reference and
  the install page say what it does. The base state now also needs the car's Wi-Fi module
  feature (`com.hkmc.software.wifi.module`, in its own file or any other permissions file), as
  the car's Wi-Fi service and the Wi-Fi check do; a unit without it is left as it is. Off-car only.
- **Home Wi-Fi puts the hotspot back as it was.** When the car came back on after home Wi-Fi,
  the keeper started the projection hotspot even if it had been off before; now it stays off
  then, but only when it was surely off and nothing wants it: no mod asks for the projection
  hotspot and the car has no wireless CarPlay or Android Auto feature on. A hotspot that didn't
  come back is tried again at the next switch, and a failed reading counts as on. Off-car only.
- **A mod asking only for the projection hotspot isn't refused.** A mod with
  `"wifi": {"projection": true}` that needs Wi-Fi (`hmgapi.wifi`) was refused on a car whose
  chip hasn't been seen yet when the base state was off, although asking for the projection
  hotspot turns the hotspot feature on as `"hotspot": true` does. The catalogue and the Mods tab
  now count it the same way. Off-car only.
- **Every zip the USB stick screen counts gets a card.** Each one shows an Install (or Update)
  button or says why it can't be installed, also for an answer this app doesn't know or an entry
  it couldn't draw, so the count is never left with nothing under it. Off-car only.
- **Failed catalogue checks and engine errors are in HMG-API's Logs.** A check that failed
  showed only in the app, so the Logs tab and the Car Report never had it. Now each catalogue
  check (Check now, the automatic one) leaves a line with what came of it, an engine error
  says where it happened, a refused engine step gives its exit code, and the first line of an
  installer's FAIL and warning lines is there too. What a command printed stays on the screen
  and in `install.log`: the engine's output has setting values. The install screen now says
  where the full log is. Off-car only.
- **A failed catalogue check no longer reads as a new one.** Get mods and Updates said only
  "Not checked: …" and kept the cards and notes below it, which were the last check's. The line
  now says the check failed and that what's below is from the last check that worked, with its
  time, or what that check found when there's nothing below ("no updates"); the engine's answer
  keeps that check's notes apart (`last_check_notes`). Off-car only.
- **"Not listed for this car" is one line, with the full list behind Which cars.** A mod that
  lists many setups (the wireless mod: 18) gave every setup's reason in one sentence, which
  filled the screen. It now says e.g. "Not listed for Kia EV6 USA 260903; the author lists 18
  other setups", or, when a setup is for this car but wants more (a Wi-Fi chip, the model
  year), that setup's reason. The catalogue's details have a Which cars button with the list,
  by car name. Off-car only.
- **Apps left stopped after a cut-off apply get a second try, and a failure is said.** At start,
  starting GPM, DiPO, iAP2 or navigation again (stopped while their files changed) is tried once
  more a minute later; failing again, HMG-API's log says which apps stay off, the Car Report lists
  it, and the next start tries again. A failed recover, mods' binds, native sites or local map
  check at start now also leave a line in HMG-API's log, not only in their own files. Off-car only.
- **The Mods screen no longer crashes the app** when it opens a mod that is in conflict, not
  running, limited on this car or withdrawn (since 2.0.0-alpha.1). It shows why, as meant.
  Off-car only.
- **Mods' services can load native libraries again (#378).** Since the firewall that keeps mods
  off the car's mobile data, a mod's service ran with two different groups, and Android then
  dropped its library path: `System.loadLibrary` failed ("not found; tried []"), and with it
  parts of Android such as the equalizer. A service's own group is now the firewall's. The
  firewall works as before, and a service that isn't root can no longer switch back to a group
  that gets past it. Off-car only.
- **Phone Turn-by-Turn's author key is a known one**, so installing it no longer warns about an
  unknown author. Off-car only.
- **A long car name no longer hides the status or pushes the app's buttons off the screen**
  (#495). The header gives Restart unit and Apply changes their full width first, then the car's
  name at most half of the rest, on up to two lines, so the first status always shows. Before, a
  map listing many cars took the whole line: on a 1280x720 screen (8-inch, Kia Ray) the status was
  gone and the buttons could end up past the right edge (in 1.1.0 the tabs disappeared too), and on
  a 1920-pixel screen a US Tucson showed no status. "Don't restart: ask for help first" now comes
  before every other status, so a narrow screen shows it too.
- **1280-pixel screens: no more squeezed buttons and titles.** The buttons in Settings, Hook map and
  in a mod's Updates part are stacked where they don't fit side by side, and a mod setting's
  choices go under its title when they'd leave it no room (Korean ones too, whose letters are
  wider). The USB updates screen shows a long error in a dialog that scrolls, not above the list.
  Off-car only.
- **A mod's service that runs as its app gets the app's groups.** HMG-API read past them in
  Android's list of installed apps, so such a service (`"user": "app"`) had none and couldn't
  use the internet, not even over home Wi-Fi, though its app could. Mobile data stays refused
  as before unless the owner allows it for that mod. Off-car only.
- **Home Wi-Fi turns on and off with its switch.** On a fresh install the switch did nothing:
  Connect now said "home Wi-Fi is off", and Apply changes said "Nothing to change", because the
  car's Wi-Fi was already made available at install and nothing told HMG-API to start home Wi-Fi.
  Now the switch (and `hmgapid allow home_wifi on|off`) takes effect by itself within a few
  seconds, with nothing to apply and no restart. It still needs Apply changes and a restart with
  "Make the car's Wi-Fi available" off, and the app, the command and Connect now say so. The first
  time, the second hotspot for wireless CarPlay and Android Auto starts with the next restart; the
  car's own hotspot is used until then. Off-car only.
- **Connect now says what to do when home Wi-Fi was only just switched on**, instead of "off". With
  home Wi-Fi switched off, it now says so; it could answer "home Wi-Fi on for 30 minutes" while
  nothing happened. Off-car only.
- **Switching home Wi-Fi off while it's connected gives the hotspot time to come back.** HMG-API
  stopped it for good after 5 seconds, which could be before the car's own hotspot was back on; it
  now has 45. Off-car only.
- **Uninstalling with home Wi-Fi on waits until it has ended.** The uninstall started putting the
  hotspot back itself after 7 seconds, while home Wi-Fi could still be doing the same. It now waits
  for home Wi-Fi to finish, up to 50 seconds. Off-car only.
- **Connect now next to a phone on the second hotspot doesn't break its sound up all the time.** It
  looks for your network for about 10 seconds in each minute, for 5 minutes, then only on the
  hotspot's own channel. Off-car only.
- **Back, and the end of Connect now's minutes, end home Wi-Fi next to the second hotspot too.** With
  the car on they did nothing, and only a restart ended it. Wireless CarPlay and Android Auto keep
  their hotspot. HMG-API's app shows Back as soon as home Wi-Fi is on, not only once it's connected.
  Seen to work on a US EV6.
- **Networks can be added, corrected and forgotten while home Wi-Fi is on.** This was refused, and
  next to the second hotspot a new network or key only counted after a restart. The app says so when
  a change still needs one. Seen to work on a US EV6. Forgetting the last one
  ends Connect now, so the car's hotspot comes back (off-car only).
- **A phone isn't dropped for nothing when home Wi-Fi joins on 2.4 GHz.** The second hotspot restarted
  to follow it, paused home Wi-Fi and came back on the channel it had. HMG-API now decides first.
  On 2.4 GHz the phone still drops once as home Wi-Fi joins, and once more when you shift out of P,
  and Connect now says so. Off-car only.
- **The second hotspot keeps its addresses until the next restart.** With a home router on
  192.168.0.x it had to move each time home Wi-Fi joined, and on a US Ioniq 5 Android Auto then failed
  until the app was restarted. It now starts on 192.168.77.x, avoids what your home network uses, and
  stays there. If they still meet, home Wi-Fi waits for that restart, and the app says so; "Move the
  hotspot" there (`hmgapid wifi move`) moves it at once. Restart the head unit after this update:
  Android Auto may not connect before that. Off-car only.
- **Your hotspot, Start, no longer turns the car's own hotspot off for nothing.** Before the restart
  that brings the second hotspot, it said it was up, and a few seconds later there was no hotspot at
  all. It's now refused until then, with the reason. Off-car only.
- **The problem log has the end of the home Wi-Fi log**, without network names, keys or addresses.
  Off-car only.
- **The second hotspot started again right after it was stopped waits for the old one to end.** It
  waited one second whatever happened; a hotspot program that took longer made the new start fail.
  Off-car only.

## 2.0.0-alpha.1 (2026-12-16)

- **A base state for every car (#528).** On every head unit with Wi-Fi, HMG-API now turns on
  the Wi-Fi hotspot feature (without it the unit never powers its Wi-Fi chip: Korean builds and
  the older generic Kia and Hyundai builds) and the Wi-Fi client feature itself, at install,
  whether or not a mod asks. They are the same changes mods ask for (`"wifi": {"hotspot"}`,
  `{"client"}`), shared with any mod that does, and undone at uninstall. The client feature
  only makes the client available; it stays off until the owner turns it on. Wireless CarPlay
  and Android Auto stay with the wireless mod. On by default; the HMG-API app's Settings > Wi-Fi
  ("Turn on the car's Wi-Fi") or `hmgapi.json` `"base": false` turns it off, with a warning in the plan. Tested off-car only.
- **Creta Electric India 260902** (`SU2IEV.IND`): a map from stock files, 380 of 408 hook
  points. The 28 not found are this build's obfuscated button settings (27 ★-key points) and
  split-screen check (`isSupportViewId` is now `M`); the recipes find them by name. HMG-API
  1.1.0's on-car mapper agrees on all 364 points it found, with the same 18 file md5s. The
  367 points the map had before release/2.0's EV and sensor points passed `verify-map` on the
  car. The 13 newer ones come out the same from the stock files but haven't been checked on
  the car yet, so the map is `mapped` (the car checks it before hooking) until a new Car
  Report.
- **The stock copy is on storage before the wrapper goes in.** The installer makes
  `app_process.hmgapi-stock` under a new name, and the kernel can keep a new file's data in
  memory for up to ~30 s; the wrapper then goes over `app_process` (or `.real`), which reaches
  storage at once. A hard reset (Reset pinhole, power loss) in the seconds before the
  install's final `sync` could leave the wrapper running an empty stock copy: no zygote, and
  no stock `app_process` left on `/system`. The install now runs `sync` as soon as the stock
  copy is made. The uninstall was already safe (stock goes back over existing files, then
  `sync`). The same gap in NEMESIS 1.17's `app_process.real` was reported to NEMESIS.
  Tested off-car only.
- **The Car Report no longer carries the unit's mobile-data address.** Its iptables dump only had
  MAC addresses taken out, and Android's own chains (`st_mangle_EXEMPT`) hold the unit's
  current mobile-data address and its carrier's servers. The rules are now scrubbed like the
  routes: public and carrier-NAT addresses become `a.b.x.x`, private ones and everything else in
  the rules stay.
- **A fresh install's Settings → Phone projection no longer shows an error.** The page read
  `/data/hmgapi/public/state.json`, which HMG-API writes at the first mod change or Apply, so
  before then it said "Can't read HMG-API's state: … ENOENT". With no file it now says no mod
  changes phone projection, as it does with mods that don't. The USB folder announcer skips
  a missing file the same way instead of logging a warning. Seen on a 2022 Ioniq 5 (NEEV.USA,
  260903) right after a USB install; the fix is tested off-car only (not compiled here).
- **Every catalogue mod is checked against the engine before a release** (`tools/mod-compat.sh`,
  the Mod compatibility workflow): each mod's listed release is downloaded (checked against the
  catalogue's sha256), installed, planned and removed on a made-up head unit, and its hook points
  must be ones this HMG-API has. On PRs and pushes that change the engine, the hook points or the
  catalogue, weekly, and on demand.
- **Mods made for 1.x install on 2.x.** 2.x keeps 1.x's mod API, so a mod whose `"hmgapi"`
  range stops before 2.0 (`"^1.0.0"`, `"<2.0.0"`) installs and loads as on 1.x's newest; the
  plan notes it. A range that leaves out newer 1.x releases too (`"~1.1.0"`) still doesn't.
- **Mods' native recipes can find their own sites** (`hooks.native_sites`, next to
  `hooks.native`). A site is a window of the library found by its md5, optionally with
  wildcard bytes, inside an exported function or at a symbol plus an offset. It is used
  only on a unique match. The engine resolves it into an ordinary recipe for the library
  the unit has, keeps the result by the recipe's and the library's md5, and the usual
  check of the bytes in memory runs before anything is written. A mod's recipe then keeps
  working on a new build of the library, with no new release, as long as the code around
  the patch is the same. Branches whose bytes depend on the build are `jump`, `bw` and `bl`.
  A plain patch holding such an instruction is refused unless the recipe is pinned to its
  build, and so is a site in ARM code (the checks read Thumb-2). A whole-library search
  runs in the background, never holding up an install or a switch. The recipes stay the
  mods': HMG-API ships the mechanism. `tools/sitefind.py`
  (also in the mod SDK) turns a fixed recipe into a relocatable one and makes sites. Tested
  off the car only, on stock CarPlay libraries and NEMESIS's `libautoreceiver_infobank.so`
  build: the Wireless CarPlay/AA and EGMP Android Auto EV recipes come out the same, and the
  matcher never matched once in a wrong place under fuzzing.
- **The gear reading works on cars without a map.** HMG-API read "in P" through the hook map,
  so a car with no map had no gear reading. The reading now falls back to the car's own system
  service (`com.hkmc.micom.system`, `getGearPStatus`), which needs no map, hook or patched file.
  The vehicle service (`hmgapid vehicle gear.park`) takes the transaction number from the car's
  own framework (`ISystemService.Stub.TRANSACTION_getGearPStatus`), so on a build without it
  there is no reading and no other call is made. `lib.sh`'s `stock_gear_park` gives the reading
  to the installer and boot scripts even when the vehicle service isn't running, only on builds
  whose `automotive.odex` md5 is on its list: the 25 builds whose maps come from stock files,
  each checked to have 36 there. No reading counts as "not in P" everywhere.
- **HMG-API isn't installed alongside NEMESIS.** On a unit with NEMESIS (its binary, its app
  or its LivePatch script at `app_process`), a new install stops before anything changes, on
  every route, and the USB stick's toast says why. A unit that already has HMG-API on it (from
  an older release, or left by an older uninstall under NEMESIS 1.17) is still updated and
  repaired, so the #397 rescue keeps working. The head unit's factory `nemesis` service slot
  isn't NEMESIS.
- **A Car Report is enough to mark a car's map verified.** Its `verify_map` now carries the
  map's stock-file md5s and the product, as `map-check.json` does, and
  `tools/mark-verified.py` takes the report itself. A report from before this carries no record
  of which map files its check ran against, so it isn't accepted: the car runs the map check
  again and sends a new report (the product alone may still come from the report's `unit`).
- **A root service can read its own settings** (`HmgApi.settings()`, `saveSettings()`): the
  daemon sees such a service as root, so the client names its mod (`HMGAPI_MOD`).
- **New hook point `dipo.service.reset_usb`** (with its class, `dipo.service`): DipoService's
  `resetUSB()`, which power-cycles the USB port through the micom (`requestVBusOffOn`) about
  6 s after a CarPlay session starts. It is part of the wired handshake. A mod that runs a
  wireless session over a USB Wi-Fi adapter on that port can skip it while its own session is
  attached (#372).
- **Catalogue:** Battery Watchdog 0.8.0 (zpoon), with its author key.
- The Creta Electric in India (`SU2IEV.IND` 260430) is checked on a car, with all 393 hook
  points (#325). Its map is now made from the car's stock files: the 354 points of the Car
  Report map come out the same, and the 39 newer ones are found. `hmgapid engine verify-map`
  passed on the car for all of them.
- **A failed apply is rolled back at once.** When a rename, a dexopt, a remount or a copy
  failed part-way, /system stayed half-applied (one library new, the next stock, an app's
  odex deleted) until the next start, and every other engine command was refused. Now the
  same run puts every file and setting back, last changed first, deletes its temp files
  (`*.hmgapi-new`, `stage/`), and starts the apps it stopped. Only a power cut, a killed
  engine or a rollback that fails too leaves the journal for the next start (`engine recover`).
- **Apps stopped during an apply always come back.** The apps whose files change (GPM,
  DiPO, iAP2, navigation, BtSettings) are `pm disable`d for the swap, and Android keeps them
  off across restarts. The list lived only in memory, so a power cut (the driver's door, the
  battery saver) or a killed engine left them off for good. It's now written to the journal
  and `state/held.txt` before any is stopped; `engine recover` starts them again, and at boot,
  once Android is up, `engine release-held` does (only with no unfinished apply left, so they
  never run on half-changed files). Android itself (`framework-res.apk`), persistent apps
  (`packages.xml`), OTAClient and apps that were off already are never stopped; an app
  `pm` won't stop keeps running, as before.
- **File modes, owners and SELinux labels are kept.** Every file was written, restored and
  rolled back as 644 root:root, whatever it was: uninstalling a mod that patched a binary in
  `/system/bin` put the stock one back unable to run. Each file's own mode, owner and label
  are now read before HMG-API first writes it and put back on restore and rollback; a change
  with no `"mode"` keeps them. A new file under `/system/bin` or `/system/xbin` with no `"mode"`
  is refused. Files recorded by an earlier HMG-API get Android's defaults on restore (755
  root:shell in `/system/bin` and `/system/xbin`, 644 root:root elsewhere).
  Tested off-car only.
- **Home Wi-Fi joins on cars whose Wi-Fi library checks a checksum** (Ioniq 5 US 260507). The
  stock library starts the car's Wi-Fi client only if `wpa_supplicant_crc32.conf` holds the
  CRC-32 of `wpa_supplicant.conf`; HMG-API's saved networks didn't update it, so the client
  never started ("Wi-Fi will not be enabled") and home Wi-Fi stayed "searching". Adding or
  forgetting a network now updates it, and it's checked before each switch to home Wi-Fi.
  A first network no longer needs `printf` (not on the unit): the config starts from the car's
  own template, and the whole text is built before the one write that sets Android's owner and
  mode. A checksum that can't be written (its `chown` or `chmod` failing) is said in the
  keeper's log and in the answer to adding or forgetting a network, instead of home Wi-Fi only
  staying "searching".
- **Mods' connections over home Wi-Fi are no longer refused** (Ioniq 5 US 260507). The block
  that keeps mods off mobile data was in `filter OUTPUT`, where `-o` is the route a packet had
  before HMG-API's mark moved it to home Wi-Fi: every connection that started on the main
  table (mobile data) was refused. With home Wi-Fi on, the block now runs after the move
  (`mangle POSTROUTING`, `HMGAPI_HOMECELL`: nothing marked for home Wi-Fi leaves on `rmnet`, nor
  the home group's or the home apps' traffic by owner, so the block holds if the mark rule is lost),
  and table 95 holds an unreachable default while home Wi-Fi is down, so marked traffic never
  falls through to mobile data. IPv6, and everything with home Wi-Fi off, stays refused as before.
  The keeper builds the home Wi-Fi rules (the post-reroute block, the mark, masquerade, table 95
  and the fwmark rule) before the IPv4 home REJECTs leave, and fills the cellular chain before
  OUTPUT jumps to it; its check also looks for the DROPs inside `HMGAPI_HOMECELL`. (Repairing
  the rules still takes them out for a moment, as before.) Home Wi-Fi off
  and the uninstaller take table 95's unreachable default out.
- **Mods' services can look names up on home Wi-Fi** (Ioniq 5 US 260507). Their resolver
  (`ANDROID_DNS_MODE=local`) has no servers in the service's process and asks 127.0.0.1;
  HMG-API's redirect to home Wi-Fi's DNS server kept that source address, so no query left the
  unit. While home Wi-Fi is up, `route_localnet` is on for `wlan0` (the queries are
  masqueraded) and, for 127.x on `wlan0`, only the DNS server's answers (its address, port 53)
  get in (`HMGAPI_HOMELO`). The guard is checked on every pass, not only when the lease changes,
  and put back first in INPUT after the stock firewall reloads; `route_localnet` is on only
  while it's there.
- **HMG-API's own HTTPS** (`/data/hmgapi/lib/libhmgapi_fetch.so`, `core/fetch`): Android 4.4's
  Java TLS can't reach GitHub, so the engine uses the unit's own `libssl.so` (TLS 1.2), on a
  socket marked for home Wi-Fi only, with its own DNS lookup on home Wi-Fi's server. Tested
  first as a mod on an Ioniq 5 US 260507 (HMG-API rc.10): the catalogue and three packages
  over home Wi-Fi, each with its SHA-256. Each socket has home Wi-Fi's mark and is bound to
  `wlan0`, or the call fails (never an unmarked socket on the main table's mobile data, even
  before the fwmark rule is in), with 20 s send and receive timeouts (connect, the handshake,
  each read). The DNS server comes from home Wi-Fi's lease (there only while its route is up,
  not a leftover `dhcp.wlan0.dns1`), asked on the same kind of socket. An answer the server
  didn't end with a TLS close counts only when its Content-Length or last chunk says it is
  whole; chunk sizes are hex digits only (a negative one passed the cap), and a broken body
  leaves no `.part`. Each call has its own answer file, opened `O_EXCL` and `O_NOFOLLOW`.
- Fix installation on NEMESIS 1.17.1/1.17.2 when LivePatch keeps a destination
  directory read-only (#477): bypass the farm during install and uninstall, with
  an ordinary-remount fallback for older NEMESIS. Check all destination directories
  before installing runtime files. Reinstalling the fixed package completes an
  incomplete install; package and USB uninstall can remove its leftovers too.
  Older media retain a newer on-unit uninstaller, and failed remounts restore
  the LivePatch farms before reporting failure.
- **A hook map for the US Kia EV6 on 260903** (`maps/kia/ev6/usa/260903`): all 393 hook points,
  from the stock files of the official 260903 update. An owner's 2022 EV6 on 260903 has the same
  files (18 of 18) and its own mapper found the same 393 points, identical. Before it, that car
  had no map, so hooks stayed off and the HMG-API tile didn't appear.
- **Optional requirements.** A `"requires"` entry in object form can say
  `"optional": true` (and `"adds"`: what it brings): the mod loads after that one when
  it's there, may use its API, and runs without it otherwise, never turned off for it.
  `engine plan` says what a mod runs without, and the HMG-API app lists the mods it
  works with on its page, with what each adds and whether it's on. HMG-API before 2.0
  reads such an entry as a plain requirement.
- **`ModContext.modOn(id)`**: whether another mod is installed, turned on and loaded in
  this process, following the owner's switches, so hook code no longer reads
  `/data/hmgapi/public/state.json` itself.
- **EV readings for routing and charging** (#45):
  - `hv.energy`, the usable energy left (Wh), and `hv.capacity_nominal`;
  - `range` as the cluster shows it (km);
  - the AC and DC charge limits (`charge.target_ac`, `charge.target_dc`) and the car's DC charge time estimate (`charge.minutes_dc`);
  - live power drawn by climate control, the electronics and the battery's compressor (`aux.*`, W);
  - `drive_mode`, pushed by body control and never asked for (asking can show the drive mode pop-up).

  Nine new framework hook points, mapped on the US Ioniq 5 260507. On other cars they're listed missing until mapped, and their readings answer `-`. Range and `hv.battery_temp_min` now share one cluster battery info request every 2 s at most. (docs/mod-reference.md, "Vehicle readings")
- **Hook points for EV mods** (#46):
  - `gpm.sensor_source.shutdown`, Android Auto's sensor service ending (before its native object is freed);
  - `gpm.sensor_source.report_diagnostics`, the native send a library recipe can repoint for raw sensor data;
  - `framework.datc_service.vr_climate_status` and `framework.datc_service.is_unit_celsius`, climate control's state.

  Mapped on the US Ioniq 5 260507 and listed missing elsewhere. HMG-API's own Android Auto
  settings and events (density, sensors, fuel and connector types, projection events) now
  need only the seven points they hook, so a car missing these new ones keeps them.
  (docs/hook-points.md)
- **Raw Android Auto sensor data from hook code** (#44). An EV mod no longer calls
  `SensorSource` by name. Its library recipes stay its own: HMG-API ships no native patch.
  - `"projection": {"aa_raw": true}` declares that the mod's hook code sends raw sensor
    batches. It needs the mod's own `hooks.native` (or `hooks.native_sites`) recipe for
    `libautoreceiver_infobank.so` (egmp-aa-ev's `ev-sensor-<build>.recipe` are the
    example), and the plan and the HMG-API app show it;
  - `ProjectionHooks.sendRaw(mod, message)` sends one sensor batch (`80 03`, then the
    SensorBatch), and `ProjectionHooks.rawReady(mod)` says whether it can: the mod
    declares `aa_raw`, one of its recipes for that library is in place, and a session is
    up. A send never overlaps the session's end;
  - a sensor type above 21 in `aa_sensors` `add` (the stock library reads up to 21) needs
    the mod's own recipe for that library, and is offered only where it is in place;
  - `ModContext.nativePatched(lib)` says whether one of the mod's own `hooks.native`
    recipes is in place. A second mod's recipe on the same bytes isn't applied, so it's
    false for that mod;
  - `ProjectionHooks.addNavigationListener` gives hook code the 0x8006/0x8007 navigation
    messages apps get as `aa_navigation_message`.
  (docs/mod-reference.md, Phone projection)
- **An already patched library reads "already patched".** A memory recipe region that is
  only checked (the same before and after) counted as stock only, so a library that
  already had the patches, such as a file patched by another package, read as "not this
  library's stock bytes". It now counts as both.
- **Mod SDK: a plan test for mods, with HMG-API's hook maps in the SDK.** The SDK now carries
  `maps/`, and `test/lib.sh` has `plan_test <mod> [<required mod>...]`: for each car the
  mod's `"system"` names that has a map, it makes a fake head unit (stand-ins for the stock
  files, no car files) with the mod and the mods it requires, and runs `engine plan` as
  that car. It checks that the plan has no problems, the `"system"` takes the unit, every
  hook point the mod declares is mapped, its hooks load, which points it shares with other
  mods, and that its native recipes stay clear of a required mod's recipes for the same
  library build. Mod repos no longer need HMG-API's source for its maps.
- **Mod SDK: `hmgapi-mod`, a mod's whole loop in one command.** The SDK's `bin/hmgapi-mod` wraps its
  tools: `new` (a mod folder, its test, the SDK pin and CI), `build`, `check`, `test`
  (with the plan test), `package` (the signed package), and `deps`, which
  gets the mods `"requires"` names from HMG-API's catalogue, checks each download's SHA-256
  and author key, and caches it. On a head unit over adb: `install --adb` (install, apply,
  wait for adb after adbd's restart, restart the unit), `logs` (HMG-API's log file, not
  logcat's few seconds) and `settings get|set` (pushed as a file, so the JSON keeps its
  quotes); each with `--dry-run`.
- **The boot guard now catches late crashes and hangs, and fails closed.** Its watcher used
  to reset both counts once the zygote had been up 120 s, so a mod crashing Android later
  (a phone connecting, CarPlay starting) restarted it again and again with hooks on every
  time, and a hang (a mod's `zygoteInit`, a home screen that crash-loops) was never counted.
  Now a start counts as good only once Android booted: a `system_server` and a launcher
  (`com.android.launcher3`) forked by that zygote, the launcher up 30 s, and
  `sys.boot_completed` 1 (or, on a car whose home app is another one, no launcher child at
  all with `system_server` up 5 minutes and the boot completed). Only then does `hook/starts`
  go back to 0; `hook/boot` (every start
  in one kernel boot) goes back to 0 only once that start has stayed up an hour after booting
  (QuickBoot keeps one kernel boot for weeks, and crashes days apart mustn't add up; a crash
  loop never stays up that long). A zygote with no `system_server` after
  120 s (a normal one forks it within 3 s) is stopped, so that restart counts. When a limit
  is reached the wrapper writes `hook/tripped`, and hooks stay off through restarts until the
  owner resets the guard. The counters fail closed: a read or write error, or a count that
  isn't a number, means no hooks for that start (it used to mean hooks on, start 1), and each
  count is written to a `.tmp` file, fsynced and renamed over the old one.
- **The app says why its hooks are off.** "Hooks not running" becomes "Hooks off: boot
  guard" when the guard tripped; tapping it says which limit was reached and offers **Reset
  and restart** (before, only a reinstall or adb reset it). New engine command
  `boot-guard [reset]`, also in the problem log. The Settings text, Troubleshooting page and
  problem log now give the real limits (three restarts in one boot, at any time, or six
  starts in a row that don't reach the home screen), not "three failed starts in a row".
  Tested off-car only.
- **The boot hook keeps the boot scripts' other lines as they are.** Putting HMG-API's block
  into NEMESIS's `install-recovery.sh` and the stock `qb_runtime.sh` (every install, and
  `hook-check.sh` at boot) wrote each line again with `echo`, which expands backslashes in the
  unit's mksh as in dash: `\\` became `\`, and a `\c` ended the output there, so a line like
  `V="x\cY"; echo ok` lost its closing quote and joined the next one, and the script stopped
  running. Lines are now written with mksh's `print -r` (in a shell without it, as the
  off-car tests' dash, with `echo` and every backslash doubled), checked on a test line when
  the script starts, and the new file is checked before it goes in: without the block it must
  be the file as it was, or the file is left alone. Tested off-car only (dash and macOS `sh`;
  CI also runs the checks in mksh), not yet on a car.
- **An update checks the stock copy by md5.** A new install checks `app_process` against
  `stock.txt`, but an update only checked that `app_process.hmgapi-stock` started like a
  binary, so a copy cut short, zero-filled or otherwise damaged passed, and the next start had
  no zygote. The catalogue's `engine update hmgapi` runs the same installer. Now a stock copy
  that isn't a known build comes back from the stock backup when that is one, and with no
  stock backup the update is refused with nothing changed, as a new install is
  (`HMGAPI_FORCE=1` stays for maintainers). Tested off-car only.
- **Hooks stay off on a Dalvik other than the EV6's.** The hook runtime's struct offsets come
  from the EV6's libdvm. Before the first hook it now reads them back from Bridge's own
  methods (class, name, shorty, flags, argument count, native function), the primitive types
  and an array's length; on a mismatch it logs which one and leaves hooks off, so the unit runs
  stock instead of crashing each app as it starts. Not yet tested on a car.
- **Android still starts when the zygote wrapper's stock copy is missing or wrong.** The
  wrapper used to stop when `app_process.hmgapi-stock` was gone, empty or itself a wrapper
  (#397, #400): no zygote, Android never came up, and only adb (if it was already on) or the
  dealer could fix it. It now falls back to the stock backup the install keeps in
  `/data/hmgapi/stock/system/bin/app_process`, so Android starts and the unit can be
  repaired from there. It never runs a file that is an HMG-API wrapper or NEMESIS
  LivePatch's script, either as the stock copy or as the backup, so it can't loop; the
  kernel log says which one ran (`hmgapi-hook: falling back to ...`). (The fallback started
  in #436, which ran an ELF backup; this one also refuses a wrapper or LivePatch's script
  there.) Each copy's md5 is checked as it's read: a known stock build runs first, so a
  copy whose start is whole but whose later blocks never reached storage gives way to a
  known backup, and a copy stock.txt doesn't know runs only if it's an ELF binary (a forced
  install's build). A start that runs nothing isn't counted by the boot guard, so a unit
  waiting for its rescue stick comes back with hooks on. Every `app_process` caller then runs the backup, the shell user's `am` and `pm`
  too, so it is runnable by anyone (its folders can be passed through but not listed, the
  file is 0755 as on `/system`; only root can change either). If the backup is gone too, a
  USB stick (FAT32, exFAT or NTFS) with `HMGAPI-RESCUE/app_process` is used when its md5 is
  a known stock build (the list in `install/common/stock.txt`, built into the wrapper: a
  stick can't add to it). It becomes the backup and Android starts. Nothing else on the unit
  is needed, hmgapid included: the zygote is started again every few seconds, so a stick
  plugged in at any time is found, and the first try in a boot also sets `sys.boot.vbus=on`
  (otherwise set by Android) so the port has power. Nothing is written to `/system`. The USB
  stick installer now leaves that file on its own stick: after an install or update it
  copies the unit's stock `app_process` (only a known stock build) to
  `HMGAPI-RESCUE/app_process`, so the install stick is the unit's rescue stick (the stick's
  README says to keep it). Any time after an install, Settings > Recovery stick in the
  HMG-API app makes one on every stick plugged in (`hmgapid engine rescue-stick`).
  Tested on a Gen5W head unit emulator, not a car (stock copy deleted with hmgapid gone,
  stock copy replaced by a wrapper, and stock copy, backup and hmgapid all gone, with the
  stick in at power-on and plugged in later, on FAT32, exFAT and NTFS sticks; Android
  finished starting each time). Not yet on a car: the emulator can't show whether a real
  unit powers the USB port this early. The known-build order and the boot guard's give-back
  are tested off-car only.
- **One install or uninstall at a time.** The USB stick carried both the Engineering Mode
  install and a `NEMESIS.data`, so on a unit with NEMESIS both could start the same install at
  once, each swapping `app_process`. `install.sh` and `uninstall.sh` now take a lock first
  (`/dev/.hmgapi-install`, gone at every restart, taken over when its holder has ended) and
  refuse with "another HMG-API install or uninstall is running" while it's held; a USB stick
  refused so stops there, with no restart, so the run holding the lock isn't cut off. The stick no
  longer has a `NEMESIS.data` or the NEMESIS package (HMG-API isn't installed alongside NEMESIS).
- **HMG-API's boot steps run without `install-recovery.sh`.** NEMESIS's wipe deletes that file,
  where HMG-API's boot steps start: the zygote wrapper now runs `hmgapid boot` (the daemon, and
  the boot steps once per boot) instead of `hmgapid daemon`, so they still run, and they put
  HMG-API's line back. HMG-API's NEMESIS hooks also only drop the NEMESIS listing during a wipe
  (NEMESIS 1.17 marks its hooks with `NEMESIS_JOB=wipe`), but 2.0 is never on a unit with
  NEMESIS: the wipe that owners run before installing 2.0 uses HMG-API 1.x's hooks, which
  uninstall HMG-API and its mods.
- **A progress screen for installs, updates and uninstalls.** The HMG-API app shows the step
  (6 for an install or update, 4 for an uninstall), a bar, "keep the car in P", and the result:
  who restarts the head unit (the USB stick does it by itself; otherwise a Restart now button),
  or why it failed and where the full log is. A run that stopped halfway (a power cut) says so.
  `install.sh` and `uninstall.sh` write `/data/hmgapi/public/progress` on every route (USB stick,
  the app's Updates, adb) and open the screen only with Android up, the app installed and the
  car in P by a reading (the stock gear reading, else HMG-API's), never over the reverse camera.
  An update reinstalls the app under the screen, so the screen opens again from the new app.
  With the screen up, the USB stick shows no success toast on top of it; before the app is
  installed (a first install), its toasts are all there is, as before. Off-car tested only.
- **HMG-API turns on without NEMESIS or adb on cars whose map isn't verified yet** (a 2024
  Ioniq 5, US 260903, installed from a USB stick: no tile after restarts). Hooks ran with an
  unverified (`mapped` or `probed`) map only after `engine verify-map` passed on the car, and
  only the HMG-API app could run it, whose tile needs the hooks; NEMESIS owners got in through
  NEMESIS Manager's Launch. Now a map whose stock files match the car runs unchecked, and only a
  failed `verify-map` on that car turns it off, with no override. **That means hooks now run on
  cars whose map nobody has checked on a car (35 of the 39 maps today)**; the boot guard turns
  them off if Android stops starting. The installer checks the map itself before the restart
  (`engine install-check`), and when the map
  isn't verified or there's none it leaves a Car Report, on the USB stick too for a stick
  install (`HMG-API reports`).
- **The HMG-API app opens by itself once after an install or update**, so owners see its
  status (hooks on or off and why, the map, the Car Report) without the tile, NEMESIS or adb.
  It waits for Android and for the app's own install, gives the launcher and projection apps
  20 s, then opens only on an explicit "in P" checked right before opening (HMG-API's vehicle
  service, else the car's own system service, so cars with no map too); no reading is never
  taken for P. If opening fails, or nothing says P within the hour, it tries again at the next
  start.
- **HMG-API no longer installs through NEMESIS.** No NEMESIS downloads in a release
  (`hmgapi-<v>-nemesis.zip`, `-nemesis-package.zip`, mods' NEMESIS packages), no NEMESIS package
  of HMG-API or of a mod, and the engine never lists HMG-API or its mods in NEMESIS. The mod SDK
  drops `mknemesismod.sh`, `nemesis-meta.py` and `nemesis-version.py`, and the mod workflow no
  longer builds NEMESIS packages. Install from the USB stick; over adb, `hmgapi-adb.sh` needs
  HMG-API running already (it no longer borrows NEMESIS's root). On a unit that already has both
  from HMG-API 1.x, the listings 1.x made keep working until the owner moves off NEMESIS:
  `engine nemesis-sync` keeps their uninstall hooks current and unlists mods removed in HMG-API,
  and uninstalling a listing in NEMESIS Manager still removes the mod, or HMG-API. A mod's own
  NEMESIS package (made for 1.x) no longer installs it: the engine refuses and says the mod's zip
  is inside it (`mod/package.zip`), for `HMGAPI/updates` on a USB stick.
- **The guides say how to move from NEMESIS.** The install page's NEMESIS route is now
  "Moving from NEMESIS": uninstall NEMESIS with NEMESIS Manager (Wipe NEMESIS), restart the
  head unit once, then the USB stick. A unit with HMG-API 1.x and NEMESIS does the same: the
  wipe and a restart first, then the stick installs HMG-API 2.0, so nothing NEMESIS's removal
  leaves behind is mixed up with the install. A mod someone has only as a NEMESIS package installs from the zip inside it
  (`mod/package.zip`). NEMESIS in the app menu (`nemesis-shortcut`) is out of the catalogue and
  the release. `"nemesis_conflicts"` in `mod.json` is ignored. NEMESIS's credit in `NOTICE.md`
  stays.
- **After NEMESIS is removed, HMG-API checks itself.** On a unit that had both, the first start
  after NEMESIS is gone (the owner's Wipe NEMESIS in NEMESIS Manager) runs `after-nemesis.sh`, after
  `hook-check.sh` has put the boot line back. It checks `app_process` (HMG-API's wrapper with a
  known stock binary behind it), the boot line in both boot scripts, HMG-API's `/system` files
  against its install record, and that the hooks are on (not turned off by the boot guard or by an
  uninstall that didn't finish). It names what NEMESIS left: a LivePatch script still at
  `app_process` is a leftover, NEMESIS's to remove; `/data/nemesis`, NEMESIS's boot lines (which do
  nothing without it) and SELinux now Enforcing are notes. HMG-API never removes or changes any of
  NEMESIS's files. The app shows a pill with the result. An all-clear, or only what NEMESIS left,
  can be hidden; HMG-API's own problems can't. Anything off is checked again at the next start, so
  the notice clears once it's fixed. Off-car tested only.
- **Hook points can limit what a mod does with them, and carry safety tags** (#529). A point's
  `"allow"` in the catalogue is the highest mode a mod may declare for it (`observe` or
  `change`). A mod that declares more doesn't hook that point. The plan, the Car Report and
  the mod's log say why, and the mod's other hooks load as usual. HMG-API's own hooks and
  calls through `Points` aren't limited. `"safety"` tags what a point touches that the car
  relies on (`camera`, `call_audio`, `driving`, `power`, `telematics`). Both are checked by
  `tools/check-maps.py` and shown in `docs/hook-points.md`.
  - Observe-only from now on:
    - the gear, parking brake, speed, steering, pedal and brake readings;
    - the driving restriction's status and its popup;
    - the rear camera guide lines' hook points (state and request). Mods still turn guide
      lines on and off with the `guide_lines` command, which keeps the owner's setting and
      puts it back.
    - the power state;
    - whether an Android Auto or CarPlay call is on;
    - the camera's reverse, rear view and front view states;
    - the points that hand out those services (their `asInterface` and `getInstance`), so a
      mod can't swap in a service of its own that answers differently.
  - The limit covers the hooks a mod declares: it stops a mistake, it isn't a sandbox.
  - If the unit's list of limits is missing, they're read from the catalogue that ships with
    the maps; with neither, the plan says no point is limited.
  - No mod in the catalogue declared more than that on any of them. Tested off-car only.
- **37 hook points now work on the Japanese Inster, the Singapore Ioniq 6 and the Indonesian
  Stargazer** (#549). Their apps are obfuscated there, so points that found Button Settings,
  iAP2 and the split screen setting by name missed them. They're now found by the code around
  them, and mods using those points get their hooks on these cars. Nothing changes on cars
  where they were already found (same members). On a build no map covers yet, HMG-API's own
  mapper now leaves a few of these points missing rather than risk taking the wrong member.
  Tested off-car only.
- **EV routing for Android Auto is in the catalogue, and its author key is trusted.** The
  catalogue lists `egmp-aa-ev` and its standalone build (0.8.4) from Open-HMG/projection-ev-routing,
  and this release adds their key (`839375d3-…`, Open-HMG) to the trusted authors, so installing
  them no longer warns about an unknown author. Off-car only.
- **Relocatable recipes: a patch that writes a table branch is refused.** The Thumb-2 decoder
  in the engine's site finder (and `tools/sitefind.py`) read `tbb [pc, rX]` and `tbh [pc, rX]`
  as an `ldrd` literal load, so a plain patch writing one inside its site was accepted as if it
  moved with the site; a jump table is read where it sits, so on another build it would read the
  wrong table. `ldrd` literal is now told apart by its encoding (P:W not 00) and table branches
  are refused, as they were meant to be. Off-car only.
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
- **207 more hook points (630 in all), checked when a mod is installed, and mods' audio
  effects** (#551).
  - New apps mods can hook: climate, USB music, SystemUI, EV, vehicle settings, MediaGate,
    Bluetooth audio, the general, sound and display settings, voice, navigation and phone
    projection; and more of the framework, the right screen, CarPlay, Android Auto and iAP2.
    Each maps on every build that has its code. Call and driving points are observe-only.
  - The install screen and `engine install` say what a mod's hooks meet on this car: hooks
    that won't load here and why, safety functions, points this car leaves out, missing
    requirements, native recipes that don't fit. Notes only; nothing is refused for them.
  - A point on an app this car doesn't install no longer stops a mod from loading: that hook
    just never runs there, and the plan, the mod's log and the Car Report say so.
  - New vehicle readings: the car's volume (`volume`, `volume.stream`, `volume.muted`) and
    what it was built with (`option.trim`, `option.doors`, `option.rear_camera`,
    `option.right_hand_drive`, raw for now). The Car Report lists the options.
  - A mod can add its own audio effects (`"effects"` in patches.json). HMG-API test-loads each
    library first, outside the audio server, and leaves out one that crashes or hangs, since
    an audio server crash during start-up can restart the head unit at every start. From the
    unit's start, a guard turns a mod's effects off if the audio server crashes in its
    library, and every mod's effects off after repeated crashes; `engine audio-effects on`
    turns them back on. The changes take effect at the next start; reverse stays stock.
  - Off-car and on an emulated head unit only; the car checks go with the 2.0 alpha build.
- **A mod can declare a hook point optional** (#566). Until now, a mod that declared a point a car's
  map lacks didn't load any of its hooks on that car. A point written as
  `{"mode": "observe", "optional": true}` in `hooks.points` is now hooked where the car's map
  has it and skipped where it doesn't: not mapped on that car yet, not in the HMG-API the
  owner runs, or mapped on the car itself for a change or replace hook. The mod's other hooks
  load as usual, and `ctx.hook(...)` returns null for the skipped point so the mod can do
  without it. The install screen, `engine plan`, the mod's log and the Car Report
  (`hooks_skipped`) say which points were skipped and why. Safety points, unknown modes and
  a second `"replace"` on a point still keep a mod from loading, optional or not. The object
  form needs `"hmgapi": ">=2.0.0"`; the SDK's `check-points.py` fails a mod that uses it with
  an older floor, and warns (instead of failing) about an optional point that the floor
  release doesn't have but the SDK does. Tested off-car only.
- **Car Reports are paused until 2.0.** 2.0 changes how car maps are made and every car is
  being remapped, so new car maps aren't being taken for now. A Car Report sent now (the form,
  or the app's QR code, which still fills it in) is answered and closed automatically. Setting
  the repository variable `CAR_REPORTS_OPEN` to `true` opens them again, with no other change.
  New hook points are paused too: the hook request form is gone until 2.0's mapping
  run-through is done.
- **Uninstall from the app.** Settings → Uninstall runs the same uninstaller as the USB stick
  and adb (`/data/hmgapi/uninstall.sh`), after a confirmation, with an option to delete the
  mods and settings too (`--purge`). Its steps show on the progress screen, and the app removes
  itself at the last one; restart the head unit afterwards. It only starts with the car in
  P: the USB stick and adb warn out of P and go on, but this is one tap on the screen. On a car
  that gives no gear reading, the app says to use adb (`hmgapid engine uninstall-hmgapi
  --gear-unknown-ok`, in P) or the stick. Over hmgapid it's `engine uninstall-hmgapi [--purge]
  [--gear-unknown-ok]`, which lets go of the engine lock first, since the uninstaller runs
  engine commands of its own; with an apply or install running it says so at once. Off-car
  tested only.
- **A new look for the HMG-API app.** An icon rail on the left (Mods, Get mods, Settings,
  Car Report, Logs) under HMG-API's mark, whose centre light shows the state at a glance:
  green all good, yellow changes to apply or a restart, red a problem (hooks not running,
  the boot guard), hollow safe mode, the cells going round while an install runs. Screens
  are rounded panels on a dark green glow, text is never smaller than 17 (the app's scale),
  and status dots are squares like the logo's cells. The header shows the gear (In P, Not in
  P) and how many changes wait. Mods: a card per mod with its switch; the chosen one's
  status, how many of its hook points load here ("12 of 14"), what it changes, a row per
  hook point and car command (loaded, limited to watch, never runs here, shared), View log,
  What it changes and Remove. Get mods: the catalogue as cards with search and filters,
  updates beside it (Check the USB stick is there now). A mod's choice settings are a
  segmented control. Settings: every page in cards; Updates is its own page (the automatic
  check, the car's own updates, USB); Safe mode is now Safety, with the boot guard's state
  and its reset, and the car functions no mod may touch. Shift to P shows the gear as P R N
  D. Safe mode and a tripped boot guard show a banner on every screen with the way out.
  Apply shows what changes grouped (warnings, mod updates, system files, settings, hook
  limits, network, notes) instead of raw engine lines. The progress screen lists every step
  with its square (done, now, to come). Every dialog, and the car command prompt, has the
  same look. The app is drawn in software: the units' GPU path swapped red and blue. Seen on
  an emulated head unit, not yet on a car.
- **HMG-API's tile has a new icon, and tells you when something waits.** The H as seven
  cells, its centre round; with safe mode on or updates found, the centre is hollow (the
  launcher shows it from its next redraw).
- **A damaged hook point catalogue file says which one, and the Car Report says map-car didn't
  run** (#470). On a 2022 Ioniq 5 (NEEV.USA, 260903) one of `maps/catalogue/*.json` was all zero
  bytes after the install had checked it, so every `map-car` stopped with "JSON: unexpected
  character '\u0000' at offset 0", naming no file, and the report summed it up as "null hook
  point(s) found". The error now names the file and says to install HMG-API again; the report,
  its Markdown and the issue link say "didn't run, <why>". By htunnicliff (#476). Tested off-car
  (`core/runtime/local-map-test.sh`, a new case that fails before this change).
- **The hook maps are on storage before they replace the old ones.** The install checks each
  copied map file's md5, but that check reads the copy back from memory, so it passed before the
  file was written out; a head unit that lost power soon after could keep a map file of all
  zeros, and every on-car mapping failed on it until a reinstall (#470). The install now syncs
  the new maps to storage before swapping them in, and again after. Tested off-car.
- **HMG-API no longer slowly fills `/data` or rewrites the same files every few seconds.**
  `hmgapid.log` used to grow forever: every request but `ping` added a line, and with home
  Wi-Fi on, the keeper's readings added one every few seconds (up to about 2 MB a day). Now it
  moves to `hmgapid.log.1` at 256 KB, and successful plain reads (`vehicle`, `version`,
  `whoami`, `setting-get`, `log`, `service-log`, `micom-log`) aren't logged at all; refusals
  and failures still are. A log that grew past 512 KB under an older release is emptied (a line
  says how big it was) instead of being kept as `.1`. The Car Report now reads both files.
- **Old reports are cleaned up.** `public/reports` keeps the newest 5 Car Reports and the
  newest 3 problem logs (each can be up to 16 MB), and says when it removes older ones.
  Copies on USB sticks are left alone.
- **Removing a mod removes its logs and service data** (`logs/<mod>`, `run/<mod>`). Before,
  they stayed on `/data` for good. Its settings still stay.
- **The home Wi-Fi keeper writes less.** `wifi.json` is written when it changes, or every 20 s
  at most to show the keeper is still running (it used to be every 2 to 10 s), and the list of
  networks it sees is refreshed at most once a minute. Tested off-car only.
- **Hook maps made again for 2.0, from each build's stock files.** 52 system builds (every
  US and Canadian car on 260903 or 261020, plus Korea, India, Brazil, Indonesia, Singapore,
  Japan and the Middle East where we have the files) now map all 631 hook points their apps
  have, in 24 apps, where many had only the 11 apps of earlier releases. A car whose map
  changed shows "not checked on this car yet" until its owner checks it again (the Ioniq 6
  Canada 260206 map was checked on a car before; its 148 new points weren't). Two maps no
  longer claim a USB point their software doesn't have (Ioniq 6 Canada 260206, Palisade USA
  260507). Off-car only.
- **No HMG-API install or update on a unit with NEMESIS, or with what an unfinished removal of
  it left.** The install already stopped on a new install with NEMESIS's binary, its app or its
  LivePatch script at `app_process`; it now stops on an update of an HMG-API that's already there
  too, so the two are never on a unit together. The owner wipes NEMESIS (which uninstalls HMG-API
  1.x with it), restarts, and installs HMG-API fresh. When HMG-API 1.x is on the unit, the message
  says to update it to 1.1.0 before the wipe: the wipe runs HMG-API's own uninstall, and before
  1.1.0 that could leave a unit that doesn't start (#397). It also stops, nothing changed, when a
  finished Wipe NEMESIS wouldn't have left something still there: `app_process.real`, or links
  from `/system` into `/data` (LivePatch's); the message names which, and the USB stick has its
  own toast for it. Not a stop, but a `warning:` line in `install.log`:
  HMG-API's files on `/system` with no install record (an install that stopped part-way; this
  install writes them again), `install-recovery.sh` lines that aren't HMG-API's (no stock build
  has the file), a `qb_runtime.sh` that isn't a stock version with HMG-API's block taken out
  (NEMESIS's boot hook named when it's that), and, checked last, `/data/nemesis` still there
  (nothing runs it without NEMESIS). Off-car tested only.
- **Get mods: HMG-API's catalogue on the head unit.** Mods tab → Get mods lists `catalog/`
  (each mod's own GitHub release, pinned by SHA-256 and author key) with what installing it
  would do here; Install downloads it over home Wi-Fi and installs it. No server of our own:
  the catalogue comes from `catalog/index.json` when there is one (`tools/catalog.py index`),
  else from GitHub's listing of the folder. Engine: `catalog`, `catalog-plan`, `catalog-install`.
- **Updates.** Mods tab → Updates (with how many) lists installed mods with a newer catalogue
  version, and a newer HMG-API release (on a pre-release, only that version's next ones), with
  its release notes, Update and Update all (each mod that can go; the ones that can't are listed
  with why). "Install anyway" is per mod and says for what: not listed for this head unit, or an
  author who isn't on the trusted list. A mod's row in the list says "update x.y.z". A new mod
  that takes over from an installed one (its `"replaces"`) shows as "Replaces <name> <version>
  → <version>" with a Replace button, and the confirmation lists the old mod's removal. HMG-API checks by itself each time
  home Wi-Fi comes up, at most every 6 hours (owner switch `no_update_check` turns that off), and
  can also download and stage the mods' plain updates then (`auto_stage_updates`, off by
  default): they wait aside until the owner applies.
  HMG-API itself only updates on the owner's tap: its update zip is checked against its
  release's `SHA256SUMS`, then against the release key as from a USB stick. Engine: `updates`,
  `update <id>... | --all | hmgapi`, `update-check`; `logs/hmgapi/updates.log`.
- **A mod can take over from another under a new id** (`"replaces"` in mod.json and its
  catalogue entry, as `requires`), when the old mod's author agrees: both signed with the same
  key, or the old key signs a step for the old id into the new mod's `key-handover.json`
  (`Signing handover <folder> <old key> <new key> <old id>`; `catalog.py add` records it in
  `"replaces_keys"`, and the install checks it, and that the package's own signed `mod.json`
  names the old mod and its installed version). The Updates list offers it to owners of the
  mod it replaces ("Replaces <name> <version>"), and once the old mod is out of the catalogue
  `update <old id>` installs it instead, off if the mod it replaces was off. Installing it removes the replaced mod in the same
  plan, after the new one is in, carrying over each setting the owner changed where the new
  mod has the same key and kind of value (a choice only if it's one of the new options); the
  next apply puts both into effect together. If the removal fails, the new mod stays off. A
  mod requiring the replaced one stops the plan, and the automatic check never stages a
  replacement. `catalog.py` checks the fields and copies them from the zip; a version bump
  adding them isn't auto-merged.
- **A mod can move to a new author key** without owners removing it: the old key signs
  `key-handover.json` (`Signing handover`), and an update by the new key goes in only when
  those steps lead from the installed key to it. The catalogue takes the new key the same way
  (`"key_from"`), always through a maintainer. So each mod can have its own key.
- **Dependencies are installed with a mod.** A mod's `requires` (copied into its catalogue
  entry by `catalog.py add`, and read again from the downloaded zip's `mod.json`) are met
  by what's installed, or by the catalogue's version, installed first; a required mod that's
  turned off is turned on. Loops, conflicts, a requirement newer than the catalogue's or not
  in it, an unreadable range, and a mod for a newer HMG-API are refused before anything is
  downloaded or installed. The result is checked as a whole: every mod that will be on keeps
  what it requires (an update that breaks another mod's range is refused), and conflicts count
  whichever side lists them. Every mod zip is downloaded and checked (SHA-256, signature,
  author key, HMG-API, car) before the first install. When a mod zip requires more than the
  plan said, nothing is installed and the new plan is shown for a second OK. Removing a mod
  others require says which won't load.
- **A first install from the catalogue needs a known author.** The catalogue isn't signed, so
  a new mod's author key from it must already be on the head unit's trusted author list (which
  only HMG-API's releases bring), or the owner says yes for that mod.
- **Staged updates wait for apply.** The automatic check stages only plain updates (nothing new
  installed or turned on, signed with the installed key) into `/data/hmgapi/pending/`, which
  nothing loads; `engine apply` puts them in place first and keeps the previous version in
  `/data/hmgapi/previous/`.
- **HMG-API's own HTTPS** (`/data/hmgapi/lib/libhmgapi_fetch.so`, `core/fetch`): Android 4.4's
  Java TLS can't reach GitHub, so the engine uses the unit's own `libssl.so` (TLS 1.2), on a
  socket marked for home Wi-Fi only, with its own DNS lookup on home Wi-Fi's server. Tested
  first as a mod on an Ioniq 5 US 260507 (HMG-API rc.10): the catalogue and three mods
  over home Wi-Fi, each with its SHA-256. Each socket has home Wi-Fi's mark and is bound to
  `wlan0`, or the call fails (never an unmarked socket on the main table's mobile data, even
  before the fwmark rule is in), with 20 s send and receive timeouts (connect, the handshake,
  each read). The DNS server comes from home Wi-Fi's lease (there only while its route is up,
  not a leftover `dhcp.wlan0.dns1`), asked on the same kind of socket. An answer the server
  didn't end with a TLS close counts only when its Content-Length or last chunk says it is
  whole; chunk sizes are hex digits only (a negative one passed the cap), and a broken body
  leaves no `.part`. Each call has its own answer file, opened `O_EXCL` and `O_NOFOLLOW`.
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
- **New hook point `androidauto.BtcmManager.connectivityStatus`** (with its class, `androidauto.BtcmManager`): GPM's
  `HfDeviceBTCMManager.IbtcmSetupConnectivityConnectionStatus(int, boolean, int)`, a
  synchronous call into the car's Bluetooth manager that GPM makes on the wireless Android
  Auto session's reader thread when the phone's pairing request comes in. When the manager is
  busy it can take several seconds, the phone's ping goes unanswered and the session ends
  (hmgapi-wireless-cp-aa#132); a mod can move the call off that thread. GPM's file list
  in every map now includes `com.broadcom.bt.jar`, the library the class comes from (DiPO's
  already did). So a unit whose `com.broadcom.bt.jar` was changed now runs without GPM's hook
  points as well as DiPO's; no known mod or package changes that file. `tools/check-maps.py`
  now fails a map whose `app_files` list for an app isn't the catalogue's `files`, since the
  car builds the map check's loader from that list.
- **Creta Electric India 260902:** with `androidauto.BtcmManager` and its method the map has 382 of 410 hook
  points. They come out the same from the stock files; with the 13 EV and sensor points, 15
  wait for a check on the car, so the map stays `mapped`.
- **An undone trial or a cut-off apply puts settings, live props and binds back too.** The
  journal kept only files and the state, so a trial's `persist.*` prop (or one set by an apply
  cut off after its settings) stayed set after "trial undone", the next apply took it for stock,
  and `engine restore` left it set. `binds.txt` wasn't rolled back either. The journal now keeps
  each one's value before, and `engine recover` writes them back.
- **Stock backups are checked before every use.** They're taken as the installer takes its
  own: copied beside, checked against the stock md5, then renamed, so a cut-off copy never sits
  under the backup's name. An app's odex backup has its md5 recorded now. A restore, uninstall or
  rebuild never writes a backup that isn't the recorded md5 (a short odex under a stock apk with
  no `classes.dex` crashed that app at every launch): a NEMESIS copy with that md5 stands in.
  Without one, only that file waits: it's left as it is, and the apply, restore or uninstall
  warns, naming the backup and the md5 it should have; the rest goes on. `engine status` shows
  it as CHANGED, with why and what to do (copy the stock file there and apply, or open an
  issue), until it's fixed. A damaged backup is never written back, and nothing overrides that. `engine restore` then ends with code 4, so
  an uninstall stops before removing HMG-API and leaves that file's record and backups in place.
- **Room is checked before an apply** writes anything, on `/system` and `/data`. If `/system`
  filled up anyway, `engine recover` removes the cut-off copy first and, when there's still no
  room, the file before its saved copy goes back, instead of failing at every start.
- **A damaged journal, or a saved copy that's gone, no longer blocks everything.** `engine
  recover` sets the journal aside (`state/journal.bad.json`) and says so; `engine status` and
  `engine keep` say what's wrong instead of failing.
- **More is refused unless `hmgapi.json overrides.allow_critical` lists it** (with a warning):
  `dalvik.*` and `persist.sys.dalvik.*` keys in `build.prop` and as live props
  (`"prop:<key>"`, e.g. the runtime switch `persist.sys.dalvik.vm.lib`), `framework-res.apk`,
  `libz`, `libcrypto`, `libssl`, the ICU libraries and data file, `libgui`, `libui`, `libEGL`,
  `libGLESv2`, `libhardware`, `libsqlite`, `libexpat`, everything in `/system/lib/hw/` and
  `/system/lib/egl/`, and `netd`, `mediaserver`, `logwrapper` and `e2fsck`.
- **HMG-API doesn't update itself while an apply is unfinished or a trial is in place**
  (`engine update-hmgapi`, `--force` included): `engine keep` or `engine recover` first.
- **A rebuilt app's Dalvik cache entry is the only one touched.** The clean-up also deleted
  other apps' entries whose names ended the same way, and the entry filled after a restore was
  always named `system@app@`, wrong for an app in `/system/priv-app`. Tested off-car only.
- **Launcher tiles keep their place and respect your layout.** Turning a mod off and on
  leaves its tile where you placed it — or places it in an empty slot again if you edited
  and saved the home menu while the mod was off — and removes it from the menu only when
  the mod is uninstalled. A new mod's tile is placed once, tiles you remove by hand stay
  removed, and if a profile's HomeSetting data is reset you can add tiles back from Edit
  Home (#303).
- **Home screen tiles update when a mod is turned on or off.** The home screen redraws once
  the next time you return to it, instead of after a restart. Mods' hooks in the launcher
  can ask for the same with `ModContext.reloadLauncher()`. New hook point
  `launcher.MenuList.new` (#304). Tested on a US Hyundai Ioniq 5 (260507).
- **Maps for every 2026 build we have stock files for, and hook point ids in one style.** 14
  new maps from stock files (Kia US/Canada 260903 among them), and every build mapped again:
  870 hook points that were missing on builds whose stock files have them are now mapped, so
  mods that need them (the EV readings and EV routing points, for example) load there. Hook
  point ids now read like the code they hook (`framework.BcmService.driverSeatHeatState`,
  `androidauto.SensorSource.shutdown`; `docs/hook-naming.md`). Old ids keep working everywhere,
  with a warning naming the new one, until a later release removes them, announced ahead. The on-car mapper reuses the
  names of a build with the same app (its name set), checked against the car's own classes
  and code (a reused class or field only while no other one fits as well), and the Car Report carries the car's name sets. The Ioniq 5 US 260903 map is
  marked checked on a car. Off-car only; the mapper and Car Report run on a car with the 2.0
  alpha build.
- **New hook points for active foreground mode, MICOM audio mode, and camera views:**
  `framework.ModeManager` (`.new`, `.currentMode`), `framework.ModeService` (`.currentMode`) and
  `framework.ModeServiceStub` (`.asInterface`), `framework.MicomAudioManager` (`.new`, `.audioMode`), and
  `framework.PgsService` `.isReverseStatus`, `.isDrivingRearViewOn` and `.isFrontViewOn`
  in `automotive.odex` (#293).
- **No mod reaches the car's safety functions** (the review of 2026-11-26). The rear
  camera, the 360 view (AVM/SVM), the parking guide lines (PGS) and the emergency calls
  (SOS, eCall) are built in as off limits (`hmgapi.engine.Protected`), with no owner
  override. No mod loads in their app processes (`com.hkmc.system.app.rearcamera`,
  `com.hkmc.telematics.ECall`, `com.hkmc.telematics.service`, and names that look like
  a camera or eCall app), at boot or live. The hooks mods put on in the zygote pass
  through there, and HMG-API adds nothing of its own. No mod may hook the camera and
  telematics classes that run in `system_server` (`com.hkmc.pgs.*`, `PgsService`,
  `TMUService`, `com.hkmc.tmu.*`, their MICOM protocols), declared or not. A mod that
  declares `framework.pgs_service*`, `framework.CarServices.pgs` or `framework.tmu*` isn't
  loaded. Names are from the US Ioniq 5 260507's stock files and logs.
- **Direct hooks are reported.** A mod's `Bridge.hookMethod`/`Hooks.findAndHookMethod`
  call outside its declared points still works outside the protected processes and
  classes (egmp-aa-ev 0.8.4 uses one as a fallback). It's logged once per process
  (`undeclared hook:`), and the Car Report has a `protection` section listing these, the
  refused hooks and the protected processes it saw start.
- **Guide lines a mod changed go back after a restart or the mod's removal.** The
  `guide_lines` command keeps their stock state in `state/guide-lines.stock` before the
  first change. The vehicle service puts it back at its start (retrying until the
  camera service answers) and keeps running while the file is there, and the uninstall
  puts it back too. Before, the state lived only in memory, so a restart while a mod
  held the lines off left them off.
- **Restarts, applies and installs only start with the car in P.** A restart takes the reverse
  camera's picture away for about a minute (Android shows it on these units), and on 2026-11-27 a
  NEMESIS install (no HMG-API) cut off by a shift into reverse left a unit that didn't start.
  `hmgapid reboot` (every restart: the app's buttons, the boot steps), `engine apply` when it
  changes files on `/system` (and so may stop system apps for the swap), `engine update-hmgapi`,
  and `install.sh` (every install route) read `gear.park` first. Not in P: refused (exit 75),
  nothing changed, no override. The way back to stock is never refused: `uninstall.sh` and
  `engine restore` warn and go on, so a car whose map reads P wrong can always uninstall; the
  USB uninstall then doesn't restart, and says to restart once in P. No reading (the
  vehicle service isn't up yet, or the car doesn't answer): `hmgapid reboot` and the
  engine refuse (exit 76) unless told `--gear-unknown-ok`, which the app passes once the owner
  says the car is in P; the USB, NEMESIS and adb routes, with no one to ask, warn and go on. The
  app tells the owner to stay in P until it's done, as does the USB installer's toast.
- **HMG-API's vehicle service always runs** (`hmgapi.vehicle.Hub` in `ps`), not only while a
  mod reads the car, so the checks above get the gear wherever the car gives it: one more
  process on every unit, with no mod needed. Before HMG-API's own service is up (a first
  install from the USB stick), the installers read the car's system service straight
  (#489's `stock_gear_park`).
- **The restart after a boot-time rollback waits for the car to be parked**, in the background
  (the boot never waits): HMG-API's parked state, or in P with the car off (in P for two minutes
  when the power status can't be read). Until then the app shows Restart needed; with no gear
  reading for 10 minutes there's no restart, and the app's Restart asks the owner.
- **A cut-off install leaves less behind.** `install.sh`, `uninstall.sh` and the USB installer
  ignore a closed output pipe and hang-ups (a screen that closed under them, an adb that
  dropped), and sync each file before renaming it into place, so a reset right after never
  leaves an empty `app_process`. The USB installer's restart waits while the car isn't in P.
  Tested off-car only: what shifting into reverse does to a running install on a car is still
  to be checked (`docs/car-test.md`).
- **Safe mode: every mod off at once, nothing removed** (review of 2026-11-26). While
  `/data/hmgapi/SAFE` is there, the runtime loads no mod's hooks, hmgapid runs no mod's
  service (boot-start ones included, even before the engine has run), the mods' apps are
  turned off and their network rules come out, except a rule to adbd's port, so adb over the
  hotspot stays reachable. HMG-API, its own hooks and its app stay on. The mods' file changes
  stay. On and off: `hmgapid engine safe on|off` (root, adb, the app), Settings → Safe mode,
  or the file by hand; the top bar says "Safe mode: mods off". Before, the only switch was
  `hook/disable`, which turns off hooks only (HMG-API's own too) and was documented only in
  `core/README.md`; mods' services, apps and network rules kept running.
- **The boot guard turns safe mode on.** Its first trip (3 failed starts in one boot, or 6
  in a row) writes `SAFE` and starts the count again, so HMG-API's own hooks (its tile, its ★
  choice, the update block) get one more try without any mod; a trip in safe mode turns the
  hooks off as before. `engine safe off` resets the counters.
- **Service logs stay capped while the service runs.** hmgapid read a service's log size only
  when it started it, so a service that kept running wrote forever (a looping `echo` under the
  real hmgapid: 885 MB in 8 s). Output now comes through a pipe hmgapid reads: 256 KB, then
  `.1`, and at most 256 KB kept a minute (a line says how much was left out). HMG-API's own log
  (LogKeeper) is capped the same way, and keeps each mod's lines to 300 a minute so a mod
  logging on a hot path can't push HMG-API's own lines out.
- **Mods' services run at a lower priority**: nice 10 and the lowest best-effort I/O class,
  unless the service asks for `"priority": "normal"` in `mod.json`. HMG-API's own services
  are unchanged. A service gets only fds 0-2.
- **Recovery without the screen** in the wiki: Troubleshooting's "Stuck on the boot animation,
  no home screen, or an app keeps crashing" (adb first, safe mode, `hook/disable`, `/data`
  full, back to stock) and Uninstalling's no-screen route over adb. A USB stick can't trigger
  any of it: Android mounts it, after the point where such a unit is stuck.
  Tested off-car only, not on a car: the engine's safe mode, network and priority checks
  (`core/runtime/safe-test.sh`) and `tools/test-all.sh --fast`; hmgapid's and the zygote
  wrapper's new checks run under qemu-arm (`core/hmgapid/test.sh`, `core/zygote/test.sh`).

## 1.1.0 (2026-11-28)

1.1.0-rc.10's code: only the version, this heading and the release notes changed. It is the
last release checked with NEMESIS (1.17.1, on a car with rc.10); HMG-API is separating from
NEMESIS (Discussion #444), and later releases aren't checked against it. Everything new since
1.0.2 is in the entries below, from 1.1.0-beta.1 to 1.1.0-rc.10.

**Tested on:** 2023 Hyundai Ioniq 5, US, head unit software 260507, NEMESIS 1.16.9.
On-car check on 2026-11-28 using signed test build `test-release-110-1` (commit `cdfd4f4`):
HMG-API and bundled mods updated successfully; the Manager app, wireless connection and ADB
were confirmed working.

**Bundled mods:** Wireless CarPlay + Android Auto 2.2.0 (2.2.0-rc.9's code), ADB 1.0.1
(1.0.1-rc.1's code), NEMESIS in the app menu.

## 1.1.0-rc.10 (2026-11-25)

- **No owner-facing way to force an unknown `app_process`, for now.** An empty `HMGAPI/FORCE`
  file on the USB stick no longer forces the USB install or the NEMESIS package, and the
  refusals no longer say how to force: an `app_process` not in `stock.txt` is refused with
  nothing changed (install and uninstall). The refusal says HMG-API hasn't checked that build
  yet and asks the owner to open an issue with the line, the car and its head unit software;
  the USB installer's toast says the same in short. The build then goes into `stock.txt`. Forcing past that check is how #397's unit lost its last stock file.
  The override stays in the scripts for maintainers (over adb), and the stick file's lines are
  commented out, not deleted, to put back later. Tested off-car only.
- **The stock `app_process` list names what it covers** (`install/common/stock.txt`). It held one
  line, labelled "Kia EV6 US 260507". That one md5 is the stock `app_process` of every Gen5W
  system image checked so far: HMC, ECOHMC, KMC and ECOKMC for the US and Canada (260206, 260507,
  260903) and KMC and ECOHMC for Korea (260902). So cars on those builds were already taken for
  stock; the label said otherwise. The file now says which builds were checked and which
  weren't (Genesis, India, some Korean images, the newer Hyundai and Kia images). Nothing the
  installer does changes.
- **Updating over an older release installed with `HMGAPI/FORCE` on NEMESIS 1.17 no longer
  stops Android from starting** (#397, a Korean 2020 K5). Releases before #396 refused NEMESIS
  1.17's LivePatch script at `app_process` as an unknown build (md5
  `f0fa894f6898c28850bfcebfb8db69d0`); forcing them kept that script as HMG-API's stock copy and
  backup, and the stock binary stayed only in `app_process.real`. rc.9 took that for an update
  and wrote its wrapper over `.real`: the wrapper ran NEMESIS's script, the script ran the
  wrapper, and no zygote started, with no stock `app_process` left on the unit. Now a stock copy
  that is NEMESIS's script means installing again from `.real` (a known stock build, or forced),
  as a new install that keeps the engine's backups; the backup is taken again when it's the
  script; with no stock binary in `.real` the install is refused even when forced. The install
  checks the stock copy once more before any wrapper is written, and the uninstall never puts the
  script or a wrapper back as stock, even forced. Tested off-car (the K5's sequence reproduced
  with rc.9's scripts, then fixed); not on a car.
- **The same repair when NEMESIS was uninstalled after the forced install** (#406 review).
  NEMESIS's uninstall moves `app_process.real` back to `app_process`, so the stock binary is
  there and the stock copy and backup are still its script. The install looked only in `.real`
  and refused, which left the older release's own uninstall as the one way out: that asks for
  `HMGAPI_FORCE` and then writes the script over `app_process` with NEMESIS gone. Now it installs
  again from `app_process`.
- **A stock `app_process` must be a binary, and a backup must be the bytes it was copied from**
  (#406 review). The install and the uninstall share one check (`lib.sh`, `not_stock`): an HMG-API
  wrapper, NEMESIS's script, any other script, an empty file and a missing one are all refused,
  forced or not, so an empty `app_process.real` or another tool's script is never kept as the
  stock copy. The backup is copied beside its name, checked and renamed, so an install that fails
  or is cut off there no longer leaves a short file that the next install keeps and a forced
  uninstall puts into `app_process.real`; a short one from an earlier release is taken again,
  and the uninstall puts back the stock copy the wrapper runs instead. That check now runs before
  anything on `/system` is written. On a unit rc.9 already broke, the uninstall no longer says to
  install again first (the install refuses the same unit): it says no stock `app_process` is
  left and what that takes. Tested off-car only (sh and dash); not on a car.
- **A test that tries every order of events** (`tools/zygote-orders.py`,
  `install/common/orders-test.sh`). It runs the real install and uninstall scripts, this tree's
  and 1.0.2's, rc.8's and rc.9's from their tags, on a made-up head unit through every order of
  installs, forced installs, uninstalls, restarts, NEMESIS 1.17 installed and uninstalled, firmware
  installs and factory resets, and installs with a copy cut off, and follows what the zygote start
  would run after each. With rc.9's scripts it finds #397's K5 three events in, and the same
  mistake by other roads; it fails when this tree's install or uninstall is the step that leaves
  no zygote. `ORDERS_FULL=1` goes seven events deep, for before a release.

## 1.1.0-rc.9 (2026-11-24)

- **The missing-stock-copy rescue works for every HMG-API version, and can't be forced
  past** (#398 review). #399 recognised the leftover wrapper by this release's md5, which
  rc.6 to rc.8 share; rc.5 and older ship other bytes, so their units were refused, and the
  refusal suggested `HMGAPI/FORCE`. Forcing then took the old wrapper for an unknown stock
  build, deleted HMG-API's stock backup as an old firmware's and kept the wrapper as the
  "stock" copy, leaving no stock `app_process` on the unit for #397's stick. Now any HMG-API
  wrapper (each version names `app_process.hmgapi-stock`) without its stock copy is rescued
  from the backup the same way, before `HMGAPI_FORCE` is looked at, and refused with a
  pointer to #397 when there's no backup. Tested off-car; not on a car.
- **A factory reset no longer leaves HMG-API with a wrapper for a stock backup, and a forced
  install can't keep a wrapper as the stock copy** (#400 review). A head-unit factory reset
  wipes `/data/hmgapi` (its stock backups) while HMG-API stays on `/system`. Reinstalling then
  took the missing backup from `app_process`, HMG-API's own wrapper, so the uninstall refused
  ever after. With an older wrapper on `/system` the install refused it as an unknown build and
  suggested `HMGAPI/FORCE`, and forcing copied that wrapper over the stock copy: the wrapper then
  ran itself and Android couldn't start. Now any HMG-API wrapper with its stock copy there is an
  update, a missing backup comes from the stock copy, a backup that is a wrapper is taken again,
  and a stock copy that is a wrapper is refused even when forced.

- **Installing puts back a missing stock copy of `app_process` instead of taking it for an
  update** (#398 review). HMG-API's zygote wrapper is the same bytes from release to release,
  so after an older uninstall on NEMESIS 1.17 and one restart, `app_process.real` was still
  that wrapper with `app_process.hmgapi-stock` gone, and installing again took it for an
  update: it never made the stock copy, said "installed", and the next restart couldn't start
  Android. Now the install counts as an update only when the stock copy is there. Our wrapper
  without one gets it back from `/data/hmgapi/stock` (a plain uninstall keeps it) when that's
  a known stock build, checked by md5; with no usable backup (uninstalled with `--purge`) the
  install refuses, changes nothing, and points to #397. The same holds without NEMESIS.
  Tested off-car (`install-test.sh`, with the wrapper byte-identical to the installed one);
  not on a car.

- **HMG-API works under NEMESIS 1.17's LivePatch, and uninstalling no longer stops Android
  from starting there.** NEMESIS 1.17 puts its own script at `/system/bin/app_process`
  (its watchdog writes it again on every boot, LivePatch package or not) and runs
  `app_process.real`, which holds the binary it found there first: stock, or HMG-API's
  wrapper. The installer and uninstaller only knew `app_process`, so on such a unit:
  - uninstalling put the stock binary over NEMESIS's script and deleted
    `app_process.hmgapi-stock`. The next boot worked; then NEMESIS's script came back,
    `.real` was still HMG-API's wrapper, its stock copy was gone, and the zygote could not
    start on any later boot (no safe mode helps: the chain is the same). Getting out needs
    adb and a stock `app_process`.
  - an update wrote the new wrapper where NEMESIS overwrote it at the next boot (`.real`
    kept the old one);
  - with NEMESIS 1.17 there first, the install refused (`app_process` isn't a known stock
    build).

  Now both recognise NEMESIS's script (`# NEMESIS LivePatch` on its second line,
  `lib.sh` `zygote_files`) and work on `app_process.real` instead: the wrapper goes there,
  the stock bytes it held are the backup and `app_process.hmgapi-stock`, and the uninstall
  puts them back there. NEMESIS's script is left alone. When an older HMG-API's update or
  uninstall wrote over NEMESIS's script before the next boot (so `.real` still holds an
  older wrapper), both files get the wrapper, or both the stock bytes: whatever the next
  boot runs ends at stock. That also rescues a unit an older uninstall left this way, if
  this release is installed before it restarts. Without NEMESIS's script nothing
  changes. Mods can't change `app_process.real` (`Engine.HMGAPI_OWNED`). The uninstall
  that runs is the one saved at install, so **on NEMESIS 1.17, update HMG-API to this
  release before uninstalling it.** Tested off-car (`install/common/install-test.sh`:
  HMG-API then NEMESIS, NEMESIS then HMG-API, an update between, NEMESIS's boot after
  each step); not yet on a car.

## 1.1.0-rc.8 (2026-11-20)

- **Comes with wireless CarPlay + Android Auto 2.2.0-rc.9** (it needs this RC): #91's fix (an iPhone
  can be picked again after an Android phone) and the projection AP from HMG-API.
- **hmgapid takes its version from Engine.java** at build (#370): a release sets it in one place.
- **HMG-API brings up the projection AP for mods that ask** (`"wifi": {"projection": true}`).
  On some builds nothing starts the access point wireless Android Auto joins (apMode 2): on a
  US Sorento PHEV (MQ4PHEV 260507, #314) Android Auto saw no AP when the phone's Bluetooth
  came back, never sent the phone the Wi-Fi details, and didn't try again later. HMG-API's
  Wi-Fi keeper now starts it from boot, as soon as Android's Wi-Fi service is there, once each
  boot, with the name and key the phone is told (the rc.5 hook). It's left alone when it's
  already up, while a Wi-Fi client is on (the car's own, or home Wi-Fi's), and after its first
  start that boot. Bringing Wi-Fi up is HMG-API's job now, not a mod's. The keeper (`hmgapi
  wifi`) starts from boot instead of after Android, home Wi-Fi included. The ask brings the
  hotspot feature with it.
  - **Back after QuickBoot:** a QuickBoot resume is the same boot, so the keeper also
    checks the AP again when the head unit comes back from a suspend.
  - **A mod attaching a phone asks again:** `hmgapi.hook.Wifi.projectionAp(context, who)`
    starts the AP right then, the way the stock apps do, if the car turned it off since,
    a plain hotspot is on, or the car's own Wi-Fi client has the radio. Only home Wi-Fi
    keeps the radio while parked (it brings the AP back itself). The Wireless mod calls it
    before every CarPlay attach, where it used to start the AP itself.
  - **Fewer tries when it can't come up:** every 2 s for about a minute, then every 30 s.

  Off-car only.

## 1.1.0-rc.7 (2026-11-19)

- **Comes with wireless CarPlay + Android Auto 2.2.0-rc.8** (it needs this RC's hook points): more
  Kia and Hyundai builds, wireless ending when you park and leave, the "connect a phone" popup
  fixed. No other change from rc.6.

## 1.1.0-rc.6 (2026-11-19)

- **"Install anyway" now covers a mod's patch sets too.** A mod's `patches.json` can list the
  builds it has a set for (`"cars"`); on a head unit missing there, every plan was refused
  ("doesn't support this head unit") even after the owner chose Install anyway, while the
  mod's hooks still loaded. So the mod ran half-installed: its code without its system files
  (seen on a US K5 with the Wireless mod: no audio converter, so CarPlay failed as soon as
  music started). With `overrides.ignore_system` set for the mod, a missing set is now a
  warning, and a plan whose changes need no set (props, added files, merges onto any version)
  applies. A change made against a set's stock files still refuses the plan, and now says why
  ("<mod> has no patch set for this head unit ... turn <mod> off, or install a version made
  for this car") instead of blaming a NEMESIS package.
- **Record a problem** (Logs tab; `engine problem record [--crash-dumps] [--usb] [--seconds N]`,
  `engine problem stop`): for an owner with an issue (a crash, CarPlay with no sound) to send to
  whoever helps them. The page says what it takes before it starts; the owner makes the problem
  happen and stops it (30 minutes at most). The file (`problem-<car>-<stamp>.txt`, on the USB stick
  and in `public/reports`) holds the unit, the mods and the md5 of the libraries their native
  patches are for, HMG-API's errors, and logcat lines (main and system) from crash, CarPlay,
  Android Auto, audio, Bluetooth connection, Wi-Fi hotspot and HMG-API tags only, every other line dropped and only
  counted; messages are scrubbed (addresses, numbers, VIN, phone ids, GPS positions). Always in
  it: HMG-API's state (hook switches, the boot guard, its own kernel lines from each start) and
  each mod's added system files with whether they're there. The owner picks the rest, each off
  by default and said what it takes: crash dumps (the newest 5 tombstones, cut to the crashed
  process, signal, registers, backtraces and the map near the fault; no stack or memory, no log
  lines), Android's crash reports (`/data/system/dropbox`: app and system crashes, freezes and
  native crashes, kept across restarts, so a crash while the head unit starts is there; the
  newest 10, cut to header and stack trace), and the kernel log. With recording off it
  collects at once, for a problem that already happened.
- **New hook point `framework.activity.start_activity_for_result`** (`android.app.Activity`,
  `startActivityForResult(Intent, int, Bundle)`, which `startActivity` goes through too), in
  the base map for every car. First user: the Wireless mod, whose wireless features make the
  car's "connect a phone" popup (`com.mobis.system`) open an app the US/Canadian builds don't
  have; it sends that one intent to Phone Projection's own Device Connections page.
- **The boot guard no longer mistakes quick restarts for crashes.** It turned HMG-API's hooks
  off after three zygote starts in a row that didn't last 120 s, so restarting the head unit
  (or switching the car off) within two minutes of starting, three times, as during an
  install, an apply and a restart, turned them off with nothing wrong (seen on a US K5; the
  v1.0.1 and v1.0.2 notes describe the same). The zygote wrapper now also keeps the kernel's
  `boot_id` with a count for that boot (`/data/hmgapi/hook/boot`): three failed starts within
  one boot (a hook crashing the system: init starts the zygote again in the same boot) turn
  the hooks off as before, and starts across restarts count only toward six in a row, which
  still stops a loop of full restarts. With no `boot_id`, every start counts as before.
- **Maps from rc.4 and rc.5 Car Reports: the newest hook points on five builds.** Ioniq 6
  260206 (Canada and US, #354, #319: two cars, same points) and Elantra `CN7PE` USA 260507
  (#252) now map all 391 points; Genesis G70 USA 260507 (#2) and Palisade USA 260903 (#54)
  gain the 26 and 8 points their older reports lacked, and the points those maps had from
  before code signatures (#233) are now confirmed. Genesis G70 Canada 260903 (#231) gains
  the 30 framework points; its 10 newest DiPO and GPM points stay missing, since this car's
  EPP replaces the projection apps and their stock files aren't known yet. Off-car only.
- Add the Palisade USA 260507 hook map: 343 points checked in the November 5
  owner Car Report and eight more resolved off-car. Keep the map marked `mapped`
  and explicitly list the 40 newer, unresolved points as missing.
- **A mod's settings save themselves; no more "Save settings" button.** Changing a
  setting and pressing Apply changes without saving first lost the change. Now a switch
  or choice saves when tapped, a text or number field when you tap Done or move on, and
  anything still being typed is saved before Apply changes runs, before another tab or
  mod is shown, and when you leave the app. A value that can't be saved (a number field
  with letters) stops Apply and says why. Fast taps no longer start overlapping saves or
  show "Changes not applied" twice. Built only: not tried on a car.
- **Installing a mod from Updates could stop at "engine error: java.io.IOException: rename
  …/.features/….xml.tmp"** (the wireless mod, and any mod with `"feature_flags"` or
  `"wifi"`). Back from Updates, the app checked what would change twice at once, and both
  runs wrote the mod's new feature file through the same temporary file. Opening HMG-API
  again and applying worked. Now only one engine run happens at a time (`state/engine.lock`;
  a run waits up to 15 minutes, then says which run is still busy), each run writes its own
  temporary files, and the app checks once. A plan could also wipe the folder an install
  or USB scan was using; the lock fixes that too.
- **Home Wi-Fi's "Connect now" can run until you drive off.** The page has a "Turn off
  after [30] minutes" box (the minutes and the box are remembered); unticked, home Wi-Fi
  stays on, with wireless CarPlay and Android Auto off, until you shift out of P, tap
  Back, or the head unit restarts. Leaving the app doesn't end it (it never did: the
  keeper runs on its own). `hmgapid wifi now 0` is the same from a shell; minutes with a
  leading zero (`030`) are read as decimal. The status line says "connected" instead of
  "connected (the car is off)", since Connect now runs with the car on. Off-car only.

## 1.1.0-rc.5 (2026-11-19)

- **The older Hyundai models on 260903, US and Canada: a hook map from stock files**
  (`maps/hyundai/hmc/usa/260903`, all 391 points with code signatures). One system image
  serves 25 models in both countries: Elantra (and Hybrid), Sonata (and Hybrid), Santa Fe
  (and Hybrid, Plug-in Hybrid), Kona, Kona Electric 2020-21, Ioniq (Electric, Hybrid,
  Plug-in Hybrid), Venue 2020-22, Veloster N and Palisade 2020-22 (#320). Their maps for
  260507 (US) and 260206 (Canada) stay for cars not yet updated. Waiting for a check on a car.
- **Maps for five more cars, from Car Reports.**
  - The Korean Avante (`CN7`, #275) has the same 18 stock files as the Korean Hyundai
    260902 map, and a US Ioniq 6 on 260206 (#319) has the same files as the Canadian
    Ioniq 6 260206 map: `CN7.KOR.` and `CEEV.USA.` join those maps' products. #319's
    report also confirms the Canadian map's 9 points that were mapped before code
    signatures, so none are unconfirmed now.
  - New maps: the facelifted Avante in Korea (`CN7PE.KOR` 260902, all 351 rc.4
    points, #297), the Creta Electric in India (`SU2IEV.IND` 260430, all 351, #325)
    and the Ioniq 6 in Korea (`CEEV.KOR` 260902, 333 of 351 from a 1.0.2 report, #310).
    Each one is waiting for a check on a car.
  - `tools/report-map.py` leaves out points that aren't in the catalogue, from a fork
    or a local build (#325's report carried 127 of them), and says how many.
  - The EV6 India map (#295) lists the 9 Phone Projection service points (#331) as
    missing, like the other maps made from Car Reports; it claimed all 391 before.
- **Kia EV6, India 260430 (`CVEV.IND`): a hook map** (`maps/kia/ev6/ind/260430`): 283
  points from stock files plus 68 from two agreeing Car Reports from one car, all 351
  of rc.4's points. The 283 pass the check on that car; the full map waits for one.
  The 31 points newer than the reports are listed as missing (#295).
- **Hook points for Phone Projection's service** (`framework.pp_service.*`: `PPService` in
  system_server, binder `phoneprojection`): `connect_pp`, `disconnect_pp`,
  `cancel_connection_pp`, `send_connect_pp_from_bt` (Device Connections), `on_wireless_connected`,
  `on_wireless_disconnected`, `aa_connected_address`, `cp_connected_address`. Every CarPlay and
  Android Auto connect, from any screen, and every wireless session report goes through it;
  the Wireless mod's projection manager (which phone projects) uses them. Mapped on the 17
  builds with stock files, missing on the Car Report maps until a newer report maps them.
  Off-car only.

- **The `parked` reading works without a mod asking for car events.** The vehicle service
  only followed the power and gear for the parking rule when a mod declared
  `"car_events"`, so on a car where none did, `parked` stayed 0 (a US EV6: switched off,
  door closed, no "car off" in the vehicle log). It now follows them whenever the map is
  ready; an event no mod asked for is still only logged. A door already open when the car
  goes off counts as "opened" (a test for that order).

- **A swapped voice button no longer leaves the car's voice assistant to start by
  itself.** A binding's `send` injected the key with scan code 0. For a sent hold of
  the voice button, the car makes the long press itself
  (`ModeKeyDispatcher.generateLongKeyEventForPtt`: device 5, the real button's scan
  code), and Android pairs a key's up with its down by device, source, key code and
  scan code, so HMG-API's up never ended that down: the button stayed down in the
  window on screen (Android Auto). The next key the car or HMG-API consumed, or the
  reversing camera taking the screen, made Android cancel it there, and GPM took the
  cancelled up for a release and started the car's own assistant, minutes later and
  with no press. A sent key now carries the press's scan code when it is the same
  button; for another button, a car repeat with a different scan code is logged, and
  the input log line says the scan code sent (#301).
- **Car events: mods can tidy up when you park and before the head unit shuts down.**
  A mod asks for them in mod.json (`"car_events": {"parked": {"script": "bin/x.sh"},
  "shutdown": {}}`): its script runs (as the user it gives, with its own log), its apps
  hear `hmgapi.intent.action.CAR_EVENT`, and its hooks get them through
  `ModContext.onCarEvent`.
  - `parked`: the car is off, in P, and by the owner's rule (Settings > Vehicle >
    "When the car is parked"; `hmgapid park-rule`) a door opened and then all four
    closed (the default), all four are closed, or they've been closed for a minute or
    five. The head unit stays on after you switch off, so the default waits for you to
    get out.
  - `unparked`: the car is switched on again after `parked`, before the head unit shut
    down, so a mod can bring back what it put away.
  - `shutdown`: the head unit is about to shut down. HMG-API answers the car's own
    system-off (it registers as a responder only while a mod asks), gives scripts 6 s,
    then lets the shutdown go on; the car never waits more than its own 10 s.
  - `wake`: back from a QuickBoot suspend, where apps kept running through the off.

  New readings `power`, `doors.closed` and `parked`. Car Check shows every car event.
  New hook points: the power service (`framework.power_service.*`,
  `framework.power_listener*`, `framework.car_services.power`), the door status
  (`framework.bcm_listener_stub.doors`), and for Wireless CarPlay + Android Auto's
  teardown GPM's ByeBye and wireless reconnect (`gpm.connection_manager.*`,
  `gpm.receiver_service.connection_manager`, `.wireless_explorer`, `.on_create`,
  `.connect_wireless_session`, `gpm.wireless_explorer.*`) and DiPO's
  `dipo.carplay.disconnect` and `.restart_bonjour`: mapped on the 17 builds with stock
  files, missing on the Car Report maps until a newer report maps them. Off-car only.
- **Home Wi-Fi while the car is off.** A new owner switch (HMG-API app, Settings > Home Wi-Fi,
  off by default; it turns the car's own Wi-Fi client feature on, one file and a restart): when
  the car has been off for 30 s (its screen goes dark with it, and the stock apps end projection
  then) or is parked (car events), the projection hotspot goes off and the car's own Wi-Fi
  client joins your home network; the moment you switch on, it's the other way round, the
  hotspot as it was. "Connect now" on the page (`hmgapid wifi now [minutes]`, `back`) does the
  same with the car on, in P only, until back, out of P or the time is up (30 minutes by
  default). While joined, the car's own traffic stays on mobile data
  (HKMC's `mobile_hipri` keeps its services there; HMG-API puts the default route and DNS
  back); only HMG-API and mods that ask (`"wifi": {"home": true}`) use home Wi-Fi. The page
  adds and forgets networks (in Android's own Wi-Fi config; a key needs P) and lists what home
  Wi-Fi saw. The client library has `homeWifi()` / `homeWifiUp()`. Tried on a US EV6. (A
  client next to the hotspot, on a second interface, was tried first and dropped: on these
  units' driver the hotspot's channel moved whenever it scanned, and any hotspot restart left
  it unusable until a restart.)
- **Mods never use the car's mobile data**, DNS included: every enabled mod's apps (by
  uid) and services (now run with HMG-API's group 2950/2951) are refused on `rmnet`, and
  their lookups can't reach the car's DNS servers. Internet for mods is home Wi-Fi only;
  `overrides.allow_cellular` lets the owner allow one mod, with a warning in the plan.
  This changes mods that used mobile data until now.
- `hmgapid wpa` (the keeper's helper: a `wpa_supplicant` control command), and `hmgapid wifi
  saved|seen|join|forget|now|back` for HMG-API's app (a key only ever in the keeper's
  environment).

- **Wireless CarPlay and Android Auto on the older Hyundai and Kia builds: the
  projection AP gets the name and key the phone is given.** On the US 260507, Canada
  260206 and Korea 260902 `hmc`/`kmc` builds (Sonata, Santa Fe, Elantra, K5, Sorento, Niro...),
  `NetworkManagementService.startAccessPoint` has no branch for the connectivity AP
  (apMode 2), so it came up with the hotspot's own name and key, and the phone, told
  `ConnectivitySSID`/`ConnectivityPSK`, never joined (#159; a Korean Palisade too).
  HMG-API now hands it a copy of the config with those in it, and on the config's own
  channel even when the hotspot is set to 2.4 GHz, as the newer builds do; the saved
  hotspot settings aren't touched, and builds that have the branch see no change. New
  hook points `framework.network_management_service.start_access_point` and
  `framework.wifi_configuration.ap_mode`, `.connectivity_ssid`, `.connectivity_psk`,
  `.is_24ghz_band`:
  mapped on the 17 builds with stock files, missing on the Car Report maps until a
  newer report maps them.

## 1.1.0-rc.4 (2026-11-17)

- **Catalogue updates merge themselves.** A pull request that only moves an existing
  entry to the mod's next release (same author key, a newer final version, a signed
  release of the mod's own repo, nothing else but the package's own description) is
  merged once the Catalogue check passes (`tools/catalog.py bump`,
  `catalog-automerge.yml`). New mods and anything else still wait for a maintainer.
- **The vehicle service's per-drive guards reset on a new drive (#269, lemoyneiv).** With
  QuickBoot the service lives across drives, so a dismissed startup notice, a manual stop
  or a conditioning timeout from one drive blocked the next. A resume from suspend
  (`elapsedRealtime` moving while `uptimeMillis` doesn't) or EV ready going off now
  resets them, stops conditioning still running, and clears cached readings.
- **Routed battery conditioning waits for the car to be 18 minutes out (#270,
  lemoyneiv).** For a fast charger farther away, the battery accepts the route and waits;
  the activation timeout now starts only within 18 minutes, instead of timing out while
  the battery is still waiting.
- **The vehicle service's socket and readings (#271, lemoyneiv):** a failed `accept()`
  no longer spins, a connection is shut down both ways before its fd is closed, `speed`
  and `moving` are at most 100 ms old (was 250 ms), and the startup notice's dismissal
  is sent again a few times while parked, as the car can put it back.
- **`outside_temp` ignores -40 (#180, zpoon):** climate control's raw zero right after
  the car wakes, the same in °F and °C, was passed on as a reading.
- **The Ioniq 5 `NEEV23SE` on US 260903 uses the Ioniq 5 2023 map (#268, lemoyneiv).**
- **Catalogue:** CarPlay Keys (DeFlight, LLC; #249, now 1.5.0, #284) and Comfort &
  Startup 1.1.1 (lemoyneiv; #272), with their author keys.
- **Maps from Car Reports: Elantra `CN7PE` (USA 260507), Elantra N 2024 `CN7NPE` and
  Kona `OSPE` (USA 260903), Niro EV `SG225EV` (Canada 260206).** All 351 points each,
  from rc.3 reports with code signatures (#252, #254, #257, #261), in the base map's
  form: each differs from the base map in 1 to 4 points. Their builds' stock files
  match no other map's. `SystemCheck` knows the three new model codes (`CN7PE`,
  `CN7NPE`, `SG225EV`).
- **Ioniq 6 Singapore 260907: 312 points, up from 305**, from two rc.3 Car Reports
  (#265): the Phone Projection helper, the panel's test switch and the split-screen
  item type, every smali-only point with its code signature. The 39 still missing are
  in this build's button settings and iAP2 server, whose code differs.
- **Genesis G70 Canada 260903 and the Korean Hyundai build (Sonata, Santa Fe,
  Palisade, 260902): all 351 points**, from rc.3 Car Reports (#231, #276) with the
  same stock files as their maps: the G70 up from 277 (3 apps weren't in the first
  report), the Korean build up from 341 with its 7 unconfirmed points confirmed by code
  signature. Both maps keep their folder and products.
- **The Canadian Ioniq 5 on 260903 uses the US Ioniq 5 2023 map.** Its 18 stock files
  are the same as that map's (Car Report #274), so `NEEV.CAN.` joins its products.
- **Hyundai Ioniq 6 (`CEEV`), USA 260507: a hook map** (`maps/hyundai/ceev/usa/260507`),
  made with `tools/map-car.py` from the car's stock files, with the 4 newest 12 V battery
  points (`framework.hscan_service.battery_12v_*`) and the smali-only points' code
  signatures from an rc.3 Car Report (#253): all 351 points. Its apps are the same files as
  the Canadian 260206 build's. `verify-map` passed on the car (343 of 343 with 1.0.2, and
  351 of 351 against the car's own map with rc.3); it waits for a check on a car with this
  map.
- **A file a mod added, deleted by something else, no longer blocks uninstall and apply
  (#226).** The file wasn't there before HMG-API added it, so gone is its stock state:
  restore and uninstall go through, and apply puts it back. Seen with the wireless mod's
  `libleafiaaac.so` after an old package's uninstall deleted it.
- **`engine apply --force` writes back owned files that were deleted or changed outside
  HMG-API (#103),** as its hint says. Before, a file whose rebuilt bytes matched HMG-API's
  record was "same" and never written, so `--force` ended with "nothing to do".
- The Ioniq 6 on 260903 (USA and Canada) is checked on a car. `hmgapid engine verify-map`
  passed all 351 points on a US car (`CEEV.USA.0000.V016.010.260903`), so the map runs
  without "Try unchecked maps".
- **The Ioniq 6 on 260903 has all 351 hook points, in Canada as well as the USA.** The
  shared `hyundai/ceev/usa/260903` map (products `CEEV.CAN.` and `CEEV.USA.`) listed the 4
  `btsettings.projection_helper` points missing: they were looked for in class `iP`, which
  has none of them. The cars' own mapper found them in `iO` (Canadian Car Reports, same 18
  stock file md5s as the map's), so the map now names `iO` and the four methods are the
  base map's. A Canadian car needs no map of its own and no mapping to the USA: its product
  `CEEV.CAN.0000.V016.010.260903` already picks this build's map.
  The panel's test switch (`panel.test_gate.on`) is `pB`, as the three newest Canadian
  reports find it by code signature; the map had the older report's `py`, matched by name
  only. With that, none of this build's points are unconfirmed.
- **Kia Canada 260206 (Niro, Sportage, Carnival, Telluride, Forte, Soul, Seltos 2024):
  the Phone Projection hook points.** The map, from an rc.1 Car Report, had borrowed the
  helper class name `iP`, a different class on this build (it's `iO`), so all four
  points were missing and Wireless CarPlay + Android Auto's hooks stayed off
  (hmgapi-wireless-cp-aa#47). The map is now made from the build's stock files.
- **Maps that look wrong fail the map check.** A class mapped while every one of its
  members is missing is almost always a borrowed name that a different class has on
  that build; `check-maps.py` fails on it.
- **Maps from Car Reports don't keep doubtful by-reference classes.** `report-map.py`
  lists a by-reference class and its members as missing ("not kept from the Car Report")
  when the report's mapper is older than 1.1.0-rc.3 (it didn't check a reference class's
  members), or when none of the class's members were found: stock files or a newer Car
  Report map them.
- **The Car Report says when the unit's mapper and HMG-API's map disagree:** points the
  map lists as missing that the unit finds, and points found under other names ("Check
  the map", with each point).
- **Six more maps from their builds' stock files:** the Ioniq 5 2023 (USA 260903), the
  Ioniq 6 260903 (USA and Canada; the same points as above, now confirmed from stock) and
  the newer Kia build in the USA (260507: Sportage, Telluride, Carnival, Niro). All 351
  points each, every smali-only point with its code signature. On the Ioniq 5 2023 the
  panel's test switch is `pB`, not the borrowed `py`; the Kia maps gain the 8 points
  their Car Reports predated.
- **Four maps list the Phone Projection helper as missing** instead of the borrowed `iP`,
  which has none of its members there: the Ioniq 6 Singapore 260907, the G70 Canada
  260903, the Creta India 260430 and the Korean EV6 260902. Stock files or a Car Report
  from 1.1.0-rc.3 on will map them.

## 1.1.0-rc.3 (2026-11-16)

The third release candidate: hook maps for many more cars (one map per system build), the
Wi-Fi hotspot for cars without one, and a mapper that can map a car with no map from its own
files. It comes with Wireless CarPlay + Android Auto 2.2.0-rc.4 and ADB 1.0.1-rc.1, and
NEMESIS in the app menu.

- **`check-points.py`: a floor that is the SDK's own version uses its own points.** A mod
  and the core release it needs can now be built before that release is tagged (wireless
  2.2.0-rc.4's `">=1.1.0-rc.3"` on the rc.3 SDK); before, it fetched the floor's points
  from a release that wasn't there yet.
- **`"wifi": {"hotspot": true}`: HMG-API turns on the Wi-Fi hotspot feature** for mods
  that need the Wi-Fi chip. Without the stock hotspot feature the unit never powers its
  chip, so it was never seen and HMG-API said "no Wi-Fi chip" (Korean units, and US cars
  such as the 2023 Santa Fe, #112, #170). Where the stock file is there, only its
  `featurexml.cfg` line is commented out; otherwise HMG-API's own file goes in, shared by
  every mod that asks, back to stock when none does. The older Hyundai and Kia builds and
  the Korean ones mapped in this release have no stock hotspot file.
- **A chip that isn't powered yet counts for the mod that powers it.** The driver,
  firmware and `wifi.module` feature without the stock hotspot are now
  `hmgapi.wifi.unpowered`; for a mod that asks for the hotspot, that meets `hmgapi.wifi`.
  HMG-API's own hotspot file doesn't count as the car's, so `hmgapi.wifi` still means a
  chip that showed on SDIO or a car whose stock software has the hotspot. The Car Report
  says which (`unit.wifi`).
- **The repo keeps one base map and each build's differences** (#236). The names a hook point
  resolves to hardly change between builds, so `maps/base/<app>.json` holds each point's
  entry on most builds, and a build's `car.json` lists only what's its own: `"names"` (0 to
  3 per build today), `"unconfirmed"` (methods mapped before code signatures) and
  `"missing"`. 326 map files become 40. `build.sh` expands them into the same per-app files
  as before (byte for byte), so the unit, the mod SDK and local maps read what they read;
  `map-car.py`, `report-map.py`, `check-maps.py`, `mkhookdoc.py` and `probe-test.py` read
  and write through `tools/maplib.py`.
- **A unit maps the points HMG-API's map lacks only because the map is older than them.**
  This happens after each HMG-API install or update (a boot step), or from Settings ("Map the
  points HMG-API's map lacks"). Only points found by name are mapped, in apps whose stock
  files are the ones the map was made from. Each is checked in the car's own apps before
  it's kept. They're kept in `/data/hmgapi/state/local-map.json`, which an update doesn't
  replace, and go in the Car Report for a maintainer to make official. Readings and mods'
  observe hooks use them. HMG-API's own hooks, calls, constructors and mods' change or
  replace hooks need the point in HMG-API's map, or "Try unchecked maps". An app whose
  stock files change, or a broken file, leaves HMG-API's map as it is. The owner can turn
  them off in Settings ("Use points mapped on this car"). Every point missing from a map
  today is a by-name one, so units can fill each of them.
- **"Map this car from its files" survives updates, and works on a car whose map doesn't
  fit.** `map-car --write` keeps the car's own map in `state/local-map.json`. It used to
  write into `maps/`, which every HMG-API update replaces. It's now also used when HMG-API's
  map for the car doesn't fit its framework (`mismatch`): before, `--write` refused there.
  With HMG-API's map fitting, `--write` now says to use `--local`; before, it overwrote a
  shipped `probed` map in place.
- Add a Canadian Ioniq 6 (CEEV) 260206 map with 351 hook points, from a Car Report
  and matching stock Bluetooth settings files. Its projection helper is `iO`, not
  the `iP` used by the other maps. All 351 points passed verification on the car.
- Recognize CEEV as Hyundai Ioniq 6. Report import accepts an explicit make/name for
  older reports and preserves their unresolved points and absent apps.
- The on-car mapper checks a reference class's members together, so an unrelated
  class reusing another build's name does not hide the correct projection helper.
- **The on-car mapper finds every hook point on a car with no map.** The 3 methods it left
  for a Car Report share their code with others (25 identical flag getters for the panel's
  test switch), so the code signature alone couldn't pick one. A catalogue `"site"` now
  says how the smali pattern calls each, in terms the dex still shows after odex
  quickening: the calling class and the instructions after an `invoke-static`, the method
  called next, or that the call is virtual (`core/hookpoints/README.md`). On every stock
  tree `engine map-car` now matches `map-car.py` on all 351 points, Korea included (the
  test switch is `pB` there, not the US `py`).
- **The on-car mapper takes another car's method name only for the same code.** For the
  methods only a smali pattern finds, it used to keep another map's name if this car had a
  method of that name and signature. On the Korean 260902 builds that picks the wrong
  method twice: `py()Z` is the test gate elsewhere but reads `ro.product.model` there, and
  `gl()I` is another field's getter; `verify-map` passes both. Maps now keep a code
  signature (`"sig"`, `tools/dexsig.py`) on those 9 methods, and `engine map-car` takes the
  one method whose code matches, whatever its name; when several share that code, the point
  is left for the car's own map. The maps made from stock trees gain `sig`; the runtime
  ignores it. The seven maps made on cars (Car Reports) have none yet: their smali-only
  methods were taken by name. `tools/check-maps.py` lists them as unconfirmed until a
  Car Report from a newer HMG-API confirms them (one per build: the Carnival, Sportage,
  Telluride and Niro EV maps are one build).
### Cars

- **Six more maps from Car Reports** (status probed: hooks run after `verify-map` passes on
  the car, or with "Try unchecked maps"):
  - `hyundai/ceev/usa/260903`: the Ioniq 6 on 260903, in the USA **and** Canada. The US
    (#208) and Canadian (#234) reports have the same files and points (347);
  - `kia/ev6/kor/260902` (#9, 319 points) and `kia/bdpe/kor/260902`, the K3 (#17, 323);
  - `genesis/ikfl/can/260903`: the Canadian G70 (#231, 278 points: three apps weren't in
    the report);
  - `hyundai/ceev/sgp/260907`: the Ioniq 6 in Singapore (#228, 306 points);
  - `hyundai/su2ifl/ind/260430`: the Creta in India (#191, 339 points).
  On the EV6 and K3 Korea and Singapore maps the panel's test switch is left out: there the
  borrowed `split_item.type` didn't fit either, as on the Korean builds read from stock
  files, where the borrowed `py` is another method. `SystemCheck` knows `SU2IFL` (Creta).
- **The newer Kia build in the US covers more cars.** The Sportage map
  (`kia/nq5/usa/260507`) now also lists the Sportage Hybrid and Plug-in Hybrid, Forte,
  2022 Carnival, Niro Hybrid and Plug-in Hybrid, Soul and 2024 Seltos: the US packages
  that install the same build as the Sportage, Telluride, Carnival and Niro EV maps (their
  Car Reports have the same files). Before, those cars had no map.
- **The older Hyundai and Kia builds in Canada (260206), from stock files** (351 of 351
  hook points each, status mapped: waiting for a check on a car):
  - `hyundai/hmc/can/260206`: Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N
    and the 2020-22 Palisade, with their hybrids and EVs (25 products);
  - `kia/kmc/can/260206`: K5, Sorento, Stinger, Soul, the 2021 Seltos, the 2020-21 Niro
    and Telluride (23 products).
  Every `onebin` folder in these builds is a product: no Canadian package of another build
  has one there. The Kia build's names differ from its US build in the same two fields as
  the Canadian Ioniq 5's (`homesetting.edit_list.items`, `dipo.iap2_client.manager`), and
  the Hyundai build's projection helper is the EV6's `iP`, not its US build's `iO`. Neither
  build has the Wi-Fi hotspot feature file.
- **Four maps from Car Reports** (status probed: hooks run after `verify-map` passes on
  the car, or with "Try unchecked maps"):
  - `hyundai/hmc/kor/260902`: the Korean Sonata, Sonata Hybrid, Santa Fe and Palisade, 341
    points. Five reports from three of them (#89, #91, #160) have the same files and points;
  - `kia/sg2ev/can/260206`: the newer Kia build in Canada, 347 points, from a Niro EV's
    report (#205). Its products are the Canadian packages that install that build: Niro,
    Sportage, Carnival, Telluride, Forte, Soul and the 2024 Seltos. On the US build, the
    products its Car Reports show (`NQ5`, `ONPE`, `SG2EV`, `KA423`) are all among the codes
    that rule gives;
  - `genesis/ikfl/usa/260507` (#2, 325 points) and `genesis/ikfl/kor/260902` (#93, 341
    points): the G70. The points newer than each report are listed as missing.
  These reports predate #233, so their smali-only methods were borrowed by name;
  `check-maps.py` lists them as unconfirmed. On the two Korean maps the panel's test switch
  (`panel.test_gate.on`) is left out: its borrowed name `py` is another method on the
  Korean builds read from stock files (the switch is `pB` there). `SystemCheck` knows the new model codes.
- **The 2022 Ioniq 5 (`NEEV`) on US 260903 uses the 260903 map**, as the 2023-on
  (`NEEV23`) does. Its 18 mapped files are the same bytes, and its owner's check found all
  351 hook points (#192; also #72, #186). Before, it had no map there: hooks were off
  unless the owner made one on the car.
- **Four maps from stock files, for the older Hyundai and Kia builds and Korea** (351 of
  351 hook points each, status mapped: waiting for a check on a car). One map per build,
  so each covers every model on it:
  - `hyundai/hmc/usa/260507`: Elantra, Sonata, Santa Fe, Kona, Ioniq, Venue, Veloster N
    and the 2020-22 Palisade, with their hybrids and EVs (25 products);
  - `kia/kmc/usa/260507`: K5, Sorento, Stinger, Soul, the 2021 Seltos, the 2020-22 Niro,
    Cadenza and the 2020-21 Telluride (24 products);
  - `kia/kmc/kor/260902`: the Korean K5, Sorento, Stinger, Seltos, Soul, Niro, Mohave,
    K7, Morning and Ray (33 products). The K5 Hybrid owner's files from a Car Report are
    the same bytes;
  - `hyundai/neev/kor/260902`: the Korean Ioniq 5.
  A map lists the cars whose `onebin` folder is in that build, less those known to
  install another build (the Korean 2021 Mohave and the Carnival). For a car on another
  build, the stock-file md5s give `mismatch`, never another build's names.
  `SystemCheck` knows the new model codes. None of the four builds has the Wi-Fi hotspot
  feature file, so the wireless mods can't use the hotspot there yet.

### Fixes

- **The USB install puts the HMG-API app in right away** (#187). With Android up, the
  package manager couldn't read the app where the USB installer had copied it (root only),
  so it refused it (`INSTALL_FAILED_INVALID_URI`) and the head unit came back without the
  app. It now installs from the copy in `/data/hmgapi/public/`, which it can read, as the
  retry at the next restart already did.
- **A mod's NEMESIS package depends on the mods it requires.** `tools/mknemesismod.sh`
  (and the mod SDK's copy) wrote only `hmgapi@>=1.0` and the refusals, so NEMESIS installed
  a mod without the mods in its `"requires"`; HMG-API's install only noted the missing mod.
  EGMP Android Auto EV, which requires `wireless-carplay-aa >=2.1.0`, got
  `depends="hmgapi@>=1.0,!hmgapi.egmp-aa-ev-standalone"`. Each required mod is now
  `hmgapi.<id>@>=<lowest version its range allows>`, a pre-release floor as its NEMESIS
  package-version (`^2.2.0-rc.1` is `>=2.1.99.1`); an optional one (`"optional": true`)
  stays out. NEMESIS checks only that floor; the
  rest of a range (`^`, `~`, upper bounds) stays HMG-API's check, and the build says so.
  The build refuses a `"requires"` entry that isn't a mod id, and a mod that requires a mod
  whose package it refuses. Since NEMESIS won't unlist a package another one needs, the
  NEMESIS sync and HMG-API's uninstall now unlist mod packages in rounds, so a required
  mod's comes off after the one needing it instead of staying listed (and keeping
  HMG-API's own package listed with it).
- **A mod's `"conflicts"` hold for mods that only hook.** The list was checked only for
  mods with files or settings to apply (`patches.json` and the like), so two hook-only
  mods that said they can't run together both loaded, and `engine plan` said nothing
  (two builds of egmp-aa-ev, with and without the Wireless mod, list each other). The mod
  loader and the plan now load the first of the two in load order (mods they require
  first, then by id), whichever of them lists the other; the other is shown as a
  conflict in the HMG-API app, with which mod to turn off to use it instead. A mod turned
  on while apps run doesn't load next to one it conflicts with that those apps loaded
  (even one turned off since); the next restart settles it.
- **A mod whose `"requires"` aren't met isn't loaded.** One whose required mod was off
  or missing still loaded at start (its code ran, then it was switched off), and one
  outside the version range it asked for ran; the HMG-API app showed it as on. It now
  isn't loaded, and the app shows why. This also keeps such a mod from winning a
  conflict it then can't use.


### For mod authors

- **EV readings for routing and charging** (#45):
  - `hv.energy`, the usable energy left (Wh), and `hv.capacity_nominal`;
  - `range` as the cluster shows it (km);
  - the AC and DC charge limits (`charge.target_ac`, `charge.target_dc`) and the car's DC charge time estimate (`charge.minutes_dc`);
  - live power drawn by climate control, the electronics and the battery's compressor (`aux.*`, W);
  - `drive_mode`, pushed by body control and never asked for (asking can show the drive mode pop-up).
  Nine new framework hook points, mapped on the US Ioniq 5 260507. On other cars they're listed missing until mapped, and their readings answer `-`. Range and `hv.battery_temp_min` now share one cluster battery info request every 2 s at most. (docs/mod-reference.md, "Vehicle readings")
- **Mod SDK and mod workflow:** `build-mod.sh` now runs a mod's own build step, an
  executable `build.sh` in its folder, after building `hooks.jar` and the app: what it
  writes in the build folder (a service's jar, a native binary) goes into the package, and
  the mod's tests see it too. `mkmodpkg.sh` packages that build (from `HMGAPI_MOD_BUILD`,
  or building it itself) instead of running `build.sh` again. A mod's folder needn't be
  named by its id any more: `build-mod.sh` and the reusable mod workflow take the id from
  `mod.json` (the workflow refuses two folders with one id, and an id the engine would
  refuse). Mods without a `build.sh` package as before.
  **For an existing `build.sh`:** it used to get the package's folder (a copy of the whole
  mod folder); now it gets the build folder, with only the mod's `*.json`, `hooks.jar` and
  APK in it. One that only adds files (hmgapi-adbd) works as it is, but now needs its tools
  (hmgapi-adbd: the NDK) for `build-mod.sh` too. One that changed the folder's files in
  place (a script, an asset) must now write its changed copy to the same path in the build
  folder, where it replaces the folder's file in the package. (docs/mod-reference.md,
  "Building a mod outside this repo")

## 1.1.0-rc.2 (2026-11-15)

The second release candidate: fixes from a review of rc.1, nothing new in HMG-API itself.

- **Wireless CarPlay + Android Auto 2.2.0-rc.3** comes with it: wireless CarPlay no longer
  drops after about a minute on some phones, because the phone's Bluetooth link stays up
  during the session (wireless #5, #2), and the US Ioniq 5 (2023 on) on 260903 is in its
  car list. It needs HMG-API 1.1.0. ADB 1.0.1-rc.1 and NEMESIS
  in the app menu 1.1.0 are as in rc.1.

### Fixes

- **The Car Report's network keeper log is scrubbed like the rest.** Its last 40 lines
  went into the report as they were, so an address in one (a mod's route, a phone on the
  hotspot) could end up in a public issue. MAC addresses, IPv6 interface ids and public
  IPv4 addresses now come out of them, as they do from the interfaces, routes and logged
  drops.
- **Uninstalling gives the boot scripts their stock bytes back.** HMG-API's block was
  taken out of `install-recovery.sh` and `qb_runtime.sh` by writing every other line
  again through the shell, which is only close to stock: a last line with no newline
  gained one, and a shell's `echo` may expand a backslash (the EV6's `qb_runtime.sh` has
  two). The uninstall now puts the install's backup back byte for byte when nothing else
  changed the file since; when something did (a NEMESIS install or update rewrites
  `install-recovery.sh`), only HMG-API's block comes out, as before.
- **No restart at every start after a rollback that failed part-way.** At boot, an apply
  that was cut off is rolled back and the head unit restarts once. The restart went by
  the words "rolled back" in the log, which a rollback that then fails (no space left,
  say) prints too while keeping its journal, so the unit would have restarted at each
  start. It now restarts only when the rollback finished; one that didn't is tried again
  at the next start, and `boot.log` says so.
- **A mod's native patch recipes are read from its own folder only.** A recipe path that
  led out of the mod's folder (`../`, an absolute path, a symlink) made that file readable
  by every app: the owner's settings, another mod's private files. Such paths are left
  alone now, as they already were for a mod's code JAR.
- **hmgapid never sets up a service's folders through a symlink.** A service that doesn't
  run as root owns its folder, and a link put where its `dalvik-cache` goes had hmgapid
  hand it whatever the link pointed at, at the service's next start.
- **`mkmodpkg.sh` refuses a mod folder with a signing key in it.** Everything in the
  folder goes into the signed package, which is public: a key file (`.key`, `.p12`,
  `.pem`, `.jks`, a PEM private key, or a copy of the author key under any name) now
  stops the packaging, with the files named.
- **The app says when over-the-air updates aren't blocked.** The block is one of HMG-API's
  hooks, so on a car where the hooks don't run (no hook map that fits it, or the boot
  guard turned them off) the car can still download and install its own updates, while
  the Updates page said HMG-API blocks them. The page now says they aren't blocked there
  and points at the car's own switch (Settings > General > Install Infotainment System
  Updates Automatically). Nothing else changes: HMG-API doesn't touch that switch without
  its hooks.
- **Removing or updating a mod never deletes what a symlink in its folder points at.** The
  engine's delete went into a linked folder (one a mod's script made, to a USB stick or
  another place under `/data`) and emptied it. A link is now removed as the link it is.
- **`guide_lines off` waits for the owner's OK like `on`.** A mod's first use of a car
  command waits for the owner, except when it gives back what it took (release, stop,
  restore, off). For the rear camera's guide lines, `off` isn't giving back: it turns
  the owner's lines off, and `restore` is the undo. It ran without asking.
- **Cars mapped from Car Reports have their make and name.** The Sportage, Telluride,
  Niro EV, Carnival, Palisade and the Ioniq 5's `NEEV23SE` had a hook map but no line in
  the engine's model table, so a mod whose `"system"` names a make or a name refused
  them, and their Car Reports were titled "Car Report: null …". A car HMG-API has no name
  for yet now goes by its model code there.

### For mod authors

- **`check-points.py` knows the first release with an SDK is 1.1.0-beta.1.** It took the
  name this release had while it was planned (1.0.3), so a floor between the two ended
  in a traceback; a floor that isn't a release now fails in one line. The docs say
  "from 1.1.0" where they said "from 1.0.3".

## 1.1.0-rc.1 (2026-11-13)

The release candidate: feature freeze. 1.1.0 will be this code unless a blocker turns up.

- **Wireless CarPlay + Android Auto 2.2.0-rc.1** and **ADB 1.0.1-rc.1** come with it
  (NEMESIS in the app menu 1.1.0 as before). Wireless: Android Auto roundabouts the right
  way round (wireless #19, #20), "Recalculating…" on a reroute (wireless #21), CarPlay
  survives a short Wi-Fi stall (wireless #25, #26), Android Auto's maneuvers in the log
  (wireless #22, #27). ADB: port 5555 opened on the hotspot for adb over it, on cars whose
  stock firewall drops it (adb #3).

### Cars

- **Hook maps from Car Reports** (made on owners' cars by HMG-API's own mapper, not yet
  checked on a car): Kia Sportage, Telluride, Niro EV and Carnival (US 260507), Hyundai
  Palisade (US 260903). The Niro EV, Carnival and Palisade reports came from an HMG-API
  older than 1.1.0, so the 8 newest hook points (four for wireless CarPlay, four for the
  12 V battery) are listed missing until a newer Car Report.
- **`tools/report-map.py`:** `--make` and `--name` for a report from a car HMG-API had no
  name for, and catalogue points newer than the report are listed missing (with why).

### Fixes

- **`outside_temp` no longer reads -40 before climate control has a value.** Right
  after the car wakes, climate control can report -40 (the raw zero of its signal, the
  same in °F and °C), and `outside_temp`/`outside_temp_f` passed it on as a reading (seen
  on an Ioniq 5 through Battery Watchdog). Such a -40 is held back: the last real value
  stays, or the reading stays `-`. It counts if it holds for 10 minutes, or at once when
  the last reading was already -31 °F or colder, so a real -40 still shows.
- **The right split-screen panel keeps the Mobis font with hooks on** (#174). HMG-API
  made its panel page's views as soon as the panel app started, even with no mod page;
  that loaded the process's fonts before the Mobis font's fallback was in place, so
  Korean text in the whole panel showed in NanumGothic (seen on an Avante CN7 KOR
  260902). The views are now made only when the panel first shows HMG-API's page.
- **Vehicle readings answer at once, with code 0** (#145). Every `hmgapid vehicle` read
  took 3 s and came back with code 1, the values right: on these units an accepted
  `LocalSocket`'s `close()` doesn't close its fd, so the vehicle service never ended its
  answer, and it leaked an fd per read, command and light status. It now closes the fd
  itself, and hmgapid takes a whole answer as success even if the connection stays open.
- **After a firmware update, installing HMG-API again works, and so does uninstalling it**
  (#166). An update puts the system files back to stock and removes HMG-API's own, but
  `/data/hmgapi` stays. The uninstall failed (NEMESIS: "Operation failed"), and could have
  put the old firmware's `app_process` back. Now the install finds the update, drops its
  backups of the old firmware (`engine firmware-reset`) and starts from the new firmware's
  files; the uninstall leaves those as they are. The app says what happened instead of
  "Can't reach hmgapid". Units on 1.0.2 or 1.1.0-beta.1 get out of it by installing this
  release over the old one.

## 1.1.0-beta.1 (2026-11-08)

### For mod authors

- **The mod SDK** (`hmgapi-mod-sdk-<version>.zip` on each release from 1.0.3, or
  `./build.sh sdk`): build, test and package a mod in its own repository, with HMG-API's
  reusable mod workflow (`.github/workflows/mod.yml`) as its CI. See "Building a mod outside
  this repo" in `docs/mod-reference.md`.
- **`"nemesis_conflicts"` in mod.json:** the NEMESIS packages a mod's own NEMESIS package
  refuses to be installed with. HMG-API's NEMESIS sync uses it too, when it lists a mod
  installed through HMG-API in NEMESIS.
- **The mods HMG-API ships have their own repos:**
  [Wireless CarPlay + Android Auto](https://github.com/Open-HMG/hmgapi-wireless-cp-aa),
  [ADB](https://github.com/Open-HMG/hmgapi-adb), [adbd](https://github.com/Open-HMG/hmgapi-adbd)
  and [NEMESIS in the app menu](https://github.com/Open-HMG/hmgapi-nemesis-shortcut). A
  HMG-API release still carries the wireless, ADB and NEMESIS-menu mods, taken from their
  catalogue entries (same files, signature checked). A HMG-API pre-release may instead pin
  a mod's pre-release in `tools/release-mods.txt`, with the same checks.
- **`mknemesismod.sh`, `mkmodpkg.sh`, the mod SDK and HMG-API's downloads give the same zip
  bytes on any machine.** Outside UTC and the C locale, the times inside the zip and the
  order of its files changed.
- **Versions: alpha, beta, rc and final** ([docs/releasing.md](docs/releasing.md)).
  Pre-releases sort by semver (`rc.9` < `rc.10`, alpha < beta < rc < final), in the engine,
  the catalogue and the mod checks. A mod's `"hmgapi"` may name a core pre-release
  (`">=1.1.0-rc.1"`, for a mod's own pre-release), checked against the full core version.
  NEMESIS package-versions: `.97.N` alpha, `.98.N` beta, `.99.N` rc. The catalogue lists
  final releases only.
- **The mod workflow can install an Android NDK** (`with: ndk: "21.4.7075529"`), for a mod
  whose `build.sh` compiles native code.
- **`tools/test-all.sh --fast`:** the off-car tests that need no build and no ARM
  toolchain, in under a minute on Linux or macOS. The full run is several tests at once
  (`-j`), and a test that skipped everything shows as `skip`.

### Changes

- **Wireless CarPlay + Android Auto 2.2.0-beta.1** comes with this beta (ADB 1.0.0 and NEMESIS
  in the app menu 1.1.0 as before): CarPlay turns for more maneuvers (#15), lanes only from
  the phone and Android Auto turns in the car's own format, a setting (wireless #4), no
  loading spinner at roundabouts (wireless #11).
- **The US Ioniq 5 (2023 on) 260903 map has every hook point** (351 of 351): the 26 it
  lacked, made on the car by HMG-API's own mapper. Thanks to joelsmith for the Car Report.
  Mods that need them (the 12V battery readings, the iAP2 service points, the cluster and
  CarPlay points) now run there too. Still waiting for a check on a car.
- **"Support the project" in the app's Settings** now shows the wiki's
  [Supporting HMG-API](https://github.com/Open-HMG/HMG-API/wiki/Support) page, which lists
  each maintainer's own donation links, instead of one Ko-fi link.

### Fixes

- **The head unit no longer restarts at car start when a car sends Digital Key data.** The
  vehicle service answered the car's `out` array callbacks without the array, which crashed
  system_server. This could happen with any mod that reads the car (US Niro EV 260507).

### For mod authors

- **Readings for the 12V battery sensor:** `battery12v.sensor_state`,
  `battery12v.sensor_invalid` and `battery12v.sensor_error` (the sensor's flags) and
  `battery12v.saver` (the Auxiliary Battery Saver option), raw until their values are
  understood, and read unsigned as the car sends them (0-255; the getters return a byte).
  On the US and Canada EV6 and Ioniq 5; `-` on cars whose map lacks them.
- **The script check reads more shell forms:** continued lines, `a|b)` case patterns and
  nested parentheses in `$(( ))` no longer show up as missing commands.

## 1.0.2 (2026-11-04)

### Fixes

- **NEMESIS starts on time, for real this time.** 1.0.1's fix didn't work on the cars:
  the head unit's shell keeps copies of a job's output above fd 9 while it sets up the
  job's redirections, so the boot hook's background NEMESIS sync still held `hmgapid sh`,
  and NEMESIS still started about two minutes late (US EV6). `hmgapid sh` now finishes
  when its command exits, whatever a background job still holds.
- **HMG-API never holds up NEMESIS's start.** HMG-API's boot hook is now one line,
  `hmgapid boot`, which returns at once: it starts HMG-API if the zygote hasn't already,
  and runs its boot steps (`/data/hmgapi/boot.sh`) detached, alongside NEMESIS instead of
  before it, once per boot. So no slow boot step (an `engine recover` after a cut-off
  apply, say) can make NEMESIS wait either.
- **HMG-API starts with NEMESIS too.** HMG-API's NEMESIS package has a boot service
  that runs the same `hmgapid boot`, so HMG-API starts even when a NEMESIS install or
  update has rewritten `install-recovery.sh` without HMG-API's block. Whichever comes
  first starts HMG-API; the other does nothing. Cars without NEMESIS start from the boot hook alone, as before.

## 1.0.1 (2026-11-03)

### Fixes

- **NEMESIS starts on time again.** With 1.0.0, NEMESIS showed no packages and "daemon
  not running" for about two minutes after every start: the boot hook's background
  NEMESIS sync (`(sleep 120; hmgapid engine nemesis-sync) &`) inherited `hmgapid sh`'s
  output pipe, so the boot script waited on that line, above NEMESIS's own start.
  `hmgapid` now hands a command only fds 0-2.

## 1.0.0 (2026-11-03)

HMG-API replaces HMG Leafia Plus 1.x. Leafia was one NEMESIS package for wireless
CarPlay and Android Auto; HMG-API is a mod manager. Any number of mods can be
installed together, none of them overwrites another, and removing one puts back
exactly what it changed.

**Tested on:** a US Kia EV6 260507 (2026-10-31, `docs/car-test.md`): the hook runtime,
mods, the app, buttons, the side panel, Android Auto turn-by-turn and projection events,
the MICOM recording, the Car Report, wireless CarPlay and Android Auto. HMG-API's
hook map verified on the US EV6 260507 (331 of 331 points); US Ioniq 5 260507 and Canadian
EV6 and Ioniq 5 260206 mapped from their stock files, to check on a car once. Not yet:
Ioniq 5 260903 (being checked), installs without adb, the conditioning checks below.
HMG-API runs on any Gen5W navigation head unit. A car's hook map (US Kia EV6 260507
today) turns on the parts that change the car's own apps; without one, or for points a
map lacks, only those parts stay off and the app says why.

### For owners

- **Install** from a USB stick (with or without NEMESIS), as a NEMESIS package, or
  over adb. Uninstalling puts every file and setting back to the stock bytes.
- **Mods as NEMESIS packages** (`<mod>-<version>-nemesis.zip`): install, update and
  uninstall a mod from NEMESIS Manager or a stick. HMG-API's engine does the work, with
  the same checks as the app; uninstalling puts the mod's files back to stock. Authors
  make one with `tools/mknemesismod.sh`.
- **The HMG-API app** (its own menu tile and ★ choice): a status bar (hooks on, changes
  not applied, restart needed) with *Apply changes* (a plan of what will change before
  anything does), *Check USB updates* and *Restart unit*; tabs for **Mods** (each mod's
  state in colour, switch, settings, log), **Settings** (vehicle, updates, phone
  projection, hook map, about), **Car Report** and **Logs** (HMG-API's own log, kept
  since the start).
- **Car Report:** checks how HMG-API fits the car and maps it from its own software on
  the spot; saved to a USB stick, with a QR code that opens a filled-in GitHub issue.
  Model-level facts only, logs scrubbed. Since beta 2 it also holds the head unit's
  network: the stock firewall (its service, script, rules and counters), routes,
  and the packets the firewall dropped (device addresses removed).
- **Asked first:** the first time a mod uses a car command, HMG-API asks you on screen
  (once per mod and command; giving back never asks).
- **Mods are signed by their author.** Updates must come from the same author key
  as the installed mod, so nobody can install over someone else's mod. A mod from
  an author not on HMG-API's trusted author list installs with a warning.
- **Nothing is hidden.** The plan lists, per mod, the apps it installs, the services
  it runs, the car readings and commands it uses, the buttons it binds, its side
  panel pages and its Android Auto settings. When two mods want the same thing (a
  button press, Android Auto's density), the plan says which one has it, and you can
  pick the other.
- **Wireless CarPlay and Android Auto** are now a mod, with the same features as
  Leafia 1.x (turn-by-turn in the cluster and HUD, the CarPlay Bluetooth bridge,
  extra audio formats), and no app or library file replaced: the changes are made in
  memory as the apps load.
- **OTA updates** stay blocked by default while HMG-API is installed (USB and dealer
  updates still work), so an update can't silently remove it.
- **Startup notice:** a switch in the app (off by default) lets a mod dismiss the
  notice shown at start. It says what it skips.
- **With a NEMESIS package that does the same** (since beta 3): files a package
  changed and then put back when it was uninstalled no longer stop HMG-API ("changed
  outside HMG-API"): a mod's line edits go on the file as found, and an exact file
  that is stock again is built on again; a file no mod wants any more is let go. A
  file a mod adds that a package already added names the package to uninstall
  first. NEMESIS packages' own backup names (`featurexml.<onebin>.cfg`, `perm.*`,
  `*.absent`) are recognized.
- **The NEMESIS download** (since beta 3) is laid out like NEMESIS's own packages:
  unzipped onto a stick, its `NEMESIS.data` (`type=install`) installs
  `packages/hmgapi.zip`. Before, it was the bare package, which NEMESIS's USB handler
  reports as invalid when it's unzipped onto a stick, and doesn't see as a zip copied
  onto one.
- **NEMESIS descriptor 1.1** (since beta 4): `version=1.1` (the descriptor's),
  `type`, `package-version` (dotted numbers: a beta of 1.0.0 is 0.99.<beta>),
  `short-desc`, `detailed-desc`, `os` (`any`: every Gen5W car), `models`, `depends`, as
  NEMESIS's Package Store takes them. `hmgapi-<v>-nemesis-package.zip` is the package
  itself, for the store and `nemesis install`.
- **Opening the app without a tile** (since beta 5): NEMESIS Manager's **Launch** for
  HMG-API (and `hmgapid sh 'sh /data/hmgapi/open.sh'` over adb) opens the app,
  installing it first from the copy HMG-API keeps if it's missing. The tile and ★
  choice come from the hooks, so on a car without a hook map this was the missing way
  in (and to its Car Report). An app install that fails with Android up is tried again
  at the next restart, with a message on screen, instead of only a line in the log.
- **Install and uninstall scripts** (since beta 4): the installer checks the hook maps
  with the rest of the payload, before anything changes (it used to find them
  missing after `/system` was already changed); NEMESIS's preuninstall only takes an
  update for one when an HMG-API package is staged and the command isn't an
  uninstall (a stage left by an interrupted install made an uninstall do nothing);
  the uninstaller starts hmgapid if it isn't running, since restoring the mods'
  changes goes through it.
- **Hook maps lost when unzipping** (since beta 4): the payload had a file `MAPS` next
  to the folder `maps`. On FAT/exFAT sticks, Windows and macOS those are the same name,
  so one was lost when the download was unzipped there, and HMG-API installed without
  its hook maps (hooks off) or stopped on the MANIFEST check. The file is now
  `MAPS.md5`; the installer stops with a clear message if the maps folder is missing;
  every download is checked for names that clash without case or that FAT can't hold.
- **The network keeper** leaves another tool's rules ahead of HMG-API's if they can't
  drop anything (accept, return, log, mark), instead of moving itself back to the top
  every 10 s.
- **Hook maps for four more cars** (since beta 6): US Hyundai Ioniq 5 260507 (all
  trims) and 260903 (2023 on), Canadian Kia EV6 260206 and Hyundai Ioniq 5 260206.
  Made from official update files and owners' Car Reports. Until a map is marked
  verified (`tools/mark-verified.py` records an on-car `engine verify-map` in its
  `car.json`), hooks on that car wait for the owner's *Check the map on this car*.
  The US EV6 260507 is verified; the others are mapped; 260903 isn't confirmed yet. In NEMESIS, HMG-API shows as fully compatible on every Gen5W car.
- **The NEMESIS download is a Package Store list** (`type=list`, NEMESIS 1.16 or
  newer): HMG-API and each mod's NEMESIS package, picked on screen. Mod packages need
  HMG-API 1.0 or newer (`depends="hmgapi@>=1.0"`), so NEMESIS installs HMG-API first.
- **HMG-API and NEMESIS show the same thing** (`engine nemesis-sync`): HMG-API and every
  mod installed by any route are listed in NEMESIS 1.16 or newer, and taken off when
  they're removed. HMG-API does every install and uninstall; the sync runs after each
  one, at boot and by hand, and fixes what doesn't match. Uninstalling a listed package
  in NEMESIS Manager uninstalls through HMG-API. HMG-API's NEMESIS uninstall no longer
  runs a second time after HMG-API was uninstalled another way.
- **Battery conditioning starts once:** the `conditioning` command's 5-second keep-alive
  resent the station event (the start) with the route data, so the car was asked to
  start again every 5 s; on a US EV6 its conditioning indicator stayed off. It now
  resends the route data only, as Launchpad does.
- **Battery conditioning checks the car** ([#68](https://github.com/Open-HMG/HMG-API/issues/68),
  Launchpad's checks): a start is refused when the car isn't READY, Battery Conditioning
  is off in the EV settings, or the car is already conditioning; a warm pack (EV6 and
  Ioniq 6 20 °C / 68 °F, Ioniq 5 21 °C / 70 °F) is refused unless the request ends with
  `warm`. If the car's indicator isn't on within 5 minutes (EV6) or 2 (others), the
  request is stopped and reported. New readings `hv.conditioning_active`,
  `hv.battery_temp_min`, `hv.conditioning_failure`, `conditioning.state`; 12 new hook
  points, mapped on every car with stock files. Not yet tested on a car.
- **Boot hooks kept after a NEMESIS update:** NEMESIS's install and its updates write
  `/system/etc/install-recovery.sh` as a whole new file, which dropped one of HMG-API's
  two boot hooks (the one in `qb_runtime.sh` still started it). At each start
  `hook-check.sh` puts a missing hook back and says so in `install.log`.
- **Incompatible NEMESIS packages** (`install/nemesis/conflicts.txt`, `!<id>` in
  `depends`): HMG-API with HMG Leafia Plus (`wireless.carplay.aa`), and with
  `carplay.session` and `voicehandler.vr-gates` until we know they don't clash; the wireless mod with
  `wireless.projection` and `projection.tbt`; the adb mod with `adb.tcp`. NEMESIS
  refuses to install one while the other is installed.
- **Install anyway** (since beta 6): a mod whose author didn't list your car or
  software can be installed at your own risk, with a warning first (`--any-car` over
  adb); every file it changes is still backed up and put back on removal.
- **"No Wi-Fi chip found"** (fixed in beta 6, #10): the chip is only powered once Wi-Fi
  or the hotspot has been on, so HMG-API now also recognises it from its driver and
  remembers it once seen.
- **Two mods with code** (fixed in beta 6) could stop the head unit from starting: both
  `hooks.jar` files shared one cache, and the boot guard then turned hooks off. Each
  mod has its own cache now.
- **The app's menu tile** is HMG-API's logo in the launcher's own style, day and night,
  with a greyed-out version.

### For mod authors

A mod is a folder with a `mod.json`; everything below is declared there, shown to the
owner in the plan, and undone when the mod is turned off or removed. Reference:
`docs/mod-reference.md`. An existing package can be offered as a mod as well, side by
side with it: `tools/mod-draft.py` drafts its `mod.json`.

- **Hooks:** Java methods in any app, by stable hook point names mapped per car
  (`core/hookpoints`, `maps/`), never by an app's obfuscated names. Native library
  patches in memory (`hooks.native`).
- **Your own APK** (`apps`): installed, turned off and removed with the mod.
- **Services:** scripts or `app_process` jars, run as root, system or your app's own
  user; restarted with backoff, logged, stopped when the mod is turned off.
- **The client library** (`hmgapi-client.jar`): your app and services ask HMG-API
  for their settings, services, logs, USB folders, readings and commands, without
  root.
- **Vehicle readings** (22, by name: gear, speed, steering angle, pedals, 12V and HV
  battery, conditioning and its indicator, pack temperature, charging, odometer, seat heat, guide lines), read through
  the car's own services and shared between mods.
- **Vehicle commands**, each reviewed and guarded: charge door (park only), seat
  heat, wheel heat, battery conditioning, ambient light (one mod at a time), parking
  guide lines, rear camera turns, startup notice (owner's switch).
- **Buttons** (`input`): 40 head unit, steering wheel and overhead buttons. A held
  button is a mod's shortcut (the car's hold gives way; a short press still reaches
  the car); a short press can be watched or taken; knobs report every click. Star
  keys: the short press stays the owner's pick in the car's menu, the hold a mod's.
- **Side panel pages:** a standard Android app widget from your app, in the
  right-hand split screen.
- **Phone projection:** Android Auto density, sensors (no tap limit, EV sensor
  types), fuel and connector types; events for Android Auto and CarPlay sessions,
  guidance and navigation messages.
- **Network** (since beta 2): firewall rules (filter, nat, mangle; any chain),
  routes, routing rules and `net.*` sysctls, declared in `mod.json` and kept in place
  by HMG-API's network keeper even when the stock firewall reloads. Rules go in
  HMG-API's own chains, checked before the car's; hotspot-only rules need nothing
  more, anything that can reach the car's own network needs the owner's
  `overrides.allow_network`. Found on the Ioniq 6, whose firewall allows the CarPlay
  ports only on the wired link.
- **Not while driving:** your app follows the car's own driving restriction and
  popup.
- **USB folders, tiles with day and night icons, the car's notices.** Tile pictures
  in the stock style from any PNG, JPEG or SVG: `tools/mkicon.sh`.
- **iAP2 (CarPlay) hook points** (since beta 6): the service starting and stopping, and
  the vehicle information and vehicle status switches, for mods such as EV routing.
  A mod's code file can now have any name, not only `hooks.jar`.
- **Shared files and settings:** feature flags, the Wi-Fi client, `media_codecs.xml`
  by codec name, list settings (enabled keyboards), and an install-time probe for
  decisions made on the unit.
- **MICOM watch** (owners and developers): records the frames the head unit gets
  from the car's MICOM, for mapping new readings with the community CAN projects
  (`docs/micom-map.md`). Listening only; identity never reaches the log.
- **Community mod catalogue:** one pull request (`tools/catalog.py add`) lists your mod
  on the wiki's Community mods page, linking your repository and your own signed
  release zip, and puts your author key on the trusted list. CI downloads the zip and
  checks its SHA-256 and signature; an entry's author key can't change.

### Compared with Leafia 1.x

- One mod per feature, installable together, instead of one package for all.
- No replaced app or library files: hooks and in-memory patches.
- Settings change without reinstalling; most changes apply without a restart.
- `stepofspec` is never changed.
