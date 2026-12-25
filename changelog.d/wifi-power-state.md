- **Wi-Fi base state: available; HMG-API doesn't switch the radio on (#528).** The base state
  promised "Wi-Fi powered", but no feature file powers the radio. On most builds the car's
  Wi-Fi service only checks the chip at each start (the driver loads for about a second, then
  unloads), and the client and hotspot stay off; it starts the projection hotspot only when a
  wireless CarPlay or Android Auto feature is on. The older generic Hyundai and Kia software
  skips that check, and turns the car's Wi-Fi client back on if it was still on before a
  restart. Either way the owner, home Wi-Fi or a mod turns the radio on, not the base state.
  The app's switch is now "Make the car's Wi-Fi available", and the plan, the mod reference and
  the install page say what it does. The base state now also needs the car's Wi-Fi module
  feature (`com.hkmc.software.wifi.module`, in its own file or any other permissions file), as
  the car's Wi-Fi service and the Wi-Fi check do; a unit without it is left as it is. Off-car only.
- **Home Wi-Fi puts the hotspot back as it was.** When the car came back on after home Wi-Fi,
  the keeper started the projection hotspot even if it had been off before; now it stays off
  then, but only when it was surely off and nothing wants it: no mod asks for the projection
  hotspot and the car has no wireless CarPlay or Android Auto feature on. A hotspot that didn't
  come back is tried again at the next switch, and a failed reading counts as on. Off-car only.
- **A mod asking only for the projection hotspot isn't refused.** A mod with
  `"wifi": {"projection": true}` that needs Wi-Fi (`hmgapi.wifi`) was refused on a car whose
  chip hasn't been seen yet when the base state was off, although asking for the projection
  hotspot turns the hotspot feature on as `"hotspot": true` does. The catalogue and the Mods tab
  now count it the same way. Off-car only.
