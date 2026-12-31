# Using the Mod SDK

The **HMG-API Mod SDK** (`hmgapi-mod-sdk-<version>.zip`, attached to every HMG-API release since `1.1.0`) gives you everything you need to scaffold, build, validate, test off-car across all 55 car maps, sign, package, and deploy a mod from your own GitHub repository — **without needing a checkout of HMG-API or any manufacturer car files**.

---

## Prerequisites

- **JDK 17** (`java`, `javac`)
- **Android SDK** (`ANDROID_HOME` with `build-tools` and a platform `android.jar`)
- **Python 3**, `curl`, `zip` / `unzip`
- *(Optional, for on-car deployment)* **`adb`** + a head unit running HMG-API with the **[ADB mod](../mods/adb.md)** enabled

---

## 1. Install & Pin the SDK

Download `hmgapi-mod-sdk-<version>.zip` from [HMG-API Releases](https://github.com/Open-HMG/HMG-API/releases) and unpack it (for example into `~/hmgapi-sdk`), then point `HMGAPI_SDK` at it:

```sh
export HMGAPI_SDK=~/hmgapi-sdk
export ANDROID_HOME=~/Library/Android/sdk   # or ~/Android/Sdk on Linux
```

Every mod repository pins its SDK version and SHA-256 in **`hmgapi-sdk.json`** at the repository root (used by both local scripts and GitHub Actions CI):

```json
{
  "version": "2.0.0",
  "sha256": "<sha256 from the HMG-API release's SHA256SUMS>"
}
```

*(When developing against an unreleased HMG-API commit before a release exists, you can temporarily pin `{"ref": "<full-40-char-commit-sha>"}` and CI will build the SDK from that commit automatically.)*

---

## 2. Generate Your Author Signing Key (Once)

Every HMG-API mod zip is cryptographically signed with its author's key. Generate your key **once** and store it **outside your git repository** (never commit private keys):

```sh
java -cp "$HMGAPI_SDK/lib/hmgapi-engine.jar" hmgapi.engine.Signing keygen ~/hmg-keys/my-author.key
```

> [!IMPORTANT]
> **Guard your author key carefully.** Once owners install your mod, HMG-API only accepts future updates signed by that exact key (unless you explicitly sign a `key-handover.json` from the old key to a new key). Store a backup in a password manager and add the key contents as a GitHub Actions secret (`HMGAPI_AUTHOR_KEY` / `MOD_KEY`) for automated releases.

---

## 3. The `hmgapi-mod` CLI Loop

Run `$HMGAPI_SDK/bin/hmgapi-mod` from the root of your mod repository:

```sh
# 1. Scaffold a brand-new mod repository
$HMGAPI_SDK/bin/hmgapi-mod new my-mod --name "My Mod" --author "YourName"

# 2. Build hooks.jar (from src/), APK (from app/), and any custom build.sh
$HMGAPI_SDK/bin/hmgapi-mod build

# 3. Validate "hmgapi" version floor, hook points, and head-unit shell commands
$HMGAPI_SDK/bin/hmgapi-mod check

# 4. Resolve and cache required catalog mods (for mods with "requires")
$HMGAPI_SDK/bin/hmgapi-mod deps

# 5. Build, fetch deps, and run off-car tests (test.sh or automatic plan_test)
$HMGAPI_SDK/bin/hmgapi-mod test

# 6. Package and sign into out/packages/<id>-<version>.zip
$HMGAPI_SDK/bin/hmgapi-mod package --key ~/hmg-keys/my-author.key
```

### Deploying & Debugging on a Real Car Over ADB

Once your head unit has HMG-API installed and USB ADB turned on:

```sh
# Push zip, install, apply changes, wait for adb, and reboot the head unit
$HMGAPI_SDK/bin/hmgapi-mod install --adb

# Useful flags:
$HMGAPI_SDK/bin/hmgapi-mod install --adb --no-reboot         # skip automatic reboot
$HMGAPI_SDK/bin/hmgapi-mod install --adb --allow-commands    # pre-approve mod's vehicle commands
$HMGAPI_SDK/bin/hmgapi-mod install --adb --dry-run           # print adb commands without running them

# Read your mod's log lines (or a specific background service's log)
$HMGAPI_SDK/bin/hmgapi-mod logs my-mod
$HMGAPI_SDK/bin/hmgapi-mod logs my-mod engine

# Inspect or push settings safely (avoids shell quote stripping on JSON)
$HMGAPI_SDK/bin/hmgapi-mod settings get my-mod
$HMGAPI_SDK/bin/hmgapi-mod settings set my-mod my-settings.json
```

---

## 4. What Else Is Inside the SDK?

| SDK Path | Purpose |
|---|---|
| `bin/hmgapi-mod` | Main CLI wrapper for the full developer loop |
| `bin/build-mod.sh <mod> <out>` | Compiles `src/` → `hooks.jar`, `app/` → APK, and runs optional executable `build.sh` |
| `bin/mkmodpkg.sh <mod> <key>` | Builds & signs `out/packages/<id>-<version>.zip` |
| `bin/check-scripts.sh <mod>` | Ensures scripts only use commands present on Gen5W (`unit-commands.txt`) |
| `bin/check-points.py <mod>` | Verifies your `"hmgapi"` floor includes every hook point your mod declares |
| `bin/upgrade-settings.sh <mod> [--write]` | Migrates a v1 `settings.json` to [Settings Schema v2](../settings.md) |
| `bin/mkicon.sh <image> <dir>` | Generates matching stock-style day/night/disabled launcher tile icons from any PNG or SVG |
| `bin/mkrecipe.py`, `mkmemrecipe.py`, `mkdelta.py`, `sitefind.py` | Creates fixed & relocatable (`native_sites`) in-memory patches and binary deltas |
| `bin/mod-draft.py` | Drafts a `mod.json` from an existing NEMESIS package |
| `lib/hmgapi-engine.jar`, `hmgapi-client.jar`, `hmgapi-hook.jar` | Compile-time and host-test jars |
| `maps/`, `points.txt`, `catalogue/` | Public hook maps (55 builds) and 641 hook point metadata for off-car testing |
| `test/lib.sh`, `test/plan.py`, `test/hmgapi-engine-test.jar` | Host testing harness (`plan_test`, `MemRecipeTest`, `RecipeCheck`, `SiteFindTest`) |

---

## 5. Off-Car Testing With `plan_test`

Test your mod against **every mapped car** your `mod.json` targets right on macOS or Linux — no car or OEM firmware needed:

```sh
#!/bin/sh
set -eu
. "$HMGAPI_SDK/test/lib.sh"

# Runs HMG-API's real engine planner on a fake head unit for every mapped car
# matching your mod's "system" filter:
plan_test "$(dirname "$0")" $HMGAPI_MOD_DEPS

exit $fail
```

What `plan_test` automatically verifies on every matching car map:
1. Your `"system"` rules accept the unit and HMG-API selects the right car map.
2. Zero errors in `engine plan`.
3. Every hook point declared in `hooks.points` (and `PLAN_POINTS`) exists in that car's map.
4. Your hooks load cleanly without conflicts.
5. Your `hooks.native` recipes do not overlap with any required mod's recipes on the same library build.

### Testing Against Private Stock Files (Optional)

If you keep local stock car dumps in `~/hmg-cars` ([Car trees](../car-trees.md)), use `car_tree` and `car_prop` in `test.sh` so tests run when stock files are present and skip cleanly in CI:

```sh
if S=$(car_tree); then
    PRODUCT=$(car_prop ro.build.product)
    # Run MemRecipeTest or SiteFindTest against $S/system/lib/...
else
    echo "no stock tree (skipped)"
fi
```

### Pinning Pre-Release Dependencies (`hmgapi-deps.txt`)

If your mod requires a **pre-release** version of another catalog mod (which isn't in `catalog/` yet), add `hmgapi-deps.txt` at the repo root:

```text
wireless-carplay-aa 3.0.0-beta.2 https://github.com/Open-HMG/hmgapi-wireless-cp-aa/releases/download/v3.0.0-beta.2/wireless-carplay-aa-3.0.0-beta.2.zip <sha256>
```

---

## 6. Automated GitHub Actions CI & Releases

Use HMG-API's official reusable workflow in `.github/workflows/ci.yml` — it reads your `hmgapi-sdk.json`, checks points & scripts, builds your mod, runs all tests, and builds a test package on every push and PR:

```yaml
name: CI
on: [push, pull_request]

jobs:
  mod:
    uses: Open-HMG/HMG-API/.github/workflows/mod.yml@v2.0.0
    # Optional inputs:
    # with:
    #   mods: "my-mod"
    #   ndk: "21.4.7075529"   # Android NDK r21e if your build.sh compiles native C/C++
```

For releases, store your author key in a protected GitHub Environment secret (`HMGAPI_AUTHOR_KEY` / `MOD_KEY`), tag `v<version>` matching `"version"` in `mod.json`, package with `hmgapi-mod package --key ...`, and upload `<id>-<version>.zip` + `SHA256SUMS` to the GitHub Release.
