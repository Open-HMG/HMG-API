- **Car Reports show more of the network.** They now include the `nat` and `mangle` firewall
  counters (only `filter`'s before), the network summary says how many packets HMG-API's own
  rules dropped or refused (per table and chain, and which tables couldn't be read), and the
  end of the Wi-Fi keeper's log goes in, without network names, IP addresses, dates or clock
  times. Beta 1's rule that cut the car's own mobile data while home Wi-Fi was on (#702) was
  in `mangle`: a report showed the rule, but not how many packets it dropped. Off-car only.
