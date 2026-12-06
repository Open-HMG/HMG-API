# Research: a common base state for Wi-Fi and Bluetooth across Gen5W builds

Status: proposal, nothing built yet. Follows #170 (closed), #108, #173 and #517.

## The question

Gen5W head units share one platform, but which Wi-Fi and Bluetooth features work differs from build
to build, and today we find out one car at a time, usually from an owner's bug report:

- Korean builds have the Wi-Fi chip, driver and `hostapd`, but no hotspot feature and no Wi-Fi switch,
  so the chip is never powered (#108, #170). Some older US Hyundai and Kia builds have no hotspot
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
- BLE itself (#173, after 2.0) and mod-managed Wi-Fi (#517). This research is meant to give both a
  map of which cars they can work on.

## Help wanted

Car Reports from builds we don't have stock files for, especially the US Santa Fe and other
non-EV Hyundai and Kia models, and the Korean builds.
