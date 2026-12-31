# Getting Into the Mod Catalog

Listing your mod in HMG-API's official **Mod Catalog** makes it discoverable directly inside the car's **Get mods** screen over home Wi-Fi, adds your author key to HMG-API's trusted authors registry (`maps/authors.json`), and sets up **automatic hourly updates** whenever you publish a new GitHub Release.

---

## Requirements Before Submitting

Before opening your catalog pull request, make sure your mod meets every rule checked by `tools/catalog.py check`:

1. **Hosted on GitHub:** Your mod repository and release download URL must live on GitHub (the head unit's HTTP downloader strictly allows GitHub hosts only).
2. **Signed with your permanent author key:** Built and signed with `hmgapi-mod package --key <your.key>` (or `tools/mkmodpkg.sh`). Never use a throwaway CI key for a catalog release.
3. **Final semantic version (`X.Y.Z`):** The catalog only lists **final releases** — no `-alpha`, `-beta`, or `-rc` suffixes ([Releasing](../releasing.md)).
4. **Immutable release asset:** Attach `<id>-<version>.zip` to a tagged GitHub Release (`v<version>`). Never replace or re-upload a published zip — every fix gets a new patch version.
5. **Valid `mod.json` metadata:**
   - `id`: lowercase `a-z`, `0-9`, `-` (max 64 chars)
   - `name`, `description`, `authors`, `license` (single-line text, no control characters), `version`, `hmgapi` floor, and `"repo": "https://github.com/you/your-mod"`
   - Passes `hmgapi-mod check` and `hmgapi-mod test`
   - Under the engine package limits (≤ 2,000 files, ≤ 64 MiB).

---

## Step-by-Step: Submitting Your Mod

### 1. Publish Your Signed Release on GitHub

Tag your release `v1.0.0` (matching `"version": "1.0.0"` in `mod.json`) and attach `my-mod-1.0.0.zip` to the GitHub Release.

### 2. Run `tools/catalog.py add` in a Fork of HMG-API

Clone your fork of [`Open-HMG/HMG-API`](https://github.com/Open-HMG/HMG-API) on the `main` branch and run one command:

```sh
python3 tools/catalog.py add path/to/my-mod-1.0.0.zip \
  --download https://github.com/you/my-mod/releases/download/v1.0.0/my-mod-1.0.0.zip \
  --repo https://github.com/you/my-mod
```

What this single command does automatically:
- Verifies your zip's cryptographic signature and extracts your author key UUID.
- Generates **`catalog/<id>.json`** with your mod's metadata, compatibility, dependencies, download URL, and pinned **`sha256`**.
- Adds your author key entry to **`maps/authors.json`** (so owners install your mod without the unknown-author warning once included in an HMG-API release).
- Updates **`catalog/index.json`** if present.

### 3. Verify Locally & Open a Pull Request to `main`

```sh
python3 tools/catalog.py check --download --base origin/main
```

Commit `catalog/<id>.json` and `maps/authors.json` (and `catalog/index.json` if modified) and open a pull request against `Open-HMG/HMG-API`'s **`main`** branch.

### 4. CI Verification & Maintainer Review

- **Automated CI (`catalog.yml`):** Downloads your release zip from GitHub, verifies its SHA-256 and cryptographic signature, confirms `id` and `version` inside `mod.json` match the catalog entry, and verifies your PR only touches your own author entry in `maps/authors.json`.
- **Maintainer Review:** A maintainer reviews each new author and mod before merging.

---

## Automatic Hourly Updates (Zero PRs Needed Later)

Once your mod is listed in `catalog/`, **you never need to open a manual PR for new versions again**:

1. Tag your new final release **`vX.Y.Z`** in your own mod repository and attach `<id>-X.Y.Z.zip` (using the same filename pattern as your listed download).
2. Within the hour, HMG-API's **`catalog-update.yml`** workflow discovers the new release, verifies its SHA-256 and that it is signed by your exact listed author key, and opens a catalog bump PR.
3. **`catalog-automerge.yml`** verifies via `tools/catalog.py bump` that *only* the version/download/sha256 bumped forward with the same author key and **merges it automatically** once CI passes.
4. Head units read the live catalog directly from `Open-HMG/HMG-API`'s `main` branch, so owners see your update on their next **Get mods** refresh — no HMG-API release needed.

> [!NOTE]
> Versions can never move backward, and a catalog update can never silently swap the author key.

---

## Rotating Your Signing Key or Replacing an Old Mod ID

### Rotating to a New Key (`key-handover.json`)

```sh
java -cp "$HMGAPI_SDK/lib/hmgapi-engine.jar" hmgapi.engine.Signing handover \
  my-mod ~/keys/old-author.key ~/keys/new-author.key.pub my-mod
```

Keep the generated `key-handover.json` inside every future release of your mod. `tools/catalog.py add` verifies the handover chain and records `"key_from"` so existing head units accept updates signed by the new key seamlessly.

### Replacing Another Mod Under a New ID (`replaces`)

1. List the old mod ID/range in `"replaces"` (and `"conflicts"` so both never run side-by-side) in `mod.json`.
2. If the old mod used a different author key, have its author sign a handover step into your mod's `key-handover.json`.
3. HMG-API's **Updates** screen offers owners *"Replaces `<old name>`"*, migrates matching settings, and removes the old mod cleanly in one Apply plan.

---

## Offering Updates Before You're Listed

Not ready for the main catalog yet (e.g., still in beta)? Just include `"repo": "https://github.com/you/my-mod"` in your `mod.json` and tag releases `vX.Y.Z` with `my-mod-X.Y.Z.zip` attached. Owners who installed your mod via USB stick will still see your newer releases in **Get mods → Updates** (verified against your author key).
