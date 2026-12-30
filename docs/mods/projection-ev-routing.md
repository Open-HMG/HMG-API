# EV Routing (Android Auto & CarPlay)

**Repository:** [`Open-HMG/projection-ev-routing`](https://github.com/Open-HMG/projection-ev-routing) · **Mod IDs:** `egmp-aa-ev`, `egmp-aa-ev-standalone` · **License:** AGPL-3.0

Gives **Google Maps on Android Auto** (and **Apple Maps on CarPlay** in the upcoming 1.0 / `v0.9.0-beta.1` combined build) real live EV telemetry from your Hyundai or Kia BMS — battery % on arrival, smart charging stop planning, realistic DC fast-charging times, and **automatic battery preconditioning** on the way to a fast charger.

---

## Which Build Should You Install?

Two catalog builds exist today (they conflict with each other — install one or the other):

| Build | When to Use It | Notes |
|---|---|---|
| **`egmp-aa-ev`** | You use **[Wireless CarPlay + Android Auto](wireless-carplay-aa.md)** (or want the combined AA + CarPlay update when 1.0 ships) | Uses the Wireless mod's route data hook for preconditioning. The combined Android Auto + CarPlay EV routing release ships as an update to this ID. |
| **`egmp-aa-ev-standalone`** | Wired Android Auto, factory wireless Android Auto, or non-E-GMP EVs without the Wireless mod | Carries the route data patch itself. Remove this first if you later move to the combined `egmp-aa-ev` mod. |

---

## Supported EVs

- **Built & calibrated for E-GMP:** Hyundai **Ioniq 5** (`NEEV`, `NEEV23`, `NEEV23SE`), Hyundai **Ioniq 6** (`CEEV`), and Kia **EV6** (`CVEV`).
- **Other Hyundai & Kia EVs:** Also installs on **Kona Electric** (`OSEV`), **Niro EV** (`DE20EV`, `DE22EV`, `DEEVPBV`, `SG2EV`, `SG225EV`), **Soul EV** (`SK3EV`, `SK3EV21`, `SK3EV22`), and **Ioniq Electric** (`AEPEEV`). Non-E-GMP EVs start from E-GMP parameters and **automatically learn your car** over ~200 km of steady highway driving and 1–2 DC fast-charging stops.
- **Built-in pack guard:** Before sending anything to Maps, the mod checks that the car reports a traction battery SOC and a 50–90 kWh pack — so non-EVs or mismatched packs never receive bogus range data.

---

## Key Features

- **Live Vehicle Energy Model:** Feeds Maps your real usable battery energy learned directly from the BMS (not a static new-car 77.4 kWh guess), adjusted live for outside temperature heating and rolling resistance.
- **Dashboard-Matched Battery % (Sensor 26):** Tells Maps the exact curve between usable energy and cluster SOC (since E-GMP hits zero usable energy around ~2% on the dash), preventing arrival percentages from reading 2% low near empty.
- **Optional Arrival Targets:** Configure desired minimum arrival SOC at charging stops and destinations (defaults to `0` so Maps uses your phone's own settings).
- **Automatic Battery Preconditioning:** When your next planned stop is a DC charger above **50 kW** within **60 minutes**, asks HMG-API's reviewed `conditioning` command to warm the battery automatically.
  - Respects HMG-API's built-in guards (READY state, car's *Battery Conditioning* enabled, pack below ~21 °C / 70 °F, manual stop always wins).
  - Configurable thresholds (minimum kW, start window, arrival distance, max starts per route) apply immediately.
- **Self-Learning Calibration:**
  - Steady highway drives (≥10 km at ≥60 km/h) refine your car's road load factor (`0.7×`–`1.3×`).
  - Guided DC fast-charging sessions refine real charging speeds per 10% SOC band (ignoring slow chargers where the post is the bottleneck).
- **Live Battery Data for Phone Apps:** Sends battery %, cluster range, and odometer over standard Android Auto sensors — works with **A Better Route Planner (ABRP)** and requires no native library patch.
- **Relocatable Native Recipes (`native_sites`):** On HMG-API 2.0, relocatable code-pattern recipes automatically fit all mapped Gen5W Android Auto library builds in memory without touching files on disk.

---

## Sharing EV Logs (Optional)

EV logs help calibrate road load and cold-weather curves across more trims and climates:

1. Create an empty folder named **`egmp-aa-ev-logs`** at the top level of any FAT32/exFAT USB stick.
2. Plug it in while the car is on — within ~20 seconds a popup confirms logs were copied (no GPS location, no full VIN, no timestamps of day).
3. Want **nothing written to head unit storage**? Enable **EV logs: to a USB drive only** in the mod's settings.
4. Drag the `egmp-*.csv` files into an [EV log issue](https://github.com/Open-HMG/projection-ev-routing/issues/new?template=log-submission.yml).
