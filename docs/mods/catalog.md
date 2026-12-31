# Mod Catalog

HMG-API 2.0 ships with no mods pre-installed — you choose exactly what you want on your head unit. Every mod listed below lives in its author's own GitHub repository, is signed with the author's cryptographic key, and is verified by SHA-256 checksum.

- **In HMG-API 2.0:** Connect your car to home Wi-Fi, open **HMG-API → Get mods**, and tap any mod to install or update it.
- **Offline via USB stick:** Click **Download .zip** below, copy the `.zip` file (still zipped) into `HMGAPI/updates/` on a USB stick, plug it into the car, and tap **Get mods → Check the USB stick** ([Installing and removing mods](../guide/mods.md)).
- **Need raw SHA-256 & author key UUIDs?** View the generated [Full Catalog Index](community.md).
- **Built a mod?** Learn [how to get your mod into the catalog](../dev/catalog-submission.md).

<CatalogExplorer />

---

## How Trust & Updates Work in the Catalog

- **Trusted Author Keys (`maps/authors.json`):** Every catalog mod's author key is listed in HMG-API's trusted authors registry, so owners can install it without an unknown-author warning.
- **Key Pinning on Updates:** Once a mod is installed on your head unit, HMG-API only accepts future updates signed by the **exact same author key** (or an explicit cryptographic `key-handover.json` signed by the previous key). Nobody else can hijack a mod's updates.
- **Automatic Hourly Sync:** When a listed mod author publishes a new final GitHub Release (`vX.Y.Z`), HMG-API's automation verifies the zip's signature and checksum, updates `catalog/<id>.json`, and publishes it to `main` — which head units pick up on their next **Get mods** refresh with no HMG-API update required.
- **Compatibility Checks:** Mods declare which car models, regions, firmware versions, or hardware features (like Wi-Fi) they support. If a mod conflicts with another installed mod (for example, `egmp-aa-ev` vs `egmp-aa-ev-standalone`), HMG-API warns you before applying anything.
