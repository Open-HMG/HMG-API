# Phone Turn-by-Turn (CarPlay + Android Auto)

**Repository:** [`Open-HMG/projection-tbt`](https://github.com/Open-HMG/projection-tbt) · **Mod ID:** `projection-tbt` · **License:** AGPL-3.0

Displays your phone's navigation directions directly on your **instrument cluster** and **head-up display (HUD)** — including **AR HUD** arrows and distance bars — for Google Maps, Waze, Apple Maps, and other navigation apps over **wired or wireless** Android Auto and CarPlay.

---

## Why It's Its Own Mod in 2.0

In HMG-API 1.x, turn-by-turn lived inside the Wireless CarPlay + Android Auto mod. Splitting it into `projection-tbt` means:

- **Wired-only cars** (or cars without Wi-Fi hardware) can enjoy cluster and HUD turn-by-turn without installing Wireless CarPlay/AA.
- **Cleaner fault isolation:** A car missing a turn-by-turn hook point won't break wireless projection, and vice versa.

### Using With the Wireless Mod

| Setup | What to Do |
|---|---|
| **Wired phones only** | Install `projection-tbt` by itself. |
| **Wireless + Turn-by-Turn** | **Update [Wireless CarPlay + Android Auto](wireless-carplay-aa.md) to 3.0+ first**, then install `projection-tbt`. Your old turn-by-turn settings import automatically on first start. |
| **Still on Wireless 2.x?** | Do **not** install `projection-tbt` alongside Wireless 2.x — Wireless 2.x already includes turn-by-turn and conflicts with `projection-tbt` (load order disables Wireless 2.x). |

---

## Features & Capabilities

| Feature | Android Auto | Apple CarPlay |
|---|---|---|
| **Next turn, distance & street name on cluster + HUD** | ✅ On supported AA library builds | ✅ |
| **HUD turn list, lane guidance, destination & remaining distance** | ✅ | ✅ Where sent by phone |
| **AR HUD native turn format (arrow + distance bar)** | Optional setting (off by default) | Optional setting (off by default) |
| **Intersection side streets around maneuver arrow** | Experimental setting (lanes / car road graph) | Setting (iPhone junction info) |
| **Suppresses stock car navigation on cluster while phone guides** | ✅ | ✅ |

---

## How It Works Under the Hood

- **Android Auto:** Patches `libautoreceiver_infobank.so` **in memory only** (the file on `/system` remains stock) so Maps' navigation protobufs reach the mod, which forwards them to the cluster through HMG-API (`AaTurns`). Verified library builds include `48ee793a` (Ioniq 5 & EV6 US 260507, EV6 CAN 260206), `a0bea1c4` (Ioniq 5 CAN 260206), and `dbfe7bd2` (Ioniq 6 CAN 260206 & US 260903), plus relocatable `native_sites` recipes for broader Gen5W coverage.
- **CarPlay:** Requests route guidance from the iPhone over iAP2 and feeds the cluster (`CpTurns`) with zero library patching. Cooperates cleanly with Wireless 3.0 during Bluetooth-to-Wi-Fi handovers.
- **Zero disruption if unsupported:** If a car lacks a matching Android Auto library patch, Android Auto turns stay off cleanly and the car's stock navigation keeps the cluster.
