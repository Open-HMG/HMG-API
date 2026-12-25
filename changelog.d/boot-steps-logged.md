- **Apps left stopped after a cut-off apply get a second try, and a failure is said.** At start,
  starting GPM, DiPO, iAP2 or navigation again (stopped while their files changed) is tried once
  more a minute later; failing again, HMG-API's log says which apps stay off, the Car Report lists
  it, and the next start tries again. A failed recover, mods' binds, native sites or local map
  check at start now also leave a line in HMG-API's log, not only in their own files. Off-car only.
