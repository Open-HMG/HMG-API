- **EV6 India 260430 and Korea's 261103 build mapped from their stock files.** The EV6 India
  map now has 631 of the 632 hook points in 24 apps, where it had 458 from HMG-API's own
  mapper. New: the Korean 261103 build (Tucson, Palisade, Staria, Casper, Venue, Avante N,
  Kona N, Porter II EV), 630 points. That build starts iPhone route updates only by
  component name (`iap2.Iap2Service.startRouteUpdateByName`, mapped), as the 260907 builds
  do; `startRouteUpdate`, by id, is gone from it. Off-car only.
