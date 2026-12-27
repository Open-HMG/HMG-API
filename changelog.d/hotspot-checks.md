- **Told when ADB over the network still blocks wireless CarPlay and Android Auto.** The car's
  ADB TCP switch gives the internal `eth0` an address in the hotspot's range, and phones then
  get none. Turning the switch off doesn't take that address away, but HMG-API only looked at
  the switch, so the plan and `engine status` said nothing (#453). They now look at the address
  itself, and say that a restart clears it. HMG-API doesn't remove it: someone may be using adb
  over it. Off-car only.
- **A projection hotspot that's on in name only is started again.** Android can say the hotspot
  for wireless CarPlay and Android Auto is on while the program that runs it (`hostapd`) isn't
  there, so the phone finds no network (#386: a USB Wi-Fi adapter plugged in after the start).
  HMG-API left it alone; it now turns it off and on, once, at the start and when a mod attaches a
  phone. If the adapter comes later, it looks again then. Never while a phone is using it, never the owner's own hotspot, never while home Wi-Fi
  has the radio. Off-car only.
