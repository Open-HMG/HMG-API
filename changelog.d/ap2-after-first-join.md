- **The second hotspot waits for your first home Wi-Fi connection.** On head units where it's on by
  default, it now comes on by itself with the restart after HMG-API first connects to your home
  Wi-Fi, so setting Wi-Fi up has one thing on the radio. Until then, wireless CarPlay and Android
  Auto use the car's own hotspot, and are off while home Wi-Fi is on. Without home Wi-Fi, turn it on
  yourself: your own on or off doesn't wait for the connection. If home Wi-Fi was only just switched
  on, turning the second hotspot on also needs a restart, and `hmgapid ap2 status` now says so. A
  head unit that already used it, or already connected to home Wi-Fi, keeps it. `hmgapid ap2
  waiting` says what it waits for. Off-car only.
