- **Hook point `iap2.Iap2Service.stopRouteUpdateByName`.** The stop that goes with
  `startRouteUpdateByName`: the iPhone stops sending route guidance updates for a component.
  Mapped on every build with stock files (EV6 Korea 260902 has none yet). `startRouteUpdate`
  now says it's never called on any build checked: route updates always start by name, so mods
  should hook `startRouteUpdateByName`. Off-car only.
