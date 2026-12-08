- **"Wipe NEMESIS" keeps HMG-API and its mods.** A wipe runs every NEMESIS package's
  uninstall hook, and HMG-API's ran HMG-API's uninstall and each mod's removed the mod. The
  hooks now only drop the NEMESIS listing during a wipe (NEMESIS 1.17 marks its hooks with
  `NEMESIS_JOB=wipe`; the wipe's command line says so too). HMG-API's NEMESIS sync now puts
  its current hooks in every listed package, so packages listed by an older HMG-API get them.
  A wipe also deletes `install-recovery.sh`, where HMG-API's boot steps start: the zygote
  wrapper now runs `hmgapid boot` (the daemon, and the boot steps once per boot) instead of
  `hmgapid daemon`, so they still run, and they put HMG-API's line back.
