# Releasing: versions, branches, release candidates

How HMG-API and its mods are numbered and released. The same rules hold for core and every
mod repo; each counts its own numbers.

## The scheme

[Semantic versioning](https://semver.org): `MAJOR.MINOR.PATCH`, and pre-releases of the
next version with a suffix:

| Kind | Example | What it is |
|---|---|---|
| alpha | `1.2.0-alpha.1` | early, for people who build HMG-API themselves; may not install cleanly |
| beta | `1.2.0-beta.1` | feature-complete enough to try on a car; features may still land |
| release candidate | `1.2.0-rc.1` | feature freeze: what the final will be unless a blocker turns up |
| final | `1.2.0` | the release everyone gets |

They sort `-alpha.N` < `-beta.N` < `-rc.N` < final, and `N` counts as a number
(`rc.9` < `rc.10`). Only these three suffixes, `N` from 1 with no leading zeros: the
release workflows refuse any other form.

### Which part goes up

| Change | Part | Example |
|---|---|---|
| Fixes only (bugs, maps for already supported cars, docs that ship) | PATCH | 1.1.0 → 1.1.1 |
| New features, new hook points, new mod API, new mod.json fields | MINOR | 1.1.1 → 1.2.0 |
| A change that breaks installed mods or needs owners to reinstall | MAJOR | 1.2.0 → 2.0.0 |

A raised version resets the parts after it (1.1.3 → 1.2.0). For a mod, "mod API" is
what other mods or the mod's settings rely on; a mod whose behaviour changes for owners
without new features is still a PATCH.

### Where the version is written

- Core: `HMGAPI_VERSION` in `core/runtime/java/hmgapi/engine/Engine.java` (hmgapid takes it at build). It names the
  release, the SDK (`hmgapi-mod-sdk-<version>.zip`) and the downloads.
- A mod: `"version"` in its `mod.json`.
- The tag: `v<version>` (`v1.2.0-rc.1`). The release workflows refuse a tag that isn't
  exactly that version, suffix included.

## Branches

From 1.1.0 on, each release line has its own branch, and pull requests go into the branch
for the release they belong to:

| Branch | What goes in | Tags from it |
|---|---|---|
| `release/1.1`, the current final's line | fixes for 1.1.x: bugs, maps for already supported cars, docs that ship | its patches and their rcs (`v1.1.1`, `v1.1.1-rc.1`) |
| `release/2.0`, the next release | features, new hook points, new mod API, new mod.json fields; and every fix from `release/1.1`, merged forward | its alphas, betas, rcs and final (`v2.0.0-alpha.1`, `v2.0.0`) |
| `main` | the latest final, plus what doesn't ship: docs, and the tooling the repository's own workflows run from `main` (Car Report triage, the catalogue) | none |

- **A fix goes into the oldest line it's for**, then is merged forward (`release/1.1` into
  `release/2.0`), so the next release has it too. Don't cherry-pick fixes between lines.
- **Tooling a workflow runs from `main` goes into `main`** (`tools/car-triage.py`, say:
  `car-triage.yml` checks it out from `main`). In a release branch it wouldn't take effect
  until that release's final. `main` is merged into the release branches from time to time,
  so they have it too.
- **At each final**, its release branch is merged into `main`, so `main` is always the
  latest release. The next line's branch is created from the final's tag
  (`git switch -c release/2.1 v2.0.0`), and the PRs held for it are retargeted
  (`gh pr edit <n> --base release/2.1`).
- The PR template asks which branch a PR is for; a maintainer retargets PRs opened against
  the wrong one. That retargeting is the cost of keeping `main` as the default branch.
- CI runs on pull requests and on pushes to `main` and `release/**`. A release branch
  requires its `test` check, so there CI runs on documentation-only pull requests too.
- **The wiki publishes from `main` only** (`wiki.yml`). A `wiki/` change goes with the code
  it describes and is published when that line's final is merged into `main`; a wiki fix
  for what's already released goes straight to `main`.

A patch for an older line (1.0.3 after 1.1.0 is out) is published but not "Latest":
the release workflow marks only the highest final as Latest. Check the "Set as the
latest release" box is clear when publishing such a draft.

## The release candidate flow

1. **Alphas and betas** (optional): features may still land on the release's branch. Each
   is cut from it. 2.0's alpha.1 holds every PR meant for 2.0; after it, only fixes.
2. **rc.1 = feature freeze.** A cutoff date for maintainers goes out first (a tracking
   issue). From rc.1, the branch takes only fixes for the release until the final is out;
   features wait in their PRs (or go to the release after).
   Run every install order on its code first: Actions > CI > Run workflow on the release
   branch, job `orders-full` (about 15 minutes).
3. **rc.N+1 only for a blocker:** something that would make the final worse than the
   release before it (install or uninstall fails, a car that worked stops working, a
   crash loop, data loss). Small fixes that aren't blockers wait for the next patch.
4. **The final is the last rc's code.** Only the version, the CHANGELOG heading and the
   release notes change between the last rc and the final. If anything else has to change,
   that's another rc.

A patch (1.1.1) can have its own rc when the fix is risky; usually it doesn't.

The release PR for each (branch `release/v<version>`, into the line's release branch):
`HMGAPI_VERSION`, the app manifest's version, the CHANGELOG (`tools/changelog.py release
<version>`: what's under "Unreleased" and every `changelog.d/` entry, oldest first, go under
"<version> (date)", and those files are deleted), and `.github/release-notes/v<version>.md`.
A maintainer merges it and pushes the tag on that branch; the release workflow builds a
**draft** once its `release` environment is approved. A
maintainer checks the draft off-car: every file in `SHA256SUMS`, the version in the
update package, and the same signed update in the stick's `HMGAPI/updates`. A release's files:
`hmgapi-<version>.zip` (the USB stick: installation and update), `hmgapi-<version>-uninstall.zip`
(the uninstall stick), `hmgapi-<version>-update.zip` (the signed update; the app's home Wi-Fi
update downloads it by that name), the mod SDK and `SHA256SUMS`, plus `hmgapi-<version>-usb.zip`
(the Engineering Mode DSP stick), unlisted: only the install page's fallback for a car that
doesn't read the USB stick names it (#468), and it goes once that route is confirmed on every car
family. No mods (2.0): owners get them from Get mods or the mods' own releases. Then **every
release, alphas, betas and rcs included, is checked on a car before it's published**
(Discussion #444: an RC is only offered as an update after an on-car check), and the
release notes name the cars it was checked on. An alpha, beta or rc is published as a
pre-release; a final as Latest. A maintainers-only alpha (2.0's alpha.1) carries the car
checks its PRs left for it; its list is the release's maintainers issue.


## Mods

Mod repos follow the same rules with their own numbers (wireless 2.2.0-rc.1 can ship
alongside core 1.1.0-rc.1).

- **The tag must match `mod.json`'s `"version"`**, suffix included; the mod's release
  workflow refuses anything else and makes a pre-release for a tag with `-`.
- **`"hmgapi"` floor names a final core version** (`">=1.1.0"`): mods made for 1.1.0
  install on 1.1.0's betas and rcs as well (the engine checks a final floor against the
  release a pre-release leads to). The mod's CI accepts a final floor on that release's
  rc SDK, with that SDK's hook points (the final is the last rc's code), so a mod's final
  can come out before core's.
- **2.x keeps 1.x's mod API** (`mod.json`, hook point ids, `ModEntry`/`ModContext`, the client
  jar): 2.0 is a major release for owners, not for mods. A range made for 1.x (`"^1.0.0"`,
  `"<2.0.0"`, `">=1.1.0 <2.0.0"`) is met on 2.x as on 1.x's newest, and the plan notes it. A range
  that leaves out newer 1.x releases too (`"~1.1.0"`, `"<1.5.0"`) isn't. 3.x makes no such
  promise yet (`Version.modApi`).
- **A mod pre-release may ask for a core pre-release** (`">=1.1.0-rc.1"`) when it needs
  something only that rc has. Such a floor is checked against the full core version:
  1.1.0-rc.2 and 1.1.0 meet it, 1.1.0-beta.1 doesn't. A mod's **final** release can't
  name a core pre-release (`check-points.py` refuses it): change it to the final
  (`">=1.1.0"`) in the PR that sets the final version.
- Units on 1.1.0-beta.1 or older check every floor against the version without its
  suffix, so on those `">=1.1.0-rc.1"` is met by any 1.1.0 pre-release.
- While a mod and core are both in rc, the mod's `hmgapi-sdk.json` pins core's rc (by
  commit SHA, or the rc's SDK zip); after core's final, the final's SDK zip.

## Where each kind is published

| Kind | GitHub release | Catalogue (`catalog/`, the wiki's Community mods page) |
|---|---|---|
| core final | published, **Latest** (unless it's a patch for an older line) | — |
| core alpha, beta, rc | published as a **pre-release**, never Latest | — |
| mod final | published in the mod's repo | **yes**: the first listing is a catalogue PR (`tools/catalog.py add`, printed by the release run); each later final is opened within the hour by the Catalogue updates workflow (`tools/catalog.py updates`) and auto-merged as a bump |
| mod alpha, beta, rc | published as a pre-release in the mod's repo | **in `catalog/prerelease/`**, by a catalogue PR (`tools/catalog.py add --prerelease`): head units from 2.0.0-beta.2 show it with **Show pre-releases** on, and to a unit that has a pre-release of the same x.y.z; never auto-merged. The final's `add` removes it, and the final's PR still merges itself |
| core test build | published as a **pre-release** `test-<name>`, never Latest (below) | — |

Core releases bundle no mods (from 2.0): Get mods installs a mod from its catalogue entry, and
an owner without home Wi-Fi in reach puts the mod's own release zip in `HMGAPI/updates/`.

The HMG-API app offers what's on the USB stick (the downloads from a release); owners
choose a pre-release by downloading it. Pre-releases' notes say how to go back to the
last final.

## Test builds

A test build is one branch's change for a tester's car, before it's merged: an Enforcing
SELinux car, a car with less memory. It's its own kind beside releases and pre-releases:
tag `test-<name>`, built, tested and signed by the release workflow like a release, and
published as a GitHub pre-release titled "Test build" (GitHub has no third kind), never
Latest. It keeps the version it's built on (1.1.0-rc.5), so the app offers it as
**Reinstall HMG-API** and the next release updates over it. Its files carry the name
(`hmgapi-2.0.0-alpha.1-report-oom-1.zip`, `hmgapi-2.0.0-alpha.1-report-oom-1-update.zip`), and a Car Report from it says which build
it is (`HMG-API 1.1.0-rc.5 (build b7fcb86 …)`).

```
tools/mktestbuild.sh report-oom-1 --pr 347 --issue <N> --note "What to try, on which cars."
```

That writes the notes (install, how to check it's this build, going back) into an
annotated tag on HEAD (committed and pushed) and pushes it. The release workflow waits
for a maintainer's approval, as for a release, then builds and drafts the pre-release
with the tag's message as its title and notes. Check the draft, then:

```
tools/mktestbuild.sh report-oom-1 --publish
```

A new build of the same change takes the next number (`report-oom-2`). Once a real
release carries the change, delete the test build: `tools/mktestbuild.sh report-oom-1 --delete`.

Who can do what: only admins can create `test-*` tags (the "Protect release tags"
ruleset), and only `v*` and `test-*` tags can use the `release` environment's keys.

## Units on 1.0.2

1.0.2 and 1.1.0-beta.1 compare pre-release suffixes as plain strings. That orders alpha,
beta and rc right, and `N` from 1 to 9, but puts `rc.10` below `rc.2`..`rc.9` (and the
same for `beta.10`). Those units compare two suffixes of the same `x.y.z` only for
**mods** (an installed mod against an update of it): core updates from 1.0.2 to any
1.1.0 compare the numbers first, and from 1.1.0-rc.1 on the unit runs the new compare.
So on such a unit a mod's `rc.10` shows as older than its `rc.9`: the app offers no
install, only `engine install --force` over adb, or removing the mod first. Core can use
`rc.10`; for a mod, ten rcs of one version shouldn't happen, and if it would, go from
`rc.9` to the final or to a new version's rc.
