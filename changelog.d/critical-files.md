- **Mods can't replace any library Android needs to start.** The list of files a mod may not
  change missed many of them: `libandroid_servers`, `libjavacore`, `libskia`, `libmedia`,
  `libsurfaceflinger`, what `vold`, `netd` and `e2fsck` load, and also `SettingsProvider` and
  `platform.xml`. A mod replacing one of those by mistake could leave the head unit unable to
  start, with nothing said before. Now it's refused, and HMG-API also reads which libraries your
  own head unit's files need, so other software versions are covered. The same goes for
  `/system/vendor/lib`, where Android looks first. A patch made for the exact stock library still
  applies, with a warning, and a file a mod already changed on your unit stays and doesn't block
  other mods. `overrides.allow_critical` still allows one file, at your own risk. The catalogue's
  tools run the same check (off-car only; no catalogue mod we could check changes such a file).
  (#629)
