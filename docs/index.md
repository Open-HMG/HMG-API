---
layout: home

hero:
  name: HMG-API 2.0
  text: The mod manager for Gen5W head units
  tagline: Add wireless CarPlay & Android Auto, EV routing, cluster turn-by-turn, custom buttons, 12V battery monitoring, and audio tuning to Hyundai, Kia, and Genesis navigation head units — cleanly and reversibly.
  image:
    src: /logo.png
    alt: HMG-API logo
  actions:
    - theme: brand
      text: Install HMG-API 2.0
      link: /guide/install
    - theme: alt
      text: Browse Mod Catalog
      link: /mods/catalog
    - theme: alt
      text: What's New in 2.0
      link: /release-2-0/
    - theme: alt
      text: Build a Mod (SDK)
      link: /dev/sdk

features:
  - icon: 🔌
    title: Standalone USB Stick Install
    details: Install HMG-API 2.0 straight from a USB stick in about 15 minutes — no computer, no ADB, no Engineering Mode, and no NEMESIS required.
    link: /guide/install
    linkText: Read the install guide
  - icon: 📦
    title: Built-In Mod Catalog & Wi-Fi Updates
    details: Browse, install, and update signed community mods right inside the car's HMG-API app over your home Wi-Fi — never using the car's mobile data.
    link: /mods/catalog
    linkText: Explore the catalog
  - icon: 📶
    title: Home Wi-Fi + Car Hotspot Together
    details: Keep Wireless CarPlay and Android Auto connected to the head unit's hotspot while the car joins your home Wi-Fi for mod downloads and Home Assistant.
    link: /release-2-0/
    linkText: See 2.0 highlights
  - icon: 🛡️
    title: Self-Healing Safety & Rollback
    details: Every system change is backed up byte-for-byte, Park-gated, and automatically rolled back by the boot guard if Android ever fails to start.
    link: /guide/never-does
    linkText: How safety works
  - icon: 👤
    title: Per-Driver Profile Settings
    details: Guest, Profile 1, and Profile 2 can each keep their own mod settings — switching automatically with your car's driver profile.
    link: /guide/app
    linkText: Using the app
  - icon: 🛠️
    title: Modern Mod SDK & 641 Hook Points
    details: Build, test off-car against 55 car build maps, sign, and ship mods with hmgapi-mod CLI, reusable GitHub Actions CI, and relocatable native recipes.
    link: /dev/
    linkText: Start developing
---

<div class="vp-doc" style="max-width: 1152px; margin: 2rem auto 0; padding: 0 24px;">

## Inside HMG-API 2.0

HMG-API hooks the head unit's own apps while they run instead of patching their files on disk. Every mod gets its own switch, settings page, permission plan, and log — and removing a mod puts back every single byte it changed.

<div class="screenshot-grid">
  <div class="screenshot-card">
    <img src="./img/screenshots/mods.png" alt="HMG-API Mods screen" />
    <p><strong>Mods tab:</strong> Toggle mods, configure per-profile settings, review plans, and apply changes safely in Park.</p>
  </div>
  <div class="screenshot-card">
    <img src="./img/screenshots/get-mods.png" alt="HMG-API Get mods screen" />
    <p><strong>Get mods:</strong> Install verified community mods and updates directly over your home Wi-Fi.</p>
  </div>
  <div class="screenshot-card">
    <img src="./img/screenshots/wifi.png" alt="HMG-API Home Wi-Fi and hotspot screen" />
    <p><strong>Home Wi-Fi + Hotspot:</strong> Run your home network alongside the car's wireless projection hotspot.</p>
  </div>
  <div class="screenshot-card">
    <img src="./img/screenshots/safety.png" alt="HMG-API Safety and Boot Guard screen" />
    <p><strong>Safety &amp; Recovery:</strong> Built-in boot guard, automatic rollback, safe mode, and rescue stick export.</p>
  </div>
</div>

> [!IMPORTANT]
> **Coming from NEMESIS or HMG-API 1.x?** HMG-API 2.0 is completely standalone and does **not** install alongside NEMESIS. Read [HMG-API 2.0 vs NEMESIS](guide/vs-nemesis.md) before starting so you migrate cleanly.

### Choose Your Path

| I want to… | Start here |
|---|---|
| **Install HMG-API 2.0 on my car** (no coding or computer needed) | [Supported cars](guide/supported-cars.md) → [Install guide](guide/install.md) → [Installing mods](guide/mods.md) |
| **See which mods are available** for CarPlay, Android Auto, EV routing, turn-by-turn, sound, seats, and buttons | [Mod Catalog](mods/catalog.md) · [Core & Official Mods](mods/index.md) |
| **Compare HMG-API 2.0 with NEMESIS** or migrate from 1.x | [HMG-API 2.0 vs NEMESIS](guide/vs-nemesis.md) |
| **Build a mod with the SDK** and test off-car | [Developing for HMG-API](dev/index.md) → [Using the Mod SDK](dev/sdk.md) |
| **Publish my mod in the official catalog** | [Getting Into the Catalog](dev/catalog-submission.md) |
| **Contribute or support the maintainers** | [Contributing](contributing/index.md) · [Maintainers & Support](guide/support.md) |

</div>
