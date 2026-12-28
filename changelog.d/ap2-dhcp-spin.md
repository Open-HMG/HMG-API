- **The second hotspot no longer keeps a CPU core busy.** With the projection hotspot running
  beside home Wi-Fi, its address server (dnsmasq) used a whole core from the moment the car
  started, which may add to stuttering screens. Seen on a US Ioniq 5 (260903). The fix is off-car
  only: checked on an emulated head unit with 260903's own programs.
