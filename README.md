<p align="center">
  <img src="docs/img/hmgapi-icon.png" width="128" alt="HMG-API logo">
</p>

<h1 align="center">HMG-API</h1>

<p align="center">
  The mod manager for Hyundai, Kia and Genesis <b>Gen5W</b> navigation head units.
</p>

<p align="center">
  <a href="https://github.com/Open-HMG/HMG-API/releases/tag/v2.0.0-beta.1">Download 2.0.0-beta.1</a> ·
  <a href="wiki/Installing-HMG-API.md">Install guide</a> ·
  <a href="wiki/Supported-cars.md">Supported cars</a> ·
  <a href="wiki/Troubleshooting.md">Troubleshooting</a> ·
  <a href="https://github.com/Open-HMG/HMG-API/discussions">Discussions</a>
</p>

![The Mods screen: four mods installed, Wireless CarPlay + Android Auto selected](docs/img/screenshots/mods.png)

Mods add features to the head unit: wireless CarPlay and Android Auto, buttons that do more,
a 12V battery monitor, seat heat that starts by itself. HMG-API installs them, gives each one
a switch, settings and a log, and puts back what a mod changed when you remove it.

> [!WARNING]
> **2.0 is in beta.** Not everything in it has been checked on a car yet: the
> [release notes](.github/release-notes/v2.0.0-beta.1.md#not-fully-tested-yet) list what hasn't.
> If you need your mods to just work, stay on
> [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0).

> [!IMPORTANT]
> **2.0 doesn't install alongside NEMESIS.** On a head unit that has it, the install stops and
> changes nothing. **Read [Coming from 1.x](#coming-from-1x) before you wipe
> NEMESIS.** [#444](https://github.com/Open-HMG/HMG-API/discussions/444) has the reasons.

## What 2.0 does

- **Installs from a USB stick.** No computer, ADB or Engineering Mode, and nothing has to be on
  the head unit first.
- **Gets mods in the app.** **Get mods** has the catalogue. Installs and updates come over your
  home Wi-Fi, never the car's mobile data.
- **Keeps home Wi-Fi and the hotspot on together.** Wireless CarPlay and Android Auto keep their
  own hotspot while the head unit is on your home network. It's on by default on head units
  like the EV6's (tcc803x), and off by default on others.
- **Undoes its own mistakes.** A failed change is rolled back at once. If Android can't start
  after a change to system files, HMG-API puts them back and turns on safe mode.
- **Follows your driver profile.** Guest, Profile 1 and Profile 2 can each keep their own mod
  settings.

| Get mods | Home Wi-Fi |
|---|---|
| ![The Get mods screen: the catalogue, with updates beside it](docs/img/screenshots/get-mods.png) | ![The Wi-Fi settings: home Wi-Fi connected, with its own hotspot below](docs/img/screenshots/wifi.png) |

<sub>The screens are 2.0.0-beta.1's, drawn off-car with sample data for a US Kia EV6.</sub>

## Mods

The catalogue lists mods from their own authors' repositories. A few of them:

| Mod | What it does |
|---|---|
| [Wireless CarPlay + Android Auto](https://github.com/Open-HMG/hmgapi-wireless-cp-aa) | Both over the head unit's hotspot, with turn-by-turn on the cluster and HUD |
| [EV routing for Android Auto](https://github.com/Open-HMG/projection-ev-routing) | Battery, charge stops and preconditioning in Google Maps, for E-GMP cars |
| [Battery Watchdog](https://github.com/zpoon/gen5w-BatteryWatchdog) | Logs the 12V battery and warns when it runs low or drains fast |
| [Gen5W Button Mapper](https://github.com/DeFlight/gen5w-button-mapper) | Chooses what each button's press and hold do |
| [Comfort & Startup](https://github.com/lemoyneiv/hmgapi-comfort) | Seat and steering wheel heat, and seat ventilation, by temperature |

HMG-API comes with no mods of its own. Mods made for 1.x still install on 2.0. A mod that isn't
in the catalogue installs from its zip on a USB stick
([Installing and removing mods](wiki/Installing-and-removing-mods.md)).

## Install

It takes about 15 minutes. **Keep the car in P and switched on until the end.**

1. Download `hmgapi-<version>.img.xz` (about 2 MB) from
   [the release](https://github.com/Open-HMG/HMG-API/releases) and write it to a USB stick with
   [Rufus](https://rufus.ie), [balenaEtcher](https://etcher.io) or
   [USBImager](https://gitlab.com/bztsrc/usbimager). **This erases the stick.** Rather copy the
   files, or is it 2.0.0-beta.1, which has only `hmgapi-2.0.0-beta.1.zip`? See
   [Put it on a stick](wiki/Installing-HMG-API.md#put-it-on-a-stick).
2. Put the stick in the head unit, restart the head unit and wait about three minutes. A "no
   update files" message is normal.
3. **Take the stick out** and restart the head unit again. About two minutes after the screen comes
   up, HMG-API installs and shows its progress. Don't switch the car off or press the reset pinhole
   while it does.
4. When it says it's installed, put the stick back in for a minute. HMG-API saves a recovery copy
   on it and says when it's done.
5. **Take the stick out again** and keep it. Left in, it can stop wireless CarPlay and Android Auto
   from connecting.
6. Restart once more. HMG-API is in the app menu.

The [install guide](wiki/Installing-HMG-API.md) also covers copying the files by hand, NEMESIS and
updating. If it doesn't work, see
[The install didn't work](wiki/Troubleshooting.md#the-install-didnt-work).

### Coming from 1.x

> [!WARNING]
> **HMG-API older than 1.1.0, with NEMESIS? Don't wipe NEMESIS yet.** Update HMG-API to
> [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) first. The wipe runs HMG-API's
> own uninstall, and before 1.1.0 that can leave a head unit that doesn't start Android
> ([#397](https://github.com/Open-HMG/HMG-API/issues/397)).

- **1.1.0 without NEMESIS:** put `hmgapi-<version>-update.zip` in `HMGAPI/updates/` on a USB stick,
  then tap **Check USB updates** in the app. Take the stick out and restart once.
- **1.1.0 with NEMESIS:**
  1. Turn off **ADB over USB** if it's on, or the car can't read the stick.
  2. Use **Wipe NEMESIS** in NEMESIS Manager. It removes HMG-API 1.1.0 and its mods too.
  3. Restart the head unit and let it start fully.
  4. Install 2.0 as above, then get your mods again from **Get mods**.

### Afterwards

- **Updates** come through the app: turn on home Wi-Fi in **Settings → Wi-Fi**, or use a USB stick.
- **A car software update removes HMG-API's system files.** Install HMG-API again afterwards
  ([Updating the head unit software](wiki/Updating-the-head-unit-software.md)).
- **To remove HMG-API,** use **Settings → Uninstall**, or the uninstall stick
  (`hmgapi-<version>-uninstall.img.xz`) if the app won't open. Every file goes back to stock
  ([Uninstalling](wiki/Uninstalling.md)).

## Will it work on my car?

HMG-API runs on any Gen5W **navigation** head unit. Head units without navigation ("Display
Audio") are a different system and aren't supported.

What your car gets depends on its **hook map**, which tells HMG-API where things are in your car's
exact software. Without one, mods still install and run, but the parts that change the car's own
apps stay off, and the app says which.

There are maps for 55 software builds. These have been checked on a car:

| Car | Region | Head unit software |
|---|---|---|
| Kia EV6 | USA | 260507 |
| Hyundai Ioniq 5 | USA, Canada | 260903 |
| Hyundai Ioniq 6 | USA, Canada | 260903 |
| Hyundai Creta Electric | India | 260430 |

The rest are waiting for that check, the US EV6's newer 260903 among them. They cover many Hyundai
and Kia models in the USA, Canada and Korea, the Genesis G70, and a few cars in India, Brazil, the
Middle East, Japan, Singapore and Indonesia. **[See the car list](wiki/Supported-cars.md).**

Only the newest software for each car and region gets new maps, so update the head unit first.

## Safety

![The Safety settings: safe mode, the boot guard, and what's off limits to every mod](docs/img/screenshots/safety.png)

- **No mod can touch** the rear camera, the 360 view, the parking guide lines, or SOS and emergency
  calls. No setting turns that off.
- **Restarts, applied changes and HMG-API updates start only in P.** If your car gives no gear
  reading, the app asks you first.
- **You allow a mod's car commands,** such as seat heat or the charge door, before it can use them.
- **Safe mode** turns every mod off without removing anything.

HMG-API also never sends its own messages on the car's network, flashes firmware or collects your
VIN: [What HMG-API never does](wiki/What-HMG-API-never-does.md).

## Help

Something doesn't work, or you have an idea?
[Open an issue](https://github.com/Open-HMG/HMG-API/issues/new/choose) with your car, its head unit
software (e.g. 260903), the HMG-API version and your mods. Never attach raw `/data`, a VIN or serials.

**Car Reports for new cars and requests for new hook points are paused** while every car is mapped
again for 2.0. One sent now is closed automatically. We'll say when they open again.

The [wiki](https://github.com/Open-HMG/HMG-API/wiki) still describes 1.x until 2.0 is final. 2.0's
guides are in [`wiki/`](wiki/Home.md).

## Support the project

[![Support HMG-API](https://img.shields.io/badge/Support_HMG--API-%E2%9D%A4-bf3989?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/Open-HMG/HMG-API/wiki/Support)

HMG-API is free and made by volunteers. If it made your drives nicer, please consider
[supporting the people who build it](https://github.com/Open-HMG/HMG-API/wiki/Support): each
maintainer has their own links there. It keeps the testing and new-car ports going.

---

## For developers

**Making a mod?** Start with [Making mods](wiki/Making-mods.md), the
[`mod.json` reference](docs/mod-reference.md) and the [hook points](docs/hook-points.md). The mod SDK is
`hmgapi-mod-sdk-<version>.zip` on the release. The rest of this section is about HMG-API itself.

### Parts

| Folder | What |
|---|---|
| `core/hmgapid` | root daemon and client (static ARM, no libc) |
| `core/zygote` | `app_process` wrapper: preloads the hook runtime into the zygote, boot guard |
| `core/loader` | `libhmgapi_hook.so`: Dalvik method hooks, loads the runtime jar |
| `core/runtime` | `hmgapi-hook.jar`: hook API, mod loader, launcher and ★-key extension points |
| `core/app` | the HMG-API app (`hmgapi.app`) |
| `core/client` | `hmgapi-client.jar`: for mods' own apps and services (settings, services, USB folders, notices) |
| `install/` | installers: `usb/` (DSP OTA), `adb/`, shared `common/`; `nemesis/` keeps only the uninstall hooks for older releases' NEMESIS listings |
| `core/hookpoints`, `maps/` | the hook point catalogue (stable names; every point and the cars that have it: [docs/hook-points.md](docs/hook-points.md)) and each car's map (`maps/coverage.json`: which points every car has) |
| `mods/examples` | API examples and test fixtures: `hello`, `hello-service`, `side-panel`, `car-check` and more. Open-HMG's own mods live in their own repos: [Wireless CarPlay + Android Auto](https://github.com/Open-HMG/hmgapi-wireless-cp-aa), [ADB](https://github.com/Open-HMG/hmgapi-adb), [adbd](https://github.com/Open-HMG/hmgapi-adbd) ([docs/mod-repos.md](docs/mod-repos.md)) |
| `docs/` | `mod-reference.md` (the `mod.json` reference; `tools/mod-draft.py` drafts one from an existing package), `api-plan.md` (what each community project uses), `vehicle-commands.md`, `wifi-ap2.md` (the hotspot next to the car's Wi-Fi client, on by default on tcc803x head units), `micom-map.md`, `car-test.md` (the on-car test session) |
| `wiki/` | the owners' wiki (GitHub wiki pages: installing, mods, the app, troubleshooting) |
| `tools/` | `lpatch`, patch makers, build settings |

### Installers

Every route carries the same payload and ends in `install/common/install.sh`, so they install
the same thing and [uninstalling](https://github.com/Open-HMG/HMG-API/wiki/Uninstalling) puts
every file and setting back to the stock bytes.

**The one route owners are given** is the USB-entry stick (`install/usbentry/`,
`tools/mkusbentry.py`): the head unit's own update extractor stages the agent and payload, and
its factory init slot installs at the next restart. It needs nothing on the unit first — no
ADB, no Engineering Mode, no over-the-air updates — so it is the only one in the README, the
wiki and the release notes.

A release has that stick as `hmgapi-<v>.img.xz`, a whole stick to write with a USB image writer,
and as `hmgapi-<v>.7z`, the same files to copy (installation and update: plugged into a unit
with an older HMG-API it updates it, and its `HMGAPI/updates` holds the signed update for the
app's Check the USB stick), plus `hmgapi-<v>-update.zip`, that signed update on its own (the app's
home Wi-Fi update downloads it by that name), `hmgapi-<v>-uninstall.img.xz` and `.7z` (the
same route built to uninstall, for an owner with no working app and no adb), the mod SDK and
`SHA256SUMS`. The stick holds 260 packages with one payload, about 400 MB; `tools/mkstick.py`
packs that into about 2 MB, which a zip can't. No release carries mods: owners get them from Get mods, or a mod's own release.

The rest still build locally (`tools/mkinstallers.sh`) and are still tested. They are **for
maintainers and testers, not advertised to owners**. A release also attaches the DSP stick, but
only the install page's fallback for a car that doesn't read the USB stick names it
([#468](https://github.com/Open-HMG/HMG-API/issues/468)); it goes once that route is confirmed
on every car family:

| Local build | For |
|---|---|
| `hmgapi-<v>-adb.zip` | `hmgapi-adb.sh install \| uninstall \| status` over adb, once HMG-API is installed (it uses HMG-API's own root; a first install is a stick's). The development route: the fastest loop on a test unit. |
| `hmgapi-<v>-usb.zip` | the DSP OTA stick (Engineering Mode > USB Copy > DSP > Update OTA), and what the app's own updates unpack (`HMGAPI/updates`); an empty `HMGAPI/UNINSTALL` uninstalls through it |

There are no NEMESIS downloads: HMG-API 2.0 doesn't install through NEMESIS, and is never
installed alongside it (`install/nemesis/README.md`).

### Build and test

```
./build.sh
```

Everything goes to `out/`. Needs clang + lld, JDK 17 and the Android SDK (build-tools, a platform `android.jar`); `tools/mkinstallers.sh` needs 7-Zip (`7zip`) too. No manufacturer files: the loader links against stand-ins for the head unit's libraries (`core/loader/syslib-stubs.sh`, the same bytes as linking the unit's own). Without HMG-API's signing key (`HMGAPI_KEY`) the app is signed with a throwaway key.

GitHub Actions: `ci.yml` builds and runs the off-car tests a push or pull request touches (`tools/test-select.py`; every one weekly), and the fast tier on macOS; `release.yml` turns a version tag (`v1.0.0-beta.1`) into a signed draft release (keys in the `release` environment; every catalogue mod is checked against it first, `tools/mod-compat.sh`, and none is attached); `wiki.yml` publishes `wiki/` to the GitHub wiki.

```
tools/test-all.sh
```

Runs the off-car tests, several at once (`-j N`; ARM code under qemu-arm).
`tools/test-all.sh --fast` runs the ones that need no build and no ARM toolchain,
on Linux or macOS. With stock car files in `~/hmg-cars` (private,
[docs/car-trees.md](docs/car-trees.md)), `tools/cars.py test` runs every test that needs
them on every car you have, and `--report` gives the results to paste in a PR.

## Licence

AGPL-3.0 (see `LICENSE` and `NOTICE.md`).
