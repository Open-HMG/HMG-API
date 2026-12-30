# Core & Official Mods

HMG-API 2.0 ships cleanly with **no bundled mods** — instead, each flagship mod lives in its own repository under **[Open-HMG](https://github.com/Open-HMG)** (or its maintainer's repo), releases on its own cadence, and installs through **Get mods** in the car or via USB stick.

---

## Flagship Mods at a Glance

| Mod | Repository | What It Does | HMG-API 2.0 Status |
|---|---|---|---|
| **[Wireless CarPlay + Android Auto](wireless-carplay-aa.md)** | [`Open-HMG/hmgapi-wireless-cp-aa`](https://github.com/Open-HMG/hmgapi-wireless-cp-aa) | Wireless CarPlay & Android Auto over the car's built-in Wi-Fi hotspot, 48 kHz CarPlay audio, Now Playing, Park & Reconnect | **v2.2.0** in catalog (for 1.1+); **v3.0.0-beta.2** for HMG-API 2.0 (splits TBT out) |
| **[Phone Turn-by-Turn](projection-tbt.md)** | [`Open-HMG/projection-tbt`](https://github.com/Open-HMG/projection-tbt) | Instrument cluster & HUD (including AR HUD) turn-by-turn directions for **wired or wireless** CarPlay & Android Auto | **v1.0.0-beta.2** (catalog PR `#428`); pairs with Wireless 3.0+ or works standalone wired |
| **[EV Routing](projection-ev-routing.md)** | [`Open-HMG/projection-ev-routing`](https://github.com/Open-HMG/projection-ev-routing) | Live BMS battery %, arrival SOC, charge stops, learned road load & DC charge curves, and automatic battery preconditioning in Google Maps (and CarPlay in 1.0 beta) | **v0.8.4** in catalog (`egmp-aa-ev` & standalone); **v0.9.0-beta.1** combined AA + CarPlay |
| **[Car Sound](car-sound.md)** | [`AwsomeFox/hmgapi-car-sound`](https://github.com/AwsomeFox/hmgapi-car-sound) | 5-band EQ, bass boost, speed-sensitive volume/bass/treble curves, low-volume loudness lift, and real Bose amplifier integration across all Android audio | **v1.0.0** released (catalog PR `#681`) |
| **[ADB](adb.md)** | [`Open-HMG/hmgapi-adb`](https://github.com/Open-HMG/hmgapi-adb) | Clean ADB over USB & car hotspot (`:5555`) without breaking wireless CarPlay/AA DHCP | **v1.0.1** in catalog |
| **[adbd (Key-Checked)](adb.md#adbd-key-checked-adb-hmgapi-adbd)** | [`Open-HMG/hmgapi-adbd`](https://github.com/Open-HMG/hmgapi-adbd) | Replaces stock keyless `adbd` with AOSP 4.4.4 `adbd` requiring on-screen *"Allow USB debugging?"* authorization | Developer preview / testing |
| **[CarPlay Identity](adb.md#carplay-identity-carplay-identity)** | [`Open-HMG/CarPlay-Identity`](https://github.com/Open-HMG/CarPlay-Identity) | Shared CarPlay identification layer so multiple mods can coordinate CarPlay identity changes cleanly | Ecosystem infrastructure |

> [!NOTE]
> **Retired in 2.0: `hmgapi-nemesis-shortcut`.** This 1.1 mod added a NEMESIS Manager tile to the app menu. Because HMG-API 2.0 no longer installs alongside NEMESIS, it has been retired and removed from the 2.0 catalog.

---

## How Wireless 3.0, Turn-by-Turn & EV Routing Fit Together in 2.0

In HMG-API 1.x, **Wireless CarPlay + Android Auto (2.x)** bundled turn-by-turn directions inside the wireless mod. For **HMG-API 2.0**, the projection mods are cleanly modularized so each one can be installed independently:

1. **Wired-only or no Wi-Fi hardware?** Install **[Phone Turn-by-Turn](projection-tbt.md)** and/or **[EV Routing](projection-ev-routing.md)** without needing the Wireless mod at all.
2. **Wireless projection + cluster/HUD turns?** Update **Wireless CarPlay + Android Auto to 3.0+ first**, then install **Phone Turn-by-Turn**. Your existing turn-by-turn settings automatically carry over.
3. **Wireless projection + EV routing + preconditioning?** Install **Wireless CarPlay + Android Auto 3.0+** + **EV Routing** (and optionally **Phone Turn-by-Turn**). In EV Routing 0.9+/1.0, relocatable `native_sites` recipes work across every Gen5W library build automatically.

Looking for all community mods (Battery Watchdog, Kilowatch, Button Mapper, Comfort & Startup, Tile Manager, Bluetooth PAN, Per-Source Volume, and more)? Browse the live **[Mod Catalog](catalog.md)**.
