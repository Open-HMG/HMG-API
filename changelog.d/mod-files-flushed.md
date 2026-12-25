- **A power cut soon after installing a mod no longer damages it.** The mod's files could
  still be waiting to be written when the power went, and an empty `mod.json` then blocked
  every Apply and even installing the same mod again (#627). A mod's files, from a stick, adb or
  the catalogue, are now all on storage before the mod goes into place, and the old version is
  deleted only after that. Where it has already happened: installing the mod again works (an
  older version or another author's is still refused; if the files no longer say whose the mod
  is, HMG-API asks you to remove it first), Apply names the mod and what to do, and a file
  that's empty or all zeros is never added to `/system` unless the mod is signed with it that
  way. Off-car only.
