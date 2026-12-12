- **Every file says who wrote it and its licence, and mods get clear terms.** Code files carry
  an SPDX header (contributors from the git history, under their GitHub names), and the rest
  is covered by `REUSE.toml`, following [REUSE](https://reuse.software). HMG-API is
  AGPL-3.0-or-later. What mods bundle or copy (the client library, the SDK's own files, the
  example mods) is MPL-2.0, and the runtime and loader carry the HMG-API mod exception, so a
  mod built against HMG-API's mod API can use any licence. `hmgapid.c` stays AGPL-3.0-only,
  as the NEMESIS code it builds on. The SDK now ships the licence texts that apply to it
  (`LICENSES/`). Nothing changes on the head unit.
