# Research: a common base state for Wi-Fi and Bluetooth across Gen5W builds

Status: first results and a decided base state, in 2.0 (#528); what it means for the radio is below ("The radio at boot"). Follows #170 (closed), #108, #173 and #517.

## The question

Gen5W head units share one platform, but which Wi-Fi and Bluetooth features work differs from build
to build, and today we find out one car at a time, usually from an owner's bug report:

- Korean builds have the Wi-Fi chip, driver and `hostapd`, but no hotspot feature and no Wi-Fi switch,
  so the car never offers Wi-Fi (#108, #170). Some older US Hyundai and Kia builds have no hotspot
  feature file either.
- Some builds run a whitelist firewall that lets wireless CarPlay find the car, then drops it (the US
  Ioniq 6 on 260507). HMG-API now opens the ports through mod.json `"network"`.
- On the EV6's driver, the Wi-Fi client and the projection hotspot can't run on the radio together,
  so home Wi-Fi only runs while parked.
- #173 found Bluetooth built with BLE turned off in the stack on the units it was tested on,
  although the controller supports it. We don't know yet whether the controller, its firmware and
  the Bluetooth stack are the same on every build.

So a feature that works on one car can fail on another for reasons that are in the stock files,
not in HMG-API or the mod. The goal is to find those reasons up front.

## The goal

1. **A matrix:** for every supported build (`maps/<make>/<model>/<region>/<firmware>`), what it has
   for Wi-Fi and Bluetooth, read from its stock `/system` files.
2. **A base state:** the smallest set of pieces HMG-API's Wi-Fi features (projection hotspot, client,
   home Wi-Fi) and Bluetooth features need to work, with each build marked "has it", "HMG-API can
   supply it" (as #225 does with the hotspot feature file) or "can't work here".
3. **Checks in HMG-API:** `SystemCheck` and the Car Report say which of these a car has, so a mod
   that needs a feature the car lacks gets a clear answer before install, not a bug report after.

## First results (2026 builds)

From a first pass over the 2026 builds' stock `/system` files:

- **One Wi-Fi chip.** Every build with Wi-Fi drives the same Broadcom combo chip (2.4 and 5 GHz
  Wi-Fi with Bluetooth) through `bcmdhd`. The builds differ in firmware and calibration files,
  not in the chip.
- **The board picks the variant.** At boot the unit reads its radio module's id from the board
  and links the matching calibration (and, on some builds, firmware) into `/data/misc/wifi`. The
  variants differ in transmit power tables. So two cars on the same build can use different
  files, and only the car can say which: a Car Report item.
- **Two families of Wi-Fi files:**
  - **A**: most builds (EV6, Ioniq 5 and 6, Genesis, and the newer Hyundai and Kia builds in every
    region).
  - **B**: the older generic Kia and Hyundai builds (the US `KMC`/`HMC` ones and their Korean
    counterparts). Extra firmware and calibration variants and their own `hostapd`, and **no
    hotspot feature file, even in the US**. The projection hotspot isn't confirmed on these yet.
- **The hotspot feature file** is on the US family A builds only (and kept there by
  `featurexml.cfg`). Every other build needs HMG-API's own file (#225).
- **No build ships** `android.hardware.wifi` or the wireless CarPlay and Android Auto feature
  files.
- **Bluetooth is the same everywhere:** the same stack, settings, controller firmware set and BLE
  feature file on every build. BLE support (#173) is one piece of work for all of them, not one
  per car. Some units may carry a different Bluetooth controller (the builds ship firmware for
  more than one), so the Car Report should record which one answered.

## Base state (decided)

What HMG-API brings every supported car to at install, whether or not a mod asks:

1. **Wi-Fi available**: the hotspot feature live (the stock file where there is one, otherwise
   HMG-API's own). It makes the stock software offer the hotspot; it doesn't switch the radio
   on (below).
2. **Wi-Fi client available**: `android.hardware.wifi` and `persist.wifi.state=3`, as
   `"wifi": {"client": true}` does today.

Both go through the same changes mods already use (feature files, `featurexml.cfg` lines,
properties), are shared with any mod that asks for the same, and are undone at uninstall like
any other change. On by default; the owner can turn the base state off (a warning, then their
choice).

### The radio at boot

On the 2.0 alpha (US EV6, 260903, no wireless mod) the features were on but the radio was off
after each start: the driver loaded, unloaded a second later, and stayed off until home Wi-Fi
turned the client on. That's the stock Wi-Fi service. The 2026 builds we have stock files for
carry one of two versions of it, and both act only with the `com.hkmc.software.wifi.module`
feature (every build we have the permissions files of, except the Japanese AX1 EV's).

**Most builds** (the EV6, Ioniq 5 and 6, Genesis, the newer Hyundai and Kia builds):

- Once Android is up it checks the Wi-Fi module: it loads the driver, reads the MAC address and
  unloads it again (`Load & Unload Driver to check module status`). A board that reports no
  module skips this.
- Only when a wireless CarPlay or Android Auto feature is on (no build ships one live; the
  wireless mod turns them on) does it start the projection AP at boot instead (`Wi-Fi AP
  Enabled (for Wireless Connectivity)`).
- It doesn't bring Android's own Wi-Fi client back by itself: it always starts with the client
  and the AP off.

**The older generic Hyundai and Kia software** (the `HMC` and `KMC` builds: US, Canada, Korea;
on the supported cars page, the rows that start "Hyundai Elantra (and Hybrid), Sonata" and "Kia K5, Sorento", not the newer cars with their own builds such as the `CN7PE` Elantra):

- No module check outside factory mode (`skip to load driver in user mode`).
- At `BOOT_COMPLETED` it turns Android's Wi-Fi client back on if it was still on before the
  restart (`Last mode: Wi-Fi Enabled`), with the `android.hardware.wifi` feature present, which on
  these cars only HMG-API's base state or a mod adds. A normal shutdown turns the client off
  first, so this follows a restart that skips it: Apply and restart, or a power cut.
- It starts the projection AP at boot only if it was on last time and a wireless feature is on
  (`Last mode: Wi-Fi AP Enabled (for Wireless Connectivity)`).

On both, the hotspot feature (`wifihotspot`) and the client feature (`android.hardware.wifi`)
decide what the stock software offers (the Wi-Fi settings, the AP mode apps ask about, some
hotspot settings), and on the older software whether a saved client comes back; they don't
power the radio by themselves.

So "Wi-Fi powered" was the wrong promise: no feature file powers the radio. What the base state
gives every car is **Wi-Fi available**: the same switches, and HMG-API's base state doesn't
switch the radio on. On most builds the car's Wi-Fi service only checks the chip at each start,
and the client and hotspot stay off. The older generic Hyundai and Kia software skips that
check, and turns the car's Wi-Fi client back on if it was still on before a restart. Otherwise
the owner (the car's Wi-Fi settings), home Wi-Fi or a mod turns the radio on. HMG-API doesn't
power it itself: an AP or a client nobody uses costs power while the car sits, puts a network up
for nothing, and would take the radio from home Wi-Fi (the client and the AP can't run
together). A wireless mod gets the AP at boot from the stock service (or, on the older software,
from HMG-API's keeper where it wasn't on last time), and from the keeper where the stock apps
don't ask.

On most builds `dumpsys wifi` prints the service's view on a car (`[Feature] Hardware(...), HW
Variant(...), Client(...), Hotspot(...), Wireless(...)`): a Car Report item for the builds still
open, such as the Korean ones where the chip was never seen (#108). The older service only logs
that line at boot (gone from the log buffer within seconds), not in `dumpsys wifi`.

**Not in the base state:** the wireless CarPlay and Android Auto features. Without the wireless
mod's apps they would show an option that doesn't work, so they stay with the mod
(`feature_flags`), and so do its firewall rules (`"network"`).

**BLE (2.0, #173):** no `/system` change is needed for it (the Bluetooth pieces are the same on
every build), so it isn't part of the base state. It comes in 2.0 behind its own switch, off by
default while it's tested (`settings/allow/ble`). The Car Report's "which Bluetooth controller
answered" item comes with #173.

Built on `feat/radio-base` (into `release/2.0`): the base state in the engine, applied by the
installer before its restart, with the owner's switch.

## What to compare, per build

Only what's in the build's stock `/system`, the same files `tools/cars.py` already reads
(`docs/car-trees.md`). The results are hashes, presence and settings. No manufacturer files and no
per-car data go in the repo.

**Wi-Fi**
- driver and firmware: `/system/wifi` (module, firmware, nvram), grouped by md5;
- `hostapd`, `wpa_supplicant` and their configs in `/system/etc/wifi`;
- feature files: `featurexml.cfg` per region (`ro.mobis.targetdir`), the
  `com.hkmc.software.wifihotspot` and `wifi.module` features;
- `/system/etc/permissions`: `android.hardware.wifi*.xml`;
- `init*.rc`: the Wi-Fi, `hostapd`, `set_adb_ip` and `iptrules` services and what they run;
- `build.prop`: `wifi.interface` and the other Wi-Fi properties;
- the firewall rules, where the build has them.

**Bluetooth**
- the Bluetooth stack library (`/system/lib/hw/bluetooth*`, `bplus.default.so` or AOSP), grouped by
  md5;
- controller firmware (`.hcd` or similar) and `/system/etc/bluetooth/*.conf`;
- `com.broadcom.bt.jar` (so far the same md5 on every map);
- `/system/etc/permissions`: `android.hardware.bluetooth*.xml`;
- the Bluetooth stack's own settings, such as whether BLE/GATT is built in.

## How

1. **`tools/radio-matrix.py`** (new): reads each tree in `$HMGAPI_CARS` and writes one row per build
   with each item above, as present/absent, md5 group or value. Like `tools/cars.py test --report`,
   the output is shareable and the inputs aren't.
2. **Group the builds**: builds with the same driver, firmware and stack land in the same group;
   one car from each group is enough to test a feature on.
3. **Write down the base state** in this doc, using the groups.
4. **Car checks**: one Car Report per group for what the files can't tell (whether the chip powers
   up, whether the client and hotspot can share the radio). Owners run it; nothing switches the
   radio on just to look.
5. **Into HMG-API**: new `SystemCheck` items and Car Report fields for anything that turns out to
   matter, in a separate PR.

## Not in scope

- Turning Wi-Fi or Bluetooth on just to see what's there (#170's probe): the owner decides when
  the radio is on.
- Changing drivers or firmware, or flashing anything.
- BLE itself (#173, in 2.0 behind a testing switch) and mod-managed Wi-Fi (#517). This research
  is meant to give both a map of which cars they can work on.

## Help wanted

Car Reports from builds we don't have stock files for, especially the US Santa Fe and other
non-EV Hyundai and Kia models, and the Korean builds.
