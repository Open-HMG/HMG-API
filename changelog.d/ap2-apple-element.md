- **Wi-Fi ap2 mode on tcc897x units: Apple's element for wireless CarPlay.** The car's hotspot
  software on these units has no setting for the element iPhones look for, and the car's own
  settings keep it empty. In ap2 mode HMG-API now takes it from the car's own framework and adds
  it to the hotspot on `tether` through the Wi-Fi driver, once the hotspot is up. It comes off
  before any other hotspot starts there, so your own hotspot never carries it. If the driver
  can't take it, HMG-API says so and sends nothing of the car's to the driver. On tcc803x units
  nothing changes. New for maintainers:
  `hmgapid wifi ie add|del <interface>` (root and adb only; the element is never shown). Off-car
  only so far: needs a check on a tcc897x car with wireless CarPlay.
