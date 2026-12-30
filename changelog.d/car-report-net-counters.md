- **Car Reports show more of the network.** They now include the `nat` and `mangle` firewall
  counters (only `filter`'s before), the network summary says how many packets HMG-API's own
  rules dropped or refused (per table and chain), and the end of the Wi-Fi keeper's log goes
  in, without network names or IP addresses, scrubbed as in the problem log. Beta 1's rule
  that cut the car's own mobile data while home Wi-Fi was on (#702) was in `mangle`, where a
  report couldn't show it. Off-car only.
