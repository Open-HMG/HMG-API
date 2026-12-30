# HMG-API 2.0 vs NEMESIS

Both **HMG-API** and **NEMESIS** ([`xwtk/hmg_nemesis`](https://github.com/xwtk/hmg_nemesis)) are open-source (AGPL-3.0) projects built by and for the Hyundai, Kia, and Genesis Gen5W community.

> [!TIP]
> **Credit where it's due: NEMESIS started all of this.**
> Without **xwtk** and **NEMESIS**, the Gen5W modding community — and HMG-API itself — wouldn't exist in the form it does today. NEMESIS pioneered safe root access, the DSP OTA install route, package management, and groundbreaking early features like turn-by-turn phone projection on Gen5W head units. HMG-API 1.x launched on top of NEMESIS, and much of what we know about Gen5W internals began with the trail NEMESIS blazed.

Starting with **HMG-API 2.0**, the two projects are **completely separate and mutually exclusive**. This page explains how they differ, our open-source contribution model, why 2.0 separated from NEMESIS, whether you should switch, and how to migrate safely if you choose to.

---

## Why HMG-API 2.0 Separated From NEMESIS

HMG-API 1.x originally relied on NEMESIS as an installer and root daemon. As both projects evolved (especially with NEMESIS 1.17 introducing LivePatch), they ended up managing the exact same critical startup files (`/system/bin/app_process`, `/system/etc/install-recovery.sh`, and boot watchdogs):

- **Boot & `app_process` conflicts:** Both systems wrap Android's `app_process` zygote binary and boot hooks. An update or uninstall on one side could leave the other pointing at a missing startup binary — causing the worst boot-loop failures reported by users (see [Discussion #444](https://github.com/Open-HMG/HMG-API/discussions/444) and [Issue #397](https://github.com/Open-HMG/HMG-API/issues/397)).
- **Shared responsibility:** Keeping two independent root/hooking layers synchronized across every firmware and release proved fragile and hard to recover cleanly.

In **HMG-API 2.0**, HMG-API handles its own installation, root daemon (`hmgapid`), safety rollback, and mod catalog end-to-end — and refuses to install on any head unit that still has NEMESIS present so owners are never put into a half-broken state.

---

## Open-Source Philosophy & Community Governance

A core principle of **Open-HMG** and **HMG-API** is **open, collaborative development where anyone can contribute** — paired with disciplined maintainer review and testing so openness never compromises vehicle reliability:

- **Anyone can contribute:** Whether you're submitting a bug fix, adding a hook point, building a third-party mod for the catalog, improving documentation, or testing a beta on your car, pull requests are welcome from anyone in the community.
- **Transparent maintainer review:** Every change goes through public pull-request review on GitHub. Core safety-critical paths (`core/hmgapid/`, `core/zygote/`, `core/loader/`, `install/`, signing, and CI) require sign-off from `@Open-HMG/core`, and everything else is reviewed by `@Open-HMG/maintainers`.
- **Automated + real-car testing:** Pull requests are tested off-car across all 55 mapped builds in CI, and every core release (including betas and release candidates) is checked on real cars before publishing.
- **Decentralized mod ownership:** Mod authors keep their own repositories, signing keys, and release schedules — while HMG-API's catalog automates verification and hourly updates once an author is reviewed.

See [Contributing to HMG-API](../contributing/index.md) to get involved.

---

## Side-by-Side Comparison

| Capability | HMG-API 2.0 | NEMESIS |
|---|---|---|
| **Role in the Gen5W ecosystem** | Declarative mod manager & shared runtime API built around 641 mapped hook points | Pioneering Gen5W root & package platform that launched the community |
| **Installation method** | Direct **USB stick** (exFAT + MBR), ~15 min, no computer or Engineering Mode needed ([Engineering Mode fallback](install-engineering-mode.md) also available) | Engineering Mode / DSP OTA USB stick (or NEMESIS updater) |
| **How mods change the car** | **Declarative `mod.json` + runtime Dalvik hooks & in-memory native recipes** (641 mapped hook points across 55 car builds). Stock APKs stay untouched whenever possible. | Package scripts (`NEMESIS.data`) + file patching / LivePatch |
| **Conflict resolution** | Built-in **engine planner** merges compatible edits, arbitrates shared buttons/settings/cameras, and refuses conflicting changes before applying | Packages manage their own scripts and backups; overlapping packages can collide |
| **In-car Mod Store & Updates** | **Get mods** tab over **Home Wi-Fi** (never cellular), pinned SHA-256 + per-author cryptographic signing keys, hourly auto-sync from GitHub | NEMESIS Manager / Package Store (USB or tethered) |
| **Home Wi-Fi + Projection Hotspot** | Built-in dual-interface support (home Wi-Fi + CarPlay/AA hotspot simultaneously on `tcc803x` and opt-in on others) | Not built-in by default |
| **Boot recovery & rollback** | **Self-healing Boot Guard** automatically rolls back failed `/system` changes *even when Android cannot boot*, disables the offending mod, and reboots in Park. Includes Rescue Stick + Uninstall Stick. | Watchdog & manual package uninstall / Wipe NEMESIS |
| **Safety guardrails** | Hardcoded block preventing mods from hooking rear camera, 360° view, parking guide lines, or SOS/eCall. Park-only gating for applies/restarts. Reviewed vehicle command API (no raw CAN). | General root package platform; safety depends on each package |
| **Per-Driver Profile support** | First-class support for **Guest, Profile 1, and Profile 2** settings & switch hooks | Managed individually by packages if needed |
| **Mod Developer Experience** | Standalone **Mod SDK (`hmgapi-mod` CLI)**, off-car fake head unit `plan_test` across all 55 car maps, reusable GitHub Actions CI, `mod-draft.py` converter | Flexible shell/native scripts & package tooling |
| **Can run side-by-side?** | **No (2.0+).** *(1.1.0 is the last HMG-API version compatible with NEMESIS 1.17.1.)* | **No** alongside HMG-API 2.0 |

---

## Should You Switch?

Both platforms are genuinely capable, and there is **no pressure to switch** if your current setup already does everything you need.

### Staying on NEMESIS (or NEMESIS 1.17.1 + HMG-API 1.1.0) makes a lot of sense if:

- **Your car already works great on NEMESIS:** NEMESIS is a mature, battle-tested root and package platform with a well-established Package Store and active ecosystem of its own — if you're happy with your current packages, there's no rush to tear down a working setup.
- **You rely on NEMESIS-native packages or direct root tooling:** NEMESIS excels as a flexible, general-purpose root environment for shell scripts, LivePatch, and packages built specifically for NEMESIS that haven't been ported to HMG-API yet. *(Mod authors who want to offer their package on HMG-API too can bootstrap a manifest quickly with [`tools/mod-draft.py`](../dev/index.md#porting-an-existing-gen5w-or-nemesis-package).)*
- **You prefer waiting for 2.0 final:** While HMG-API 2.0 is in beta, staying on NEMESIS (or NEMESIS 1.17.1 + HMG-API 1.1.0) is the conservative choice for a daily driver.

### Switching to HMG-API 2.0 makes sense if:

- **You want the Open-HMG & community catalog ecosystem:** Including **Wireless CarPlay + Android Auto 3.0**, **Phone Turn-by-Turn (cluster & AR HUD)**, **EV Routing**, **Car Sound**, **Kilowatch**, **Battery Watchdog**, **Button Mapper**, **Comfort & Startup**, **Tile Manager**, **Split Screen Blocker**, **Bluetooth PAN**, and **Per-Source Volume**.
- **You want zero-friction upkeep:** Direct USB stick install without Engineering Mode, in-car **Get mods** updates over home Wi-Fi (alongside the wireless projection hotspot), per-driver profile settings, Park-gated applies, and automatic boot-guard rollback.
- **You want open, community-driven development:** Anyone can contribute mods, hook points, car maps, or core fixes through open pull requests backed by maintainer review, off-car multi-car CI (`plan_test`), and real-car testing.

---

## Migrating to HMG-API 2.0

If your head unit currently has **NEMESIS** (by itself, or alongside **HMG-API 1.x**) and you decide to move to HMG-API 2.0, follow these exact steps in order — **do not skip Step 1!**

> [!CAUTION]
> **Check ADB over USB BEFORE wiping NEMESIS!**
> If **ADB over USB** is turned on when you wipe NEMESIS, your car's USB port stays stuck in computer mode and will not read the HMG-API 2.0 install stick — and NEMESIS Manager will already be gone!

### Step-by-Step Migration

1. **Turn OFF ADB over USB:**
   - Open **NEMESIS Manager** (press NAV three times) and turn **ADB over USB** off — *and* turn it off in the HMG-API **ADB** mod if you have it installed.
   - **Verify:** Plug any regular USB stick (e.g., with an MP3 on it) into the car's USB data port and confirm the car detects it.
2. **(If on HMG-API 1.x + NEMESIS 1.17):** Do **not** uninstall an older HMG-API (<1.1.0) manually before wiping NEMESIS (see [#397](https://github.com/Open-HMG/HMG-API/issues/397)). Update HMG-API to 1.1.0 first if you're on 1.0.x, OR let **Wipe NEMESIS** remove both cleanly.
3. **Run `Wipe NEMESIS`:** In NEMESIS Manager → **Settings → Wipe NEMESIS** (removes NEMESIS and its packages, and cleans up HMG-API 1.x).
4. **Restart the head unit once** and let it boot fully back to the stock home screen.
   - This ensures anything NEMESIS's removal left behind shows up cleanly before HMG-API 2.0 starts.
5. **Install HMG-API 2.0 fresh** using the [USB Stick Install Guide](install.md).
6. **Re-install your mods:** Connect your home Wi-Fi in **Settings**, open **Get mods**, and install the mods you want from the catalog!

> [!NOTE]
> **Accidentally installed NEMESIS *after* HMG-API 2.0?**
> On the next restart, HMG-API 2.0 displays a banner saying **"NEMESIS is installed too"** and blocks updates until one of them is removed. Tap **What to do** on the banner: either wipe NEMESIS to keep HMG-API 2.0, or uninstall HMG-API 2.0 to keep NEMESIS.
