# Contributing to HMG-API

HMG-API and its official mods are free, open-source (**AGPL-3.0**), and built by volunteers. Whether you're a car owner who doesn't write code or a systems/Android engineer, there are plenty of high-impact ways to help.

---

## Ways to Help (No Coding Required)

- **Test pre-releases on your car:** Try `2.0.0-beta.x` or beta mods and report back on the issue/PR with your exact car model, region, 6-digit software version (e.g. `260903`), what worked, and what didn't.
- **Send Car Reports** *(once reopened after 2.0 final)*: Every newly mapped car and firmware version starts with an owner's [Car Report](../guide/car-report.md).
- **Help other owners:** Answer questions in [GitHub Discussions](https://github.com/Open-HMG/HMG-API/discussions) and [Issues](https://github.com/Open-HMG/HMG-API/issues).
- **Improve documentation:** Spot an unclear install step or missing tip? Every page on this site has an **"Edit this page on GitHub"** link at the bottom.
- **Support maintainers directly:** Each maintainer has their own direct links on [Supporting HMG-API](../guide/support.md) (there's no shared pot — donations go directly to the person you choose).

---

## Where Changes Go (Core vs Mod Repos)

HMG-API core and its official mods live in separate repositories under **[Open-HMG](https://github.com/Open-HMG)** ([Mods in their own repositories](../mod-repos.md)):

| Repository | What Lives Here |
|---|---|
| [`Open-HMG/HMG-API`](https://github.com/Open-HMG/HMG-API) | Core daemon (`hmgapid`), zygote wrapper, hook loader/runtime, HMG-API app, client library, **all 641 hook points & 55 car maps**, the Mod SDK, the `catalog/`, and this docs site |
| [`Open-HMG/hmgapi-wireless-cp-aa`](https://github.com/Open-HMG/hmgapi-wireless-cp-aa) | Wireless CarPlay + Android Auto mod |
| [`Open-HMG/projection-ev-routing`](https://github.com/Open-HMG/projection-ev-routing) | EV routing & automatic battery preconditioning mod (`egmp-aa-ev` & standalone) |
| [`Open-HMG/projection-tbt`](https://github.com/Open-HMG/projection-tbt) | Standalone Phone Turn-by-Turn (cluster & AR HUD) mod |
| [`Open-HMG/hmgapi-adb`](https://github.com/Open-HMG/hmgapi-adb) | ADB over USB & Hotspot mod |
| [`Open-HMG/hmgapi-adbd`](https://github.com/Open-HMG/hmgapi-adbd) | Standalone AOSP 4.4 `adbd` mod |

> [!TIP]
> Need a **new hook point** for a mod? Start with a PR to **`Open-HMG/HMG-API`** first — once released in HMG-API's Mod SDK, mod repos pin that SDK release and use the new point.

---

## Building & Testing HMG-API Core Locally

No manufacturer car files or signing keys are needed for building or running the off-car test suite.

### Fast Off-Car Tests (macOS & Linux, < 1 minute)

Runs 44 of the 52 test suites (engine, install scripts, catalog, tools) without needing an ARM cross-toolchain:

```sh
# Install exact pinned Python tool versions (plain `pip install bsdiff4` pulls an incompatible 1.4!)
python3 -m venv .venv && source .venv/bin/activate
pip install --require-hashes -r tools/requirements.txt

# Run the fast test tier (needs JDK 17 + a C compiler)
tools/test-all.sh --fast
```

### Full Build & Complete Test Suite (Linux)

Needs `clang` + `lld`, JDK 17, Android SDK (`build-tools` + platform `android.jar`), `qemu-arm` (`binfmt`), and `mksh`:

```sh
./build.sh                  # builds everything into out/ (throwaway signing key if HMGAPI_KEY unset)
tools/test-all.sh           # runs all off-car suites, including real ARM binaries under qemu-arm

# See exactly which test suites CI will run for your diff:
git diff --name-only main | tools/test-select.py
```

### Previewing the Website Locally

```sh
npm ci
npm run docs:dev      # live preview with hot reload
npm run docs:build    # production build + dead-page check
npm run docs:check    # verify all internal #fragment anchors and wiki stubs
```

### Testing Against Private Stock Car Trees (Optional)

If you keep private stock head-unit trees in `~/hmg-cars` ([Car trees](../car-trees.md)):

```sh
tools/cars.py test --report
```

Paste the text report into your PR description — **results only, never commit or upload stock files**.

---

## Branching & Release Workflow

See [Releasing](../releasing.md) for the full version & branch scheme:

| Branch | Purpose |
|---|---|
| `release/1.1` | Maintenance fixes for the 1.1.x line |
| `release/2.0` | All 2.0 features, hook points, SDK updates, and fixes merged forward from `release/1.1` |
| `main` | Current final release + live tooling/catalog/website workflows (`catalog/`, `docs/`) |

- Target fixes to the **oldest applicable release branch** (maintainers merge forward — don't cherry-pick across lines).
- Don't bump `HMGAPI_VERSION` or a mod's `"version"` inside feature PRs — release PRs handle version bumps.
- **Changelog fragments:** Every user-visible change adds a short file in **`changelog.d/<short-name>.md`** instead of editing `CHANGELOG.md` directly so concurrent PRs never conflict. *(Pure tests, CI, or refactors need none — maintainers add the `no-changelog` label.)*

---

## Hard Project Rules (No Exceptions)

Every PR is reviewed against these core principles (and `@Open-HMG/core` reviews changes to `.github/`, `core/hmgapid/`, `core/zygote/`, `core/loader/`, `install/`, `tools/lpatch/`, and `SECURITY.md`):

1. **Exact stock restoration:** Anything touching `/system` must verify stock checksums, create a one-time backup, and restore exact stock bytes on uninstall.
2. **No OEM binaries or libraries in git:** Only hooks, hash-only recipes, delta patches, checksums, and original open-source code.
3. **Never collect or publish per-car secrets:** Never include VINs, serials, IMEIs, phone numbers, account tokens, certificates, or `/data` contents in code, reports, logs, or issues.
4. **No raw CAN frames:** All vehicle commands go through the car's own reviewed Android services (`BCMManager`, `USMManager`, `HEVManager`, etc.).
5. **Plain-language commits & AGPL-3.0:** Write clear, plain-English commit messages and state which cars (model, region, firmware) you tested on — or *"off-car only"*. By contributing, you agree your work is licensed under **AGPL-3.0**.
