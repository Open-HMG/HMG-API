# Changelog entries

Each PR puts its `CHANGELOG.md` entry in a file of its own here, instead of editing
`CHANGELOG.md`. Two PRs then never change the same lines, so merging one doesn't leave the
others with a conflict.

- **One file per change**, named after it: `changelog.d/<short-name>.md`, e.g.
  `changelog.d/zygote-usb-rescue.md`. The branch name is a good choice.
- **The file is the entry**, written as in `CHANGELOG.md`: a list item (`- **What changed.**
  Why, and what an owner sees.`), lines wrapped at about 92 characters, continuation lines
  indented two spaces. Say which cars it was tested on, or "off-car only". No headings.
  Several items in one file are fine when a PR makes several changes.
- **Change it in the same PR** as the code, and again in later commits of that PR as the
  change does.
- **Nothing an owner would notice** (tests, CI, refactoring): no file; a maintainer adds the
  `no-changelog` label so the check passes.

CI (`.github/workflows/changelog.yml`, `tools/changelog.py check`) fails a PR that adds an
entry to `CHANGELOG.md` itself, has a file here that isn't an entry, or has no file here
and no label.

`tools/changelog.py show` prints what the next release's entries are. The release PR runs
`tools/changelog.py release <version>`: the entries go into `CHANGELOG.md` under the version
(oldest first) and these files are deleted (`docs/releasing.md`).
