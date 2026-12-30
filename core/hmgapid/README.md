# hmgapid

HMG-API's root daemon and its client, one static ARM binary (no libc, raw syscalls).

```
hmgapid daemon            # needs full root, refuses otherwise
hmgapid boot              # the boot hook: returns at once; detached, starts the daemon and runs /data/hmgapi/boot.sh
hmgapid <op> [args...]    # any user: asks the daemon, prints its output, exits with its code
```

| Caller (SO_PEERCRED) | Ops |
|---|---|
| root (0), shell (2000: adb) | everything: `sh <command>`, `remount rw\|ro`, `wifi iface\|dhd\|wl ...` (below), plus the HMG-API ops |
| the `hmgapi.app` uid (from `/data/system/packages.list`) | `ap2 plain\|down\|status\|default` (never `up`: the projection hotspot is the projection apps'), `hotspot-key` (below), `mods`, `enable <id>`, `disable <id>`, `setting-get <id>`, `setting-set <id> <json> [<profile>]` (3: the car's profile isn't `<profile>` any more, nothing saved; `docs/settings.md`), `log`, `reboot [--gear-unknown-ok]` (only in P: 75 not in P; 76 no gear reading, unless told to go on; 78 the next start would run no zygote, #397, checked first, no override), `allow`, `park-rule`, `services [mod]`, `service-restart\|stop\|start <mod> <name>`, `service-log <mod> <name>`, `usb [mod]`, `vehicle <reading>…` |
| an enabled mod's app (its `apps`, `state/apps.txt`) or service (by session) | its own mod only: `whoami`, `setting-get`, `setting-set <json> [<profile>]`, `services`, `service-restart\|stop\|start <name>`, `service-log <name>`, `usb`, `vehicle <reading>…` (the readings its mod.json lists), and with `"wifi": {"projection": true}` `wifi projection [anyway\|off]` |
| the system user (1000: `system_server`, the CarPlay app) | `ping`, `version`, `profile`, `profile-event <event>`, `ap2 up\|plain\|down\|status\|default\|hooks` (the status without the key line), `wifi projection [anyway\|off]` (the car's Wi-Fi back from home Wi-Fi: `hmgapi.hook.Wifi.takeForProjection`) |
| anyone else | `ping`, `version` |

**Wi-Fi: a hotspot next to the car's client** (ap2 mode, [docs/wifi-ap2.md](../../docs/wifi-ap2.md)).

| Op | Who | What |
|---|---|---|
| `wifi scan [anyway\|quiet]` | root, shell, the HMG-API app | searches for networks now, in P only, up to 20 s, also with no saved network: one line each, `<MHz>\t<dBm>\t<flags>\t<name>`, as `wifi seen` (which has them too from then on). 3 when a phone may be using the car's hotspot (`anyway` searches all the same; the hotspot is back afterwards), 4 with `quiet` (nobody asked, the app's page opening) when the car's Wi-Fi client is off, so a search would turn the car's own hotspot off, 1 when refused or failed, each with a sentence saying why. A search that ends after the 20 s: the next `wifi scan` within a minute gets its list, with no new search |
| `wifi current` | root, shell, the HMG-API app | the network the car's client is joined to under home Wi-Fi; nothing when none |
| `wifi use <network>` | root, shell, the HMG-API app | in P: home Wi-Fi on, as `wifi now` (a running request keeps its limit), with this saved network and no other, in the client's memory only. 0: started; 1 with a sentence: refused (one that starts with `after-restart:`: the running client hasn't read that network yet) |
| `wifi join <network> [key]`, `wifi forget <network>` | root, shell, the HMG-API app | saves or forgets a network, in Android's file and in the running client. 0 with `saved: <network>` or `forgotten: <network>`; a second line starts with `after-restart:` when the running client didn't take the change, and (join) with `reconnecting:` when the client had that network and now tries it with the new key only (not while it's joined to another one, nor when it stays joined because the car isn't in P). A name no search has shown is saved as a hidden network (`scan_ssid=1`). Forgetting the last network, or the one `wifi use` chose, ends the request, as `wifi back`. These first words are fixed, the rest may change |
| `wifi iface list` | root, shell | the wireless interfaces: name, index, type, radio, MAC as its last two bytes only |
| `wifi iface add <parent> <name>` | root, shell | adds an interface on `<parent>`'s radio, always as a station (hostapd switches it to AP), with the parent's MAC, locally administered; says so when the driver leaves its MAC all zero |
| `wifi iface del <name>` | root, shell | removes it ("not there" is no error) |
| `wifi dhd get <name>` | root, shell | reads one of the Wi-Fi driver's own variables, on `wlan0` |
| `wifi dhd set proptx\|ptxmode <n>` | root, shell | sets the driver's flow control, then reads it back; nothing else may be set |
| `wifi wl get chanspec [interface]` | root, shell | read only: the chip's channel, width and band (`chanspec 0x.... channel C width W band B`; default `wlan0`). `wifi wl decode <hex>` decodes a value (for tests) |
| `wifi ie add\|del <interface>` | root, shell | Apple's element for wireless CarPlay, through the driver's own command, for a hostapd without `apple_device_ie` (tcc897x): First a `del_ie` with nothing of the car's in it: if the driver doesn't run it (doesn't know the command, or Wi-Fi is off in the driver: both print the command to the kernel log), nothing more is sent. `add` reads the element from the keeper's root-only projection file (`ie=`), takes off the one added before, adds it to the beacon, probe response and association response and says each frame's result (a frame counts only when the driver ran the command); `del` takes off the one added, from the interface it went on (`ie.sent` keeps both, and stays when the driver couldn't be asked). The element is never printed |
| `ap2 up\|plain\|down\|status` | root, shell, the system uid; the HMG-API app all but `up` | runs the Wi-Fi keeper's `ap2` verb (`state/wifi.sh`): `up` the projection hotspot, `plain` the owner's own, `down`, `status`. 1 when the keeper isn't set up. `status` ends with the `hotspot-key` line, except for the system uid |
| `ap2 hooks` | system_server, root, shell | HMG-API's Wi-Fi hooks are in this boot: the keeper runs ap2 mode only after this (without it 30 s after Android's Wi-Fi is up: the car's own hotspot) |
| `ap2 default` | root, shell, the HMG-API app, the system uid | this head unit's ap2 default as the engine wrote it (`state/ap2.default`): `on` (tcc803x), `off` (the others, an unreadable platform), `none` (no Wi-Fi: no switch) |
| `ap2 waiting` | root, shell, the HMG-API app, the system uid | what ap2 mode, when it's on, still waits for: `after-wifi` (the owner's option `ap2_after_wifi`: home Wi-Fi's first connection, then a restart), `after-restart` (the next restart: that connection was made or the option turned off in this boot, or the keeper first started long after it), `no` (nothing, or it's off) |
| `hotspot-key` | root, shell, the HMG-API app | `hotspot key: <key>`, the WPA2 key HMG-API made for the owner's hotspot when its settings have none; 1 when none was made. Never for system_server or a mod |

Other callers are refused. `hotspot_data` and `hotspot_open` are `allow` switches, like the
others. `allow home_wifi on|off` also publishes the state in the background, so home Wi-Fi's
keeper starts or stops by itself; `on` without the car's Wi-Fi client (the base state off) adds a
line saying to apply and restart. `allow wifi_ap2` is ap2 mode now (the head unit's default, then the owner's switch);
`on` and `off` write `settings/allow/wifi_ap2` or `settings/allow/no_wifi_ap2` and remove the
other, and `on` where the default is off adds a warning line (not yet tested there).
`allow ap2_after_wifi on|off` (the second hotspot starts after home Wi-Fi first connects) adds a line saying
what that does on this head unit: from the next restart, right away, nothing to wait for, or (with the second hotspot off)
that it counts once that's on.

**Services.** The daemon runs the enabled mods' services (`state/services.txt`, written by the engine from `mod.json`): as root, system or the mod's app uid, each in its own session, with its own folder (`run/<mod>/<name>`) and log (`logs/<mod>/<name>.log`), started at boot or once `sys.boot_completed` is 1, restarted with backoff, stopped (TERM, then KILL) when the mod is turned off. It also runs `engine apps` once Android is up and whenever `state/apps.txt` changes.

A service's output comes to the daemon through a pipe, so its log is capped while it runs: 256 KB, then `.1`, and at most 256 KB of output kept a minute (the rest left out, with a line saying so and how much; before, the log was only checked when the service started, and a looping `echo` wrote 885 MB in 8 s). HMG-API's own log (`hmgapi log`, LogKeeper) is one of these services, and LogKeeper keeps each mod's lines to 300 a minute, so HMG-API's own lines stay. A mod's service runs at nice 10 with the lowest best-effort I/O priority (`setpriority`, `ioprio_set`) unless its `mod.json` asks for `"priority": "normal"` (`state/service-priority.txt`); HMG-API's own run at normal priority. Only fds 0-2 reach a service. A mod's service runs in group 2950, or 2951 with home Wi-Fi (real, effective and saved; `state/service-gids.txt`), by which the network keeper's firewall knows its traffic; the user's own group stays a supplementary one, as do its app's groups (`packages.list`) for a service that runs as an app. With mobile data allowed by the owner it keeps its user's own group.

**The mods' state.** Whatever changes it (`enable`, `disable`, `setting-set`, safe mode, `micom-watch`) returns at once and has the engine publish it (`engine publish-state`), one at a time: a change leaves `state/publish.want`, and only the process holding `state/publish.lock` runs the engine, again while a new `.want` is there. So any number of changes during a publish are one more publish after it. A request has three tries, also one made while the one before it fails. `state/publish.doing` stays when they all failed or it was cut off (a restart); the daemon looks for one once Android is up, then every minute, and has it tried once: when it first sees it, then after 5 minutes, 10, 20, up to an hour, until it works or something changes again. A publish still running after 30 minutes (hung: it waits 15 for the engine's lock at most) is ended and counts as failed.

**Safe mode.** While `/data/hmgapi/SAFE` is there (`engine safe on`, the app's switch, the zygote wrapper's boot guard, or the file by hand), the daemon keeps only HMG-API's own lines of `services.txt`: every mod's service stops, boot-start ones included, and none starts, even right after a restart before the engine has run. `hmgapid binds` leaves the mods' binds out too, but `/sbin/adbd`'s. When the file comes or goes it has the engine publish the state again (every mod off: apps, network rules, the public state) and runs `engine apps`. `engine` is open to root, shell and the HMG-API app, so `hmgapid engine safe on|off` works from adb and from the app.

**Restart.** Before the checks in the table, `reboot` refuses with 77 (no override) while an HMG-API install or uninstall runs: `/dev/.hmgapi-install/pid` (`install/common/lib.sh`, `install_lock`) names a live process whose command line has `install.sh` or `uninstall.sh`. A lock left by one that was killed doesn't count.

**Boot.** `hmgapid boot` is the boot hook's only line (`install-recovery.sh`, `qb_runtime.sh`); HMG-API 1.x's NEMESIS service ran it too. It returns at once, so the boot script goes straight on to NEMESIS's start. A detached child (own session, none of the caller's fds) starts the daemon if none runs (the zygote wrapper usually started it already) and, if it's the first call this boot, runs `/data/hmgapi/boot.sh` (HMG-API's boot steps: binds, the app's installer, `hook-check.sh`, the NEMESIS sync, `engine recover`; output in `boot.log`). The lock is `/dev/.hmgapi-boot`, made with `O_EXCL` on tmpfs (gone at every boot). So whichever trigger comes first runs the boot steps, and the others do nothing.

Abstract socket `@hmgapid` (no file permissions involved; the bind is also the single-instance lock). Request `LFD1` + argc + length-prefixed args; response frames `O` (output, streamed) and `X` (exit code). Log: `/data/hmgapi/hmgapid.log` (256 KB, then `.1`): each request and its exit code, except `ping` and reads that succeed (`version`, `whoami`, `vehicle`, `setting-get`, `log`, `service-log`, `micom-log`).

Started from NEMESIS's daemon (`native/su.c`, `util.c`); what reviewing it turned up and how hmgapid differs:

- any app got root (sockets `0666`, peer uid only logged) → ops per caller
- the pidfile "already running" check matched an unrelated process with the same pid and start time (seen on a car: the daemon was gone for a boot) → no pidfile
- `umask 0` left files world-writable → `umask 077`, and `/data/hmgapi` folders are set to `0700` at every start
- `/system` remounted rw at every start and left rw → only on request
- output buffered until the command exits, silently cut at 512 KB → streamed
- a client that sent nothing held a forked worker forever → 30 s request timeout, at most 8 workers
- started from adb it ran with adbd's capability set (CapEff `0xc0`) → refuses to start without full root

`./build.sh` → `out/hmgapid`. `./test.sh` runs the real daemon and client under qemu-arm against a temp root (the four caller kinds, streaming, 220 KB output, mod and settings ops, services (start, backoff, restart, stop, removal, identity by session), USB folders, bad ids, single instance, oversized and malformed requests).

Tested on a US EV6 (260507), 2026-10-27, started through the NEMESIS daemon (no boot hook yet): refuses weak root, `version`, `mods`, `sh` (CapEff `3fffffffff`, exit codes).

**Vehicle readings.** `vehicle <name>…` checks each name against
`state/vehicle.txt` (`<mod> <reading>`, written by the engine from each enabled mod's
`"vehicle": {"read": [...]}`) and passes the request to HMG-API's vehicle service
(`hmgapi.vehicle.Hub`, abstract socket `@hmgapi-vehicle`, root callers only), which
answers `<name> <value>` lines. hmgapid runs that service (mod `hmgapi`, the only
service allowed to run `/system/framework/hmgapi-hook.jar`) while any enabled mod
declares readings.

**Car events.** A mod's event script (`"car_events"`) is one of its services, `on-<event>`,
start `manual`, no restart, the event as its argument; the vehicle service starts it
through `state/ctl` when the event comes and watches it in `services.status` (it puts the
service back to `stopped` after each run, so the next `exited` is the next run's), and stops
it when its time is up. Which mods asked: `state/events.txt` (`<mod> <event> <service|->`).
`park-rule [door|closed|<10-1800>]` (root, shell, the HMG-API app): the owner's rule for
when the car counts as parked, in `settings/park_rule`; no argument: the rule now (`door`
until the owner picks).

**Network keeper.** HMG-API's other own service, `hmgapi net`, runs
`state/net.sh` (the only script a `hmgapi` service may run; the engine writes it,
`hmgapi.engine.Network`) while any enabled mod has `"network"` asks or some are still
in: it applies `state/net.rules`, re-applies what the stock firewall removes, and takes
everything out when it's stopped (TERM).
