# Wireless CarPlay + Android Auto

**Repository:** [`Open-HMG/hmgapi-wireless-cp-aa`](https://github.com/Open-HMG/hmgapi-wireless-cp-aa) · **Mod ID:** `wireless-carplay-aa` · **License:** AGPL-3.0

Adds **wireless Apple CarPlay** and **wireless Android Auto** using your Gen5W head unit's built-in Wi-Fi hotspot — no third-party USB wireless adapter required.

---

## Version Guide: 2.2 (HMG-API 1.1) vs 3.0 (HMG-API 2.0)

| Version | Requires HMG-API | Turn-by-Turn Included? | Best For |
|---|---|---|---|
| **2.2.x** (Catalog) | `>=1.1.0` | Yes (built-in) | Owners on HMG-API 1.1.0 |
| **3.0.x** (Beta for 2.0) | `>=2.0.0` | **Moved to [Phone Turn-by-Turn](projection-tbt.md)** | Owners on HMG-API 2.0 |

> [!IMPORTANT]
> **Upgrading from 2.x to 3.0:** Update **Wireless CarPlay + Android Auto to 3.0 first**, *then* install **[Phone Turn-by-Turn](projection-tbt.md)** if you want cluster/HUD directions. Because 2.x still contains the old turn-by-turn hooks, installing `projection-tbt` next to Wireless 2.x causes a conflict that disables Wireless 2.x. When you install `projection-tbt` next to 3.0, it automatically imports your saved turn-by-turn settings!

---

## Key Features

- **Native Wireless CarPlay & Android Auto:** Uses the head unit's own Wi-Fi hotspot (and coexists seamlessly with **HMG-API 2.0's dual Home Wi-Fi + Hotspot (`ap2`) mode** so your car stays connected to your home network in the driveway).
- **48 kHz CarPlay Audio & Now Playing:** Enables music and Siri over Wi-Fi, upgrades **wired CarPlay music to 48 kHz** as well, and keeps song title, artist, and album art refreshed after connecting.
- **Phone Projection Menu & USB Drive Safety:** Opens **Device Connections** directly from Settings on US/Canada builds, and ignores USB flash drives/hubs plugged into the data port so they don't hijack Android Auto into wired mode.
- **Park & Reconnect:** Ends the wireless session cleanly when you park and leave (returning calls and audio to your phone), and automatically reconnects your last phone when you start the car — including smart recovery if the hotspot restarts or moves interfaces under 3.0.
- **Hotspot Firewall Rules:** Optional per-protocol firewall openings for cars whose stock `wlan0` whitelist blocks CarPlay or Android Auto ports (such as the US Ioniq 6).

---

## Confirmed Cars

Documented on-car results (requires a Gen5W head unit with Wi-Fi hardware and an enabled HMG-API hook map — check your 6-digit suffix in **Settings → General → Software info**):

| Car | Region | Confirmed Firmware |
|---|---|---|
| Kia EV6 (`CVEV`) | USA | `260507` |
| Hyundai Ioniq 5 (`NEEV`, `NEEV23`) | USA | `260507` |
| Hyundai Ioniq 6 (`CEEV`) | USA | `260507`, `260903` |
| Hyundai Ioniq 6 (`CEEV`) | Canada | `260206`, `260903` |
| Hyundai Elantra N (`CN7NPE`) | USA | `260903` |
| Kia K5 | USA | `260507` |

Many additional Hyundai, Kia, and Genesis models in USA, Canada, and Korea are listed in `wireless-carplay-aa/mod.json` (`system`) and accepted by the installer automatically.

---

## Setup & First Pairing

1. Install **Wireless CarPlay + Android Auto** from **HMG-API → Get mods** (or drop `wireless-carplay-aa-<version>.zip` into `HMGAPI/updates/` on a USB stick).
2. Return to **Mods**, tap **Apply changes** (in **P**), and restart the head unit when prompted.
3. **Unplug any USB stick** from the car's USB data port.
4. If your phone was previously paired:
   - Delete it from **Device Connections** on the head unit.
   - On your phone, forget the car in Bluetooth **and** remove it from CarPlay / Android Auto settings.
5. With Bluetooth and Wi-Fi turned on, open **Phone Projection → Device Connections** on the car and pair fresh.

### Phone Finds the Car, But Won't Connect?

- Open the mod's settings in HMG-API and enable the **hotspot firewall** option for CarPlay or Android Auto (off by default), then tap **Save settings → Apply changes**.
- Never turn on Engineering Mode's stock **ADB TCP** switch — it collides with the `192.168.0.1/24` hotspot subnet. Use the **[ADB mod](adb.md)** instead.
