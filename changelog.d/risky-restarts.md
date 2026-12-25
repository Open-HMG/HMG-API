- **A mod's setting can't restart Android while driving.** A setting or property a mod changes
  can name services to restart and a second property to set, and both ran without the P check:
  one naming the zygote, or `sys.powerctl`, restarted Android or the head unit in any gear.
  Those are now refused, with the reason, and an apply that restarts any other service than
  adb's starts only in P, as one that changes system files does. No mod in the catalogue does
  either; the ADB mod's switches work as before, in any gear. Off-car tested only.
