- **The second hotspot's interface is named `tether`, for wireless CarPlay.** CarPlay's own code
  tells what kind of link it's on from the interface's name: `wlan0` and `tether` are Wi-Fi, any
  other name it takes for a wired link. On `wlan1`, an iPhone's wireless CarPlay could be treated
  as one, while Android Auto, which HMG-API already pointed at the hotspot, worked. Where the
  Wi-Fi driver won't make an interface named `tether`, the hotspot uses `wlan1` for that boot and
  the log says so. HMG-API's firewall rules and Android Auto's hotspot address follow whichever
  interface it is (`public/ap2.json` `"iface"`). Not yet tried with an iPhone on a car.
