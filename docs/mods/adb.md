# ADB, adbd & CarPlay Identity

In addition to user-facing feature mods, Open-HMG maintains focused utility and infrastructure mods for developers, power users, and cross-mod coordination.

---

## ADB (`hmgapi-adb`)

**Repository:** [`Open-HMG/hmgapi-adb`](https://github.com/Open-HMG/hmgapi-adb) · **Mod ID:** `adb` · **Status:** In Catalog (`v1.0.1`) · **Platform:** `tcc803x`

Cleanly toggles **ADB over USB** and **ADB over the car's Wi-Fi hotspot (`192.168.0.1:5555`)** without breaking Wireless CarPlay or Android Auto.

### Why Use the ADB Mod Instead of Engineering Mode?

The head unit's built-in Engineering Mode **ADB TCP** switch (`persist.service.adb.tcp.enable=1`) assigns `192.168.0.123` to `eth0` — directly colliding with the Wi-Fi hotspot's `192.168.0.1/24` subnet. That causes the kernel to route DHCP offers out `eth0`, leaving phones unable to get an IP address on the hotspot so wireless CarPlay and Android Auto fail.

The **ADB** mod disables that stock switch and enables network ADB cleanly via `persist.adb.tcp.port` instead.

### Settings

| Setting | Default | What It Does |
|---|---|---|
| **ADB over USB** | On | Switches the USB port to device/computer mode (`persist.sys.usb.config=adb`). **While enabled, the USB port will not read USB sticks, rescue sticks, or wired phones.** Turn off (`host,adb`) when finished. |
| **ADB over Wi-Fi** | Off | Listens on `192.168.0.1:5555` over the car's hotspot (`adb connect 192.168.0.1:5555`). Keep off unless actively developing — stock `adbd` does not verify keys. |

Changes apply immediately (toggling ADB over Wi-Fi restarts `adbd`). Removing the mod restores your prior USB/ADB settings.

---

## adbd — Key-Checked ADB (`hmgapi-adbd`)

**Repository:** [`Open-HMG/hmgapi-adbd`](https://github.com/Open-HMG/hmgapi-adbd) · **Mod ID:** `adbd` · **Status:** Developer Preview (not yet in catalog)

Gen5W's factory `/sbin/adbd` never checks RSA public keys — any computer plugged into USB or connected to the car's hotspot can open an ADB shell without confirmation.

`hmgapi-adbd` replaces it **in memory / runtime via a bind mount** with an AOSP 4.4.4 `adbd` binary compiled for API 19 (`TCC803x`):

- New computers trigger Android's standard **"Allow USB debugging?"** confirmation dialog on the car's screen before granting access (over both USB and Wi-Fi).
- Because it uses a runtime bind mount over `/sbin/adbd`, the read-only root partition is never modified; turning the mod off or rebooting without it restores the stock `adbd`.

---

## CarPlay Identity (`CarPlay-Identity`)

**Repository:** [`Open-HMG/CarPlay-Identity`](https://github.com/Open-HMG/CarPlay-Identity) · **License:** AGPL-3.0

An ecosystem coordination mod designed to share CarPlay identification hooks cleanly across multiple mods (such as Wireless CarPlay, Phone Turn-by-Turn, and EV Routing for CarPlay) so mods don't have to fight over iAP2 / CarPlay identity hooks independently.
