# Wi-Fi ap2 mode: a hotspot next to the car's Wi-Fi client

Without ap2 mode, the car's Wi-Fi does one thing at a time: either the hotspot (wireless CarPlay
and Android Auto, or your own) or the car's Wi-Fi client (home Wi-Fi). Home Wi-Fi switches
between them while the car is parked.

ap2 mode keeps the car's Wi-Fi client on `wlan0` all the time and runs the hotspot on a second
interface, `tether`. Home Wi-Fi can stay joined while a phone uses wireless CarPlay or Android
Auto, and while you drive.

**Why `tether`.** CarPlay's own code tells what kind of link it's on from the interface's name:
`wlan0` and `tether` are Wi-Fi, `rndis0` and `ncm0` are USB, and any other name is taken for
Ethernet. On an interface named `wlan1`, an iPhone's wireless CarPlay would be treated as a wired
link. Where the Wi-Fi driver won't make an interface named `tether`, the keeper uses `wlan1` for
the rest of that boot and says so in its log ("the hotspot is on wlan1 this boot"), and wireless
CarPlay may not start there. The interface a boot's hotspot uses is in `public/ap2.json`
(`"iface"`); HMG-API's firewall rules and Wi-Fi hooks read it from there.

**On by default on tcc803x head units** (the EV6's type); every other head unit keeps the car's
own hotspot unless you turn ap2 mode on, at your own risk. It comes from extensive on-car testing;
see [What's still to be checked on a car](#whats-still-to-be-checked-on-a-car).

- [What it needs](#what-it-needs)
- [Turning it on and off](#turning-it-on-and-off)
- [When it starts](#when-it-starts)
- [At boot, and when tether can't start](#at-boot-and-when-tether-cant-start)
- [Which band: 5 GHz or 2.4 GHz](#which-band-5-ghz-or-24-ghz)
- [At projection start, while driving, when parked](#at-projection-start-while-driving-when-parked)
- [Your own hotspot](#your-own-hotspot)
- [The temporary switches](#the-temporary-switches)
- [The car's firewall](#the-cars-firewall)
- [The car's own Wi-Fi settings](#the-cars-own-wi-fi-settings)
- [Limits](#limits)
- [For maintainers](#for-maintainers)
- [What's still to be checked on a car](#whats-still-to-be-checked-on-a-car)

## What it needs

- HMG-API's Wi-Fi keeper running: home Wi-Fi on (HMG-API app, Settings > Wi-Fi), or a mod that
  asks for the projection hotspot (the Wireless CarPlay + Android Auto mod does). Without either,
  `hmgapid ap2 ...` says the Wi-Fi keeper isn't set up. The first time either is turned on, the
  second hotspot starts with the next restart; until then the car's own
  hotspot is used, and starting your own from HMG-API's app is refused (the car's own settings
  still start it).
- The car's map with the Wi-Fi service hook points (`framework.WifiService.*` and
  `framework.WifiConfiguration.apMode`, [hook-points.md](hook-points.md)). Every build mapped from
  stock files has them; the Korean EV6 260902 map lacks `apMode`, so leave ap2 mode off there.

## Turning it on and off

**Its default depends on the head unit.** On tcc803x head units ap2 mode is on unless you turn
it off. On the others (tcc897x, and any head unit whose type can't be read) it's off unless you
turn it on: it hasn't been tested there yet. A head unit with no Wi-Fi never has it, and shows no
switch.

**In HMG-API's app:** Settings > Wi-Fi, "Second hotspot for wireless CarPlay
and Android Auto". It takes effect at once, except in the boot where home Wi-Fi was first turned
on (then with the next restart, and the app says so, with **Restart now**). Where it's off by default, turning it on
first asks you to confirm: "Not yet tested on this head unit type. If the second hotspot can't
start, the car's own hotspot is used until the next restart."

**Over adb or a root shell:**

```
hmgapid allow wifi_ap2 off
hmgapid allow wifi_ap2 on
```

`hmgapid allow wifi_ap2` alone says whether it's on now, and `hmgapid ap2 default` gives this
head unit's default (`on`, `off`, or `none` with no Wi-Fi). Where the default is off, `on` works
too and prints the same warning. It's the `wifi_ap2` setting ([settings.md](settings.md)), so
`hmgapid setting get hmgapi wifi_ap2` shows the real state as well.

The switch is two files in `/data/hmgapi/settings/allow/`: `no_wifi_ap2` turns it off,
`wifi_ap2` turns it on where the default is off (where the default is on, it just means on).
Turning it one way removes the other. With neither, the head unit's default applies.

Turn it on or off with no phone connected if you can: a projection session that's running moves
to the other hotspot, so the phone drops once and joins again.

When it goes off, the keeper hands the radio back at its next look (within about 10 s): the
hotspot on `tether` down if it's up, the driver's settings back, the car's client off again unless
home Wi-Fi has it, and the car's own hotspot started at the following look (also when it was the
car's own projection apps that had asked for it, with no mod asking). The projection apps
are told the second hotspot is off. From then on
everything is stock again: the hotspot on `wlan0`, and home Wi-Fi switching as it did before.
The same happens when the keeper stops or HMG-API is uninstalled.

Nothing else changes when ap2 mode is off. HMG-API's Wi-Fi hooks pass every call through to
Android's own Wi-Fi service. "On" means what the keeper last said for this boot
(`public/ap2.json`): the switch alone doesn't move anything, so with no keeper running the stock
hotspot and its firewall rules stay on `wlan0`. `hmgapid ap2 up` and `ap2 plain` are refused
while ap2 mode is off or waits for a restart ([When it starts](#when-it-starts)).

## When it starts

**Right away**, from the first start of the head unit with the keeper set up. That's the default.

**Or after home Wi-Fi first connects**, if you choose it: Settings > Wi-Fi, "Start it after
home Wi-Fi first connects", or

```
hmgapid allow ap2_after_wifi on
```

(the `ap2_after_wifi` setting, [settings.md](settings.md)). The second hotspot then waits until
HMG-API has connected to a home Wi-Fi once, and starts with the restart after that. Setting up home
Wi-Fi has the car's Wi-Fi to itself meanwhile. What it costs: until then wireless CarPlay and Android
Auto use the car's own hotspot, and are off while home Wi-Fi is on.

- **The choice takes effect with a restart**, both ways. Turned on while the second hotspot runs, it
  runs on until the restart. Turned off while it waits, it starts with the next restart.
- **A saved network doesn't count, only a connection.** Android's list of networks can be older than
  HMG-API.
- **It starts with a restart, not at the moment of the connection.** In the boot where home Wi-Fi was
  first switched on, HMG-API's Wi-Fi hooks no longer look for the keeper, and Android Auto keeps the
  hotspot address it found first in a boot. Switching the car off and on may not be a restart: the head
  unit can resume the same boot.
- **Already in use: nothing to wait for.** Where a second hotspot has started before, or home Wi-Fi
  has connected before, it starts right away with the option on too, and HMG-API says so when you turn
  it on. To set up home Wi-Fi on such a head unit without the second hotspot, turn the second hotspot
  off meanwhile.
- The second hotspot's own switch stays on while it waits. Turned off, it doesn't start at all.
  Changing the option while it's off is only saved: it counts once the second hotspot is on.
- After an uninstall nothing counts as used any more.

`hmgapid ap2 waiting` says what a second hotspot that's on still waits for: `after-wifi` (home Wi-Fi
first, then a restart), `after-restart` (the next restart) or `no`. HMG-API's app shows the same
under the switch, with **Restart now** when a restart is all it takes. `after-restart` is also the
answer in the boot where the keeper first started long after the boot, whatever the option. While it waits,
`hmgapid ap2 up` and `ap2 plain` are refused and say why; your own hotspot works from the car's own
settings, on the car's own hotspot.

The keeper's files, in `/data/hmgapi/wifi/`: `joined` is `no`, the id of the boot home Wi-Fi first
connected in, or `before` (its log had a connection from before this file). `ap2/start` is this
boot's id and its choice, `now` or `wait`. `ap2/gen` counts the second hotspot's starts, and `ap2/late` is
the boot in which the keeper started too late for the hooks.

## At boot, and when tether can't start

**At boot.** Seconds after a restart, the car's own Wi-Fi service starts the projection hotspot
by itself, before HMG-API's Wi-Fi keeper is up. In ap2 mode HMG-API holds that start: no stock
hotspot comes up on `wlan0`, and the projection apps are told the hotspot is starting. Once
Android's Wi-Fi has settled, the keeper builds the hotspot on `tether` and tells the apps it's
on, so a phone connects once and isn't dropped by a move from one hotspot to the other.
Wireless CarPlay and Android Auto become available about 30 s later after a restart than with
the car's own hotspot.

ap2 mode only runs once HMG-API's Wi-Fi hooks have said they're in, in system_server, this
boot. A car whose map lacks one of their points, or with hooks off, never says so: 30 s after
Android's Wi-Fi is up the keeper logs it and keeps the car's own hotspot for that boot. If the
hooks' word comes after that, it's too late for this boot: the car's own hotspot stays. The
hooks look for the keeper only in the first half minute or so after system_server starts. A
keeper that starts for the first time later (home Wi-Fi just switched on) can't get their word
this boot, so it says so in its log and uses the car's own hotspot until the next restart.

The hold only happens on a head unit that has had ap2 mode before, or where it starts with this
restart ([When it starts](#when-it-starts)). If ap2 mode is off this
boot, the held start goes to the car's own hotspot as soon as the keeper says so, and if the
keeper says nothing within 90 s, it goes there anyway.

**When tether can't start.** If the projection hotspot on `tether` fails to start 3 times in a row (the
interface can't be built, or hostapd doesn't come up; the tries are a minute apart), HMG-API goes
back to the car's own hotspot on `wlan0` until the next restart. Its log says so once: "ap2:
couldn't start the hotspot on tether, using the car's own hotspot until the next restart". The
projection apps get the car's own hotspot and its broadcasts again, so wireless CarPlay and
Android Auto still work, without home Wi-Fi next to them. After a restart ap2 mode is tried
again. A start that works ends the run, so failures far apart never add up to a fall back, and
your own hotspot failing to start doesn't count.

## Which band: 5 GHz or 2.4 GHz

The radio has one channel. The hotspot on `tether` always runs on the channel the car's client is
on (on-car testing showed the hotspot ends up there whatever it asks for), at the client's
width. When the client isn't joined to anything, the hotspot picks its own channel.

**5 GHz is recommended.** Wireless CarPlay and Android Auto expect a 5 GHz hotspot on a channel
that isn't a radar (DFS) channel. So when projection starts, HMG-API moves home Wi-Fi to 5 GHz
if it can (see below).

**2.4 GHz is allowed**, and it's home Wi-Fi's default: HMG-API joins your network on whatever
band it finds and never changes your saved networks. Your own hotspot runs on 2.4 GHz with home
Wi-Fi when that's where home Wi-Fi is (always 20 MHz wide there). Only projection moves it.

## At projection start, while driving, when parked

**At projection start.** The phone's projection app asks for its hotspot, and HMG-API starts it
on `tether` with the network wireless CarPlay and Android Auto give the phone (its name, key and
Apple's element, from the car's own settings). If home Wi-Fi is on 2.4 GHz or on a radar channel:

1. HMG-API looks for your network's 5 GHz side: the same network name, not a radar channel, at
   least -70 dBm. If it finds one, the car's client moves there (in memory only; your saved
   network isn't changed) and checks that your router still answers.
2. If there's no usable 5 GHz side, or the router doesn't answer there, the client goes back to
   both bands. While driving, home Wi-Fi then pauses and the hotspot takes its own 5 GHz channel
   (36, 40 MHz wide). Parked, switched off or with Connect now, home Wi-Fi stays and the hotspot
   shares its channel on 2.4 GHz. A radar channel can't be shared: parked there, home Wi-Fi moves to the
   same network's 2.4 GHz side if it shows one (channels 1-11) and the hotspot shares that;
   with no 2.4 GHz side it pauses until the projection hotspot stops, and `wifi.json` says
   `paused`. Home Wi-Fi moving onto a radar channel later isn't followed there either.

If the car drives off with the projection hotspot on 2.4 GHz or a radar channel (it started
while parked, or during Connect now), the hotspot moves to its own 5 GHz channel once for the
drive: the phone drops for a moment and joins again. While the car stands in P that waits, also
after Back or once Connect now's minutes are up.

On 5 GHz the client is limited to the network's non-radar 5 GHz channels, so it can join again
if the router changes channel. A network on a radar channel (52-144) is moved off it too.
If the client can't join on 5 GHz for 2 minutes while parked, that limit is lifted and it
searches both bands again.

Both are undone when the projection hotspot stops. A paused home Wi-Fi also joins again when
the car parks.

The projection apps see the hotspot's real state: starting, then on, or failed when it didn't
come up. A failed start is tried again each minute. If home Wi-Fi moves to another channel or
width, the hotspot follows: a phone on it drops for a moment and joins again. When it joins on
2.4 GHz with the projection hotspot up, the choice above is made first, so a home Wi-Fi that's
paused, or moved to the hotspot's own channel, drops no phone.

**While driving.** Home Wi-Fi may stay joined (without ap2 mode it goes off when the car is
switched on). Once it's lost with the car on, the car's client stops searching until the car
parks. Mods that ask for home Wi-Fi keep using it while it's joined.

**When parked.** Home Wi-Fi searches and joins again, as it does without ap2 mode. Parked
means switched off, in P, with a door opened and closed (the owner's rule in Settings). Sitting
in P with the car on counts as driving here, except that the hotspot isn't moved to another
channel. When home Wi-Fi isn't wanted, the car's client stays on but idle: it neither joins nor
scans.

**Connect now** (the HMG-API app's Home Wi-Fi page, the Catalogue and Updates tabs' Connect
button, or `hmgapid wifi now [minutes]`) counts as parked while it lasts, with the car on too: home
Wi-Fi searches, joins, and isn't paused for projection. Shifting out of P ends Connect now, and the
drive's rules apply again: not joined yet, it stops searching; joined, it may stay joined, and then
only Back ends it. A gear that can't be read counts as driving.

- **On 2.4 GHz** the hotspot shares home Wi-Fi's channel, so a phone on it drops for a moment when
  home Wi-Fi joins, and once more when you shift out of P: the hotspot goes back to 5 GHz for the
  drive. That second drop comes too when home Wi-Fi has already ended with Back or the minutes.
- **With a phone on the hotspot** it searches every channel for about 10 s in each minute, and only
  the hotspot's own the rest of the time; after 5 minutes it stays on the hotspot's own. A full scan
  takes the radio off the hotspot's channel, and projection sound broke up with one every 8 s (seen
  on a US EV6), so a short break-up is possible in those 5 minutes. Connect now again (after Back)
  starts over, and with no phone on the hotspot every channel is searched the whole time.
- **Back** (`hmgapid wifi back`), or the end of Connect now's minutes, ends home Wi-Fi with the car
  on: the client goes idle, and wireless CarPlay and Android Auto keep their hotspot. Home Wi-Fi
  comes back when the car is next switched off, or with Connect now. With the car off, Back changes
  nothing: that's home Wi-Fi's own time.
- If the car's own hotspot is still up on `wlan0` (ap2 mode was switched on since, and no mod asks for
  projection), the same hotspot comes up on `tether` as home Wi-Fi starts: phones drop once.

**Adding and forgetting networks** works whether home Wi-Fi is on or not. The car's client runs all
the time in ap2 mode and reads its saved networks only when it starts, so HMG-API writes the change
to Android's file and also gives it to the running client. No restart is needed, with two exceptions
that the answer names, on a line that starts with `after-restart:`: the client refuses the change, or
a name with letters outside ASCII is changed or forgotten. Then it counts after a restart.

A new password for the network it's on makes the client leave and join again at once (the answer's
second line starts with `reconnecting:`), so whether it's connected after that says whether the password
is right. With the car on, in P and no Connect now running, it has 30 seconds for that; not back by then,
it's lost as at any other time with the car on. While driving it stays connected, and the new password is
for the next time. The same goes for a network it isn't on while it's joined to another: only saved.

A network whose name no search has shown may be hidden, so it's saved with `scan_ssid=1`: the client then
asks for it by name at each search. The name is kept in `wifi/hidden`, so a later password change, or
picking it from the list once it was found, keeps that.

Forgetting the last saved network ends Connect now, as Back does. So does forgetting the one that was
chosen with `wifi use`; the others can be used again from then on.

**A search you ask for** (`hmgapid wifi scan`, in P only) looks at every channel once. While the
hotspot is up, the idle client is otherwise limited to the hotspot's channel; that limit is lifted for
the search and put back right after. The hotspot stays up, but the radio leaves its channel for a few
seconds, so with a phone on it HMG-API asks first (`wifi scan anyway`). Without ap2 mode the hotspot
goes off for the search, about half a minute (not timed on a car yet), and comes back afterwards. If
the head unit is too slow to answer within 20 seconds, the search still finishes, and the next
`wifi scan` within a minute gets its list without turning the hotspot off again.

Without ap2 mode a phone is only noticed while it uses the Wi-Fi (its recent traffic, looked at three times about a
second apart): one that's connected but idle can be missed, and is then disconnected without a question.
With the second hotspot, the hotspot's own count of connected phones decides.

**The app's page looks by itself** when you open it in P, at most once a minute, but only when that switches
nothing (`wifi scan quiet`): the car's client is on already, beside the second hotspot or for home Wi-Fi, and
no phone is on the second hotspot. Otherwise it shows the last list and says to tap **Scan**, so opening the
page never turns the car's own hotspot off.

**A first setup** with the second hotspot running therefore needs no typed name and no restart: switch
home Wi-Fi on, scan (this works with nothing saved), pick the network, type its password. The search and
the connection look at every channel, wherever the hotspot is, and the hotspot follows to the channel the
client joins on: a phone on it drops once for a moment. Where the second hotspot isn't running yet ([When
it starts](#when-it-starts)), the same steps work on the car's own hotspot, which is off meanwhile, and the
second one comes with the next restart.

**One network you choose** (`hmgapid wifi use <network>`, in P only) is the only one the client tries,
until that request ends or you tap Connect now. As with Connect now, shifting out of P ends the
request: joined, it may stay joined; not joined yet, it stops looking. While home Wi-Fi is off because
your network uses the hotspot's addresses, choosing one is refused, with the ways out.

**The car's client is never turned off in ap2 mode**, with one exception. Turning it off can reload
the Wi-Fi driver (seen on a car), which takes `tether` with it. The exception is a search you ask for
while no hotspot is up: a client that was off before it goes off again afterwards. If the driver
reloads anyway (`tether` gone, or the hotspot's program gone while the hotspot should be up), HMG-API
says so in its log and builds the hotspot again, at most once a minute, and tells the projection
apps as for a restart.

## Your own hotspot

In ap2 mode, your own hotspot (Settings > Enable Hotspot) also runs on `tether`, never on `wlan0`.
It uses its own name, password and security from the car's hotspot settings, never the projection
network's. It follows home Wi-Fi's channel like the projection hotspot, but home Wi-Fi isn't moved
to 5 GHz for it. Up to 5 phones can join.

There's one hotspot at a time, as on a stock car. **Starting your own while the projection
hotspot is up replaces it** (you asked for it; projection comes back when a mod asks once yours
stops). Starting projection while yours is up does nothing, and **stopping either stops
whichever is up**, the projection hotspot included. While a mod asks for projection (the
Wireless mod does), a stopped projection hotspot comes back at the keeper's next look, within
about 10 s: the mod asked for it to stay up.

You can also start and stop it from HMG-API's app (Settings > Wi-Fi, "Your hotspot (ap2
mode)": Start, Stop, Show key) or with `hmgapid ap2 plain` and `hmgapid ap2 down`. Both work on
cars where the car's Settings hide the hotspot.

**No mobile data by default.** Your hotspot is local only: no internet, and no DNS server is
given to the phones on it. To share the car's mobile
data through it:

```
hmgapid allow hotspot_data on
```

Then stop and start your hotspot. It shares the car's hotspot connection the way the stock
hotspot does, and only for your own hotspot, never the projection one. A car without a hotspot
data plan says so, and the hotspot stays local only; so does one whose connection doesn't come
up or goes away (`hmgapid ap2 status` says which). Mods still can't use mobile data through it.
Turning the switch off takes effect within about 10 s.

**A key made for you.** If your hotspot's settings have no password (open, or none set),
HMG-API makes a 16-character WPA2 key for it, keeps it (the same after a restart) and uses it.
Your own password, when there is one, is always used as it is. The car's hotspot settings aren't
changed. To see the key:

- HMG-API's app: Settings > Wi-Fi, "Your hotspot (ap2 mode)", **Show key**;
- `hmgapid hotspot-key`, or the last line of `hmgapid ap2 status`.

The key is never in a log or HMG-API's public state, and system_server and mods can't read
it. To use your own key instead, set a password in the car's hotspot settings.

**Open only by choice.** An open hotspot (no password) runs only after:

```
hmgapid allow hotspot_open on
```

Anyone in range can join an open hotspot. With mobile data shared, they use your data.

## The temporary switches

ap2 mode itself is the `wifi_ap2` setting, with its switch in the app ([Turning it on and
off](#turning-it-on-and-off)). Your own hotspot's two options are command-only switches for now:
`hmgapid allow <name> on|off`, from adb, a root shell or HMG-API's app; `hmgapid allow <name>`
says which it is now. Both are off by default.

| Switch | What it does |
|---|---|
| `hotspot_data` | your own hotspot shares the car's mobile data (needs a hotspot data plan) |
| `hotspot_open` | your own hotspot may run open when its settings have no password |

Settings will replace them, and the app will show them there.

## The car's firewall

Some cars run a whitelist firewall (the Ioniq 6) that drops everything new on an interface it
doesn't know, so a phone on `tether` wouldn't even get an address. On those cars, while the
hotspot is up on `tether`, HMG-API's network keeper opens for it what the stock hotspot gets on
`wlan0` (DHCP, DNS and Bonjour in, everything out over IPv4 and IPv6), plus, for the projection hotspot only, the
ports wireless CarPlay and Android Auto use (IPv4 from the hotspot's own subnet, IPv6
link-local). With mobile data shared, it also
lets the phones' traffic through to the car's hotspot connection. The rules go in as the hotspot
starts, before a phone can ask for an address, come out when it stops, and are put back after
the stock firewall reloads. They're in memory only. Cars without that firewall get none.

Mods' `"network"` rules for `"hotspot"` mean `tether` and its subnet in ap2 mode
([mod-reference.md](mod-reference.md#network)).

## The car's own Wi-Fi settings

The car's Settings assume the client and the hotspot never run at the same time. In ap2 mode:

- **Opening Settings > Wi-Fi, or turning its Wi-Fi switch on,** used to stop the hotspot to make
  room for the client. That stop is ignored for the projection hotspot, so wireless CarPlay and
  Android Auto keep running. Your own hotspot still stops from there, as on a stock car.
- **Enable Hotspot** (in Settings, by voice or from a shortcut) turns the car's Wi-Fi client off
  before starting your hotspot. In ap2 mode an app's request to turn the client off is kept
  back and the client stays on, whatever the hotspot's state: turning it off can reload the
  Wi-Fi driver, which takes `tether` with it, and the next hotspot start needs the client. The
  same goes for the Wi-Fi switch turned off. HMG-API's log says so each time.

- **The client's tab** in the car's Wi-Fi settings, which the stock calls "Wi-Fi Hotspot" (it joins
  a phone's hotspot), reads "Wi-Fi Client" (in English, French, Spanish and Korean; other
  languages keep the stock name), next to the car's own hotspot tab.

Not yet handled: the hotspot's connected-devices list and the status bar's hotspot icon
don't count phones on `tether`.

## Limits

- **One channel.** The hotspot always shares the car's client's channel and width. When home
  Wi-Fi moves, the hotspot moves with it, and phones on it drop for a moment.
- **Radar (DFS) channels can't be shared.** On a network that's on one, projection moves home
  Wi-Fi off it or pauses it; your own hotspot still follows the client there.
- **5 GHz reaches less far.** On-car testing showed the car's 5 GHz signal is the weak side,
  which is why HMG-API only moves home Wi-Fi to a 5 GHz side at -70 dBm or better. Parked far
  from the router, home Wi-Fi may pause during projection instead.
- **One hotspot at a time**, as on a stock car.
- **The hotspot's subnet.** 192.168.77.0/24, 172.20.77.0/24, 10.247.77.0/24 or the stock
  192.168.0.0/24: the first one that nothing else on the unit overlaps. The stock one comes last,
  since many home routers use 192.168.0.x. One your home network uses is remembered, also over
  restarts, and avoided from then on.
- **It stays the same until the next restart.** The car's Android Auto app looks the hotspot's address
  up once and keeps it: on a US Ioniq 5 it failed at every try after the hotspot had moved to other
  addresses, until that app was restarted. If home Wi-Fi joins a network on the
  hotspot's own addresses, home Wi-Fi goes off until the head unit restarts; then the hotspot starts
  on others and both work. `hmgapid wifi move` (the app: "Move the hotspot") moves the hotspot at once
  instead: phones drop, and Android Auto may not connect until a restart. Meanwhile `wifi.json` says
  `"paused"` with `"clash": true`. While the hotspot is off, or once that network is forgotten, nothing
  is in the way and home Wi-Fi joins again. Switching ap2 mode on while the car's own hotspot has run keeps that one's
  192.168.0.1 until the restart, for the same reason. Switching it off moves to that address, so
  Android Auto may need a restart then.
- Mobile data sharing needs a car with a hotspot data plan.

## For maintainers

The parts, for testing and Car Reports:

- **For mods: does home Wi-Fi hold the radio?** `/data/hmgapi/public/wifi.json` (readable by
  apps) has home Wi-Fi's `"state"`. Without ap2 mode, `"up"` or `"searching"` means home Wi-Fi
  has the radio and the projection hotspot is off. In ap2 mode it also has `"beside": true`: the
  projection hotspot runs beside home Wi-Fi, so neither state holds the radio. `"on": true` is there
  while home Wi-Fi has the car's client, joined or not (so there's something to go Back from). HMG-API's
  `Wifi.projectionAp` reads it the same way.

- **The keeper's verbs**: `hmgapid ap2 up | plain | down | status` run the Wi-Fi keeper's
  `ap2` verbs (`state/wifi.sh`). `up` is the projection hotspot, `plain` your own. Root and
  shell may run all four, system_server (its own process, not every uid-1000 app) too, and
  HMG-API's app `plain`, `down` and `status`. `up` and `plain` need ap2 mode on. The keeper's
  script finishes even if the caller goes away. One ap2 change runs at a time (a lock holding
  its holder's pid, taken over when that holder is gone); a stop wins over a start that's
  running, and waits up to 2 minutes for it. `status` gives
  one line: the client's state and frequency, the hotspot's state, channel and phones, the
  subnet and mobile data, then the hotspot key line (not for system_server). By hand, with a
  channel and width for when the client isn't joined:
  `hmgapid sh 'sh /data/hmgapi/state/wifi.sh ap2 up 149 80'`.
  `wifi.sh client5` moves the client to its network's 5 GHz side, `client24` puts it back.
- **hmgapid's Wi-Fi ops** (root and shell): `wifi iface list | add <parent> <name> | del <name>`,
  `wifi dhd get <name> | set proptx|ptxmode <n>`, `wifi wl get chanspec [interface]`. Who may call
  each: [core/hmgapid/README.md](../core/hmgapid/README.md). What on-car testing showed:
  an extra interface created as a station and switched to AP by hostapd comes up, one created
  directly as an AP doesn't; the hotspot's WPA handshake fails unless the driver's `proptx` is
  off; the driver leaves the new interface's MAC all zero (HMG-API gives it `wlan0`'s, locally
  administered and with one more byte changed, since `p2p0` already has the locally administered
  one; never one another interface has). `ap2 up` sets `proptx` to 0, and it stays off for
  the rest of the boot: turned on again, the driver refused the next `0` while the last start's
  interface was still there, so a stop and start fell back to the car's own hotspot (seen on a
  US EV6). It's put back to what it was only when the hotspot leaves `tether` for the stock path:
  the fall back, ap2 switched off, or the keeper stopping. hostapd drops to the wifi user before
  it reads its config, so its config and control socket live in `/data/misc/wifi/hmgapi-ap2/` (root:wifi), not under `/data/hmgapi`.
- **Apple's element (wireless CarPlay) on tcc897x**: the car's hostapd there has no
  `apple_device_ie` setting (a config with it fails to start), and Android's hotspot settings keep
  the element empty, though the framework has its own builder for it that the stock service never
  calls. `WifiAp projection-config` then takes the element from that builder and writes
  `ie_via=driver`. The keeper leaves it out of hostapd's config and, once hostapd is up, runs
  `hmgapid wifi ie add tether`, which adds it to the beacon, probe response and association
  response through the driver's own command (as the tcc803x hostapd does). The element is read
  from the keeper's root-only projection file and never printed or logged (on these builds it
  holds the car's Bluetooth address). hmgapid first sends the driver a `del_ie` with nothing of
  the car's in it, and goes on only if the driver ran it: a driver that doesn't know the command,
  or has Wi-Fi off, answers 0 all the same and prints the whole command to the kernel log. A
  frame counts as done only when the driver cleared the command buffer's first byte. The keeper's
  `ap2 down`, and every `ap2 up` before its hostapd starts, run `hmgapid wifi ie del tether`, so
  the owner's own hotspot never carries it, even for a moment. On tcc803x nothing changes:
  hostapd carries it.
- **The hooks** (system_server): `framework.WifiService.setWifiApEnabledForConnectivity`,
  `setWifiApEnabled`, `getWifiApEnabledState`, `getWifiApMode`. The projection apps' start and
  stop become `ap2 up` and `ap2 down` (Settings' hotspot: `ap2 plain`), and what they read back
  is ap2's own state. Calls from root (the keeper's own tool, which stops the stock `wlan0`
  hotspot itself) and calls without `CHANGE_WIFI_STATE` go to Android's own service as they are,
  so does a stop with nothing of ap2's up. system_server sends the stock hotspot broadcast for each change, the
  keeper's own ones included, with `ap_mode` (1 your hotspot, 2 projection); the projection apps
  start projection only on `ap_mode` 2. In Android Auto's process the hotspot's interface
  (`tether`, or `wlan1` where the driver wouldn't make that: `ap2.json`'s `iface`) answers to the
  name `wlan0` (`framework.NetworkInterface.getDisplayName`), since it takes the hotspot's address
  and MAC from the interface by that name. CarPlay needs no such answer: it counts `tether` as
  Wi-Fi by name (see the top of this page).
- **Public state**: `/data/hmgapi/public/ap2.json`: `mode`, `boot`, `state` (11 off, 12 starting,
  13 on, 14 failed), `iface` (the hotspot's interface this boot: `tether`, or `wlan1` where the
  driver wouldn't make that), `channel`, `gen` (the count of hotspot starts) and `apmode`. No
  name or key. `/data/hmgapi/wifi/ap2/iface` holds the same for the keeper (`<boot> <name>`).
- **Logs**: `/data/hmgapi/logs/hmgapi/wifi.log` (the keeper), `net.log` (the firewall rules),
  and HMG-API's log for the hooks. hostapd logs to logcat (`-s hostapd`).

## What's still to be checked on a car

Wireless Android Auto has run on the second hotspot on a US EV6, with home Wi-Fi not joined, when
its interface was still named `wlan1`. On a car, still to check:

- the interface named `tether`: the driver makes it on each head unit type (tcc803x and tcc897x),
  and wireless CarPlay and Android Auto both start on it (the keeper's log says when it had to use
  `wlan1` instead);

- starting after home Wi-Fi first connects: the first setup on the car's own hotspot, then the second
  one from the next restart;
- the boot hold: after a restart, the phone joining `tether` once, with no stock hotspot first;
- the fall back to the car's own hotspot when `tether` can't start;
- any head unit other than tcc803x (where ap2 mode is off by default), and there wireless CarPlay
  with Apple's element added through the driver (the keeper's `ap2 up` line says whether each of
  the three frames took it);
- wireless CarPlay on `tether`, start to end, with an iPhone, and Android Auto with home Wi-Fi
  joined;
- the move to 5 GHz and the pause at projection start, and both undone after;
- the hotspot following home Wi-Fi to another channel or width with a phone on it, and wireless
  Android Auto or CarPlay on 2.4 GHz with home Wi-Fi in P;
- a network added, changed or forgotten in the running client, and Android's file afterwards;
- home Wi-Fi staying up while driving, and searching again after parking;
- the firewall rules for `tether` on an Ioniq 6;
- your own hotspot from Settings and from the app, the key made for it, and an open one;
- mobile data sharing, on a car with a hotspot data plan;
- a search for networks (`hmgapid wifi scan`): with nothing saved, beside the hotspot, and without ap2
  mode, where the hotspot has to come back; and joining one chosen network (`hmgapid wifi use`);
- a new password for the network the car is on: a right one and a wrong one;
- the rebuild after the Wi-Fi driver reloads;
- the hotspot's address server (dnsmasq) idle while the hotspot is up, and phones still getting an
  address: `top` shows it near 0% (it used a whole core before).
