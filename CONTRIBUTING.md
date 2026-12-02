# Contributing

Thanks for helping. Bug reports, Car Reports and ideas go in
[issues](https://github.com/Open-HMG/HMG-API/issues/new/choose); code and docs in pull requests.

## Before a pull request

- Test off the car. No car files or keys needed for any of it.
  - `tools/test-all.sh --fast`: 28 of the 35 suites (the engine, the NEMESIS package
    scripts, the tools) in under a minute, on Linux or macOS. Needs a JDK, a C compiler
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
- New or changed hook points: map them for every car (`tools/map-car.py`); if you have
  stock trees, `tools/cars.py test` must show no FAIL.
- Mod scripts: only commands the head unit has (`tools/check-scripts.sh <mod>`).
- The mods HMG-API ships each have their own repo (Wireless CarPlay + Android Auto:
  [hmgapi-wireless-cp-aa](https://github.com/Open-HMG/hmgapi-wireless-cp-aa);
  [hmgapi-adb](https://github.com/Open-HMG/hmgapi-adb),
  [hmgapi-adbd](https://github.com/Open-HMG/hmgapi-adbd),
  [hmgapi-nemesis-shortcut](https://github.com/Open-HMG/hmgapi-nemesis-shortcut)): changes
  to a mod go there. A new hook point a mod needs starts here ([docs/mod-repos.md](docs/mod-repos.md), section 4).
- Versions, release candidates and hotfixes (core and mods): [docs/releasing.md](docs/releasing.md).
  Don't change `HMGAPI_VERSION` or a mod's `"version"` in a feature PR: the release PR sets it.
- The website lives in `docs/`: see [Editing the website](#editing-the-website).
- Who reviews what (`.github/CODEOWNERS`): the core team (`@Open-HMG/core`) reviews root, signing, `/system`
  writes and CI (`.github/`, `core/hmgapid/`, `core/zygote/`, `core/loader/`,
  `install/`, `tools/lpatch/`, `SECURITY.md`, `CLAUDE.md`); everything else needs one
  of the Open-HMG maintainers.

## Editing the website

The website, https://open-hmg.github.io/HMG-API/, is made from the Markdown in `docs/`
by [VitePress](https://vitepress.dev). A change to the website needs none of the
setup above: no JDK, no Android SDK, and the off-car tests don't run for it.

You need Node.js 20 or newer (CI uses the version in `.nvmrc`; with nvm, `nvm use`)
and Python 3. From the repository's root:

```bash
npm ci                 # once, and after package-lock.json changes
npm run docs:dev       # live preview at http://localhost:5173/HMG-API/, reloads as you edit
npm run docs:build     # what CI runs: fails on a broken link or a page that doesn't compile
```

- **Where things are.** Owners' guides are in `docs/guide/`; developer and maintainer
  pages are directly in `docs/`. The sidebar and top menu are in
  `docs/.vitepress/config.mts`: a new page shows in the sidebar only once it's listed there.
- **Links** between pages start at `docs/` and leave out `.md`:
  `[Car Report](/guide/car-report)`, `[Troubleshooting](/guide/troubleshooting#an-anchor)`.
  VitePress adds the site's `/HMG-API/` prefix itself. Link to code with a full GitHub
  URL (`https://github.com/Open-HMG/HMG-API/blob/main/...`): a relative `../core/...`
  link is a dead link on the website.
- **Images** go in `docs/img/` and are linked relatively from the page
  (`![Mods](../img/screenshots/mods.png)`).
- **Placeholders in angle brackets go in backticks.** Each page is compiled as a Vue
  template, so a bare `<version>` or `<you>` in the text is read as an HTML tag and fails
  the build, and `{{ … }}` is run as code. Write `` `hmgapi-<version>-usb.zip` ``.
- **Generated pages: don't edit them by hand.** `docs/hook-points.md` comes from
  `tools/mkhookdoc.py`; the Community mods page comes from `catalog/`
  (`tools/catalog.py site`, run by `npm run docs:dev` and `docs:build`) and isn't in git.
- Changes go live when merged into main; a pull request that touches `docs/` builds the
  site first. The old GitHub wiki pages only point to the website; edits made there are
  overwritten.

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
