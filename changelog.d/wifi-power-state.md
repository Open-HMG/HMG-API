- **Wi-Fi base state: available, the radio off until something asks (#528).** The base state
  promised "Wi-Fi powered", but no feature file powers the radio: at each start the car's own
  Wi-Fi service only checks the chip (the driver loads for about a second, then unloads), and
  starts the projection hotspot only when a wireless CarPlay or Android Auto feature is on. So
  with no wireless mod every car ends its start the same way, the client and the hotspot off,
  until the owner, home Wi-Fi or a mod turns one on; HMG-API doesn't switch the radio on itself.
  The app's switch is now "Make the car's Wi-Fi available", and the plan, the mod reference and
  the install page say what it does. The base state now also needs the car's Wi-Fi module
  feature (`com.hkmc.software.wifi.module`), as the car's Wi-Fi service and the Wi-Fi check do;
  a unit without it is left as it is. Off-car only.
- **Home Wi-Fi puts the hotspot back as it was.** When the car came back on after home Wi-Fi,
  the keeper started the projection hotspot even if it had been off before; now it stays off
  then, unless a mod asks for the projection hotspot. Off-car only.
- **A mod asking only for the projection hotspot isn't refused.** A mod with
  `"wifi": {"projection": true}` that needs Wi-Fi (`hmgapi.wifi`) was refused on a car whose
  chip hasn't been seen yet when the base state was off, although asking for the projection
  hotspot turns the hotspot feature on as `"hotspot": true` does. Off-car only.
