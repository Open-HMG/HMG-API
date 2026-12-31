# Contributing

Thanks for helping. Bug reports and ideas go in
[issues](https://github.com/Open-HMG/HMG-API/issues/new/choose); code and docs in pull requests.
Car Reports, new car maps and new hook points are paused until HMG-API 2.0's final mapping
run-through, which remaps every car.

## Before a pull request

- Test off the car. No car files or keys needed for any of it.
  - `tools/test-all.sh --fast`: 44 of the 52 suites (the engine, the install scripts, the
    tools) in under a minute, on Linux or macOS. Needs JDK 17, a C compiler
    and the Python packages at the versions in `tools/requirements.txt`:
    `pip install --require-hashes -r tools/requirements.txt` (in a venv if pip refuses).
    A plain `pip install bsdiff4` gets 1.4, which the delta tools don't work with.
  - `./build.sh`, then `tools/test-all.sh`: every suite, as CI runs them. Also needs
    clang + lld, qemu-arm (binfmt), mksh and the Android SDK, so in practice Linux.
    `git diff --name-only main | tools/test-select.py` names the tests your change
    needs, the same ones CI runs.
- Say which cars (model, region, software version) a change was tested on, or "off-car only".
  With stock car files ([docs/car-trees.md](docs/car-trees.md)), paste
  `tools/cars.py test --report` in the PR: results only, never the files.
- New or changed hook points (paused until 2.0, see above): map them for every car (`tools/map-car.py`); if you have
  stock trees, `tools/cars.py test` must show no FAIL.
- Mod scripts: only commands the head unit has (`tools/check-scripts.sh <mod>`).
- The mods HMG-API ships each have their own repo (Wireless CarPlay + Android Auto:
  [hmgapi-wireless-cp-aa](https://github.com/Open-HMG/hmgapi-wireless-cp-aa);
  [hmgapi-adb](https://github.com/Open-HMG/hmgapi-adb) and
  [hmgapi-adbd](https://github.com/Open-HMG/hmgapi-adbd)): changes
  to a mod go there. A new hook point a mod needs starts here ([docs/mod-repos.md](docs/mod-repos.md), section 4).
- Versions, release candidates and hotfixes (core and mods): [docs/releasing.md](docs/releasing.md).
  Don't change `HMGAPI_VERSION` or a mod's `"version"` in a feature PR: the release PR sets it.
- A change an owner would notice gets a changelog entry as a file of its own,
  `changelog.d/<short-name>.md`, not an edit to `CHANGELOG.md`: two PRs then never conflict
  over it ([changelog.d/README.md](changelog.d/README.md)). CI checks it; tests, CI and
  refactoring need none (a maintainer adds the `no-changelog` label).
- The website lives in `docs/` (VitePress, published to GitHub Pages on merge to `main` by
  `.github/workflows/pages.yml`). Use relative `.md` links between pages (e.g.
  `supported-cars.md`, `../mod-reference.md`) so links work both on GitHub and on the site.
  Preview locally with Node 20+:
  ```sh
  npm ci
  npm run docs:dev      # live preview
  npm run docs:build    # build + check page links
  npm run docs:check    # check internal #fragment anchors and wiki stubs
  ```
- Who reviews what (`.github/CODEOWNERS`): the core team (`@Open-HMG/core`) reviews root, signing, `/system`
  writes and CI (`.github/`, `core/hmgapid/`, `core/zygote/`, `core/loader/`,
  `install/`, `tools/lpatch/`, `SECURITY.md`, `CLAUDE.md`); everything else needs one
  of the Open-HMG maintainers.

## Rules

- Anything that writes to `/system` keeps a stock checksum check, a backup and an
  uninstall that restores the exact stock bytes.
- The repo holds no manufacturer apps or libraries: only hooks, hash-only recipes,
  delta patch sets, checksums and our own code.
- Never collect or publish per-car secrets (VIN, serials, keys, account tokens,
  `/data` contents), in code, reports, logs or issues.
- Vehicle commands go through the car's own services, never our own CAN frames.
- Commit messages describe the change in plain words.

By contributing you agree your work is licensed under the project's AGPL-3.0.
