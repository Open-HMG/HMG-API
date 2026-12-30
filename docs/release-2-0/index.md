# What's New in HMG-API 2.0

HMG-API 2.0 is a major release that turns HMG-API into a **self-contained, self-healing mod platform** for Hyundai, Kia, and Genesis **Gen5W** navigation head units.

> [!WARNING]
> **Beta status note:** While 2.0 is in pre-release (`v2.0.0-beta.x`), not every edge case has been road-tested on every car family. Check the [GitHub Releases](https://github.com/Open-HMG/HMG-API/releases) notes for current testing status. If you need your mods to simply work with zero beta surprises, stay on [1.1.0](https://github.com/Open-HMG/HMG-API/releases/tag/v1.1.0) until 2.0.0 final.

> [!IMPORTANT]
> **Standalone from NEMESIS:** HMG-API 2.0 does not install through NEMESIS and refuses to install alongside it. On a head unit that still has NEMESIS installed, the 2.0 installer stops and changes nothing. See [HMG-API 2.0 vs NEMESIS](../guide/vs-nemesis.md#migrating-to-hmg-api-20) for the safe migration steps.

---

## Headline Features in 2.0.0

### 1. Direct USB Stick Installation (No Computer or Engineering Mode)

You no longer need NEMESIS, ADB, or Engineering Mode to get started. Download a single zip (`hmgapi-<version>.zip`), unzip it onto an empty exFAT/MBR USB stick, plug it into your car, and follow a guided 15-minute process with an on-screen progress display.

- **One download** handles both fresh installs and updates.
- **Rescue stick backup (`HMGAPI-RESCUE`)** is written to your USB stick automatically after installation so you can always recover even if Android fails to start.
- **Dedicated Uninstall stick** (`hmgapi-<version>-uninstall.zip`) lets you return to 100% stock even if the screen won't open and you don't have ADB.

### 2. In-App Mod Catalog (**Get mods**) Over Home Wi-Fi

HMG-API 2.0 ships with **no bundled mods** — instead, you install exactly the mods you want straight from the **Get mods** tab inside the car.

- **Over home Wi-Fi only:** Downloads and update checks never use your car's cellular/telematics modem.
- **Verified packages:** Every download is checked against its pinned SHA-256 hash and author signing key from `Open-HMG/HMG-API`'s live `catalog/`.
- **Automatic dependency & replacement handling:** Installing a mod that `requires` another automatically offers its dependency; a mod that `replaces` an older mod migrates your settings cleanly.
- **USB stick installs still work:** Any `.zip` in `HMGAPI/updates/` gets a clear card in the app with author verification and compatibility details.

![Get mods screen in HMG-API 2.0](../img/screenshots/get-mods.png)

### 3. Home Wi-Fi + Wireless Projection Hotspot Together

On supported head units (enabled by default on `tcc803x` units such as the EV6 / Ioniq 5 / Ioniq 6; opt-in on others), HMG-API 2.0 runs your **home Wi-Fi connection** and the **CarPlay / Android Auto hotspot** simultaneously on dual interfaces (`ap2` mode).

- Wireless CarPlay and Android Auto stay connected to their own hotspot without disconnecting when you pull into your driveway.
- Home Wi-Fi lets you check for mod updates, view dashboards like Kilowatch from your phone, or publish telemetry to Home Assistant.
- Saved network passwords are validated so a missing key never silently overwrites a secured network as open.

![Home Wi-Fi and hotspot settings in HMG-API 2.0](../img/screenshots/wifi.png)

### 4. Self-Healing Boot Guard & Automatic System Rollback

In 1.x, safe mode turned mods off after repeated boot failures, but left modified `/system` files in place. In **2.0.0**, HMG-API goes much further:

- **Automatic file rollback without Android:** If a system file change prevents Android from starting, the boot guard restores `/system` files to the last known-good state before Android even starts, disables the offending mod(s), and reboots once when the car is in Park.
- **Instant apply rollback:** Any failed or power-interrupted `Apply changes` rolls back atomically.
- **Park-only enforcement:** Restarts, applies, installs, and service restarts are gated to Park (`P`). Mods cannot trigger `sys.powerctl` or zygote restarts while driving.
- **Hard safety boundaries:** No mod can load into or hook the rear camera, 360° surround view, parking guide lines, or SOS/eCall services — built in with no override.
- **On-install command permissions:** Vehicle commands (like seat heat or battery conditioning) are approved on the install screen rather than popping up while driving.

![Safety and Boot Guard screen in HMG-API 2.0](../img/screenshots/safety.png)

### 5. Per-Driver Profile Settings

HMG-API 2.0 understands Hyundai/Kia/Genesis driver profiles (**Guest**, **Profile 1**, and **Profile 2**).

- Mod authors mark personal preferences (such as equalizer presets, button mappings, or comfort thresholds) with `"scope": "profile"` in [Settings Schema v2](../settings.md).
- Switching profiles in the car immediately switches those settings and notifies running hooks (`onProfileChanged`).
- Guest profile follows the car's own Guest log-off reset and Copy-to-Profile-1 actions.

### 6. Remapped From Scratch: 641 Hook Points Across 55 Car Builds

Every car map was rebuilt for 2.0 with consistent naming, code-signature verification (`dexsig`), and expanded regional coverage:

- **55 mapped system builds** spanning USA, Canada, Korea, India, Middle East, Brazil, Japan, Singapore, and Indonesia ([Supported cars](../guide/supported-cars.md)).
- **641 stable hook points** covering launcher tiles, steering-wheel & console buttons, split-screen panels, CarPlay/Android Auto projection, instrument cluster & HUD turn-by-turn, audio, and vehicle services ([Hook points](../hook-points.md)).
- **Relocatable native recipes (`native_sites`)** let mods patch in-memory libraries across firmware versions by code pattern instead of breaking on every minor update.

### 7. First-Class Mod Developer Experience

- **`hmgapi-mod` CLI** bundled in the [Mod SDK](../dev/sdk.md) (`new`, `build`, `check`, `deps`, `test`, `package`, `install --adb`, `logs`, `settings`).
- **Off-car `plan_test`** simulates every mapped car in a mod's `system` list without needing manufacturer files.
- **Optional dependencies** (`"optional": true` in `requires`), **`replaces`** migrations, **Settings Schema v2**, and **Bluetooth Low Energy (`hmgapi.client.Ble`)**.
- **Hourly catalog auto-updates:** Tag a new `vX.Y.Z` release in your mod repo and HMG-API's GitHub workflow opens and auto-merges the catalog bump automatically ([Getting Into the Catalog](../dev/catalog-submission.md)).

---

## Upgrade & Compatibility Summary

| Question | Answer |
|---|---|
| **Do 1.x mods work on 2.0?** | Yes — mods built for HMG-API 1.x still install and run on 2.0. |
| **Can I update directly from 1.1.0 to 2.0?** | Only if NEMESIS is **not** installed. If you have NEMESIS + 1.x, turn off ADB over USB, wipe NEMESIS, reboot, and install 2.0 fresh. |
| **Does 2.0 bundle Wireless CarPlay or ADB?** | No. Install them (and any other mod) from **Get mods** in the app or via USB stick ([Core & Official Mods](../mods/index.md)). |
| **Are Car Reports open right now?** | During the 2.0 mapping finalization, new car map / hook-point Car Reports are temporarily paused and reopen once 2.0 goes final. |
| **Can I go back to stock completely?** | Yes — **Settings → Uninstall** or the Uninstall USB stick restores every modified file byte-for-byte ([Uninstalling](../guide/uninstall.md)). |
