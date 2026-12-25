- **Told when ADB over the network still blocks wireless CarPlay and Android Auto.** The car's
  ADB TCP switch gives the internal `eth0` an address in the hotspot's range, and phones then
  get none. Turning the switch off doesn't take that address away, but HMG-API only looked at
  the switch, so the plan and `engine status` said nothing (#453). They now look at the address
  itself, and say that a restart clears it. HMG-API doesn't remove it: someone may be using adb
  over it. Off-car only.
