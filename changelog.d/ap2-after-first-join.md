- **You choose when the second hotspot starts.** It still starts right away, and nothing changes if
  you touch nothing. New in Settings > Wi-Fi: **Start it after home Wi-Fi first connects**. The
  second hotspot then waits until home Wi-Fi has connected once and starts with the restart after
  that, so setting up home Wi-Fi has the car's Wi-Fi to itself. Until then, wireless CarPlay and
  Android Auto use the car's own hotspot and are off while home Wi-Fi is on. It takes effect with a
  restart, and changes nothing where the second hotspot or home Wi-Fi has already been in use.
  Also `hmgapid allow ap2_after_wifi on`. Off-car only.
- **HMG-API says when the second hotspot only needs a restart**, with a **Restart now** button in
  Settings > Wi-Fi: where home Wi-Fi was only just switched on, say, and the second hotspot can't
  start before the next restart. Turning the second hotspot on in that boot says so too, and your own hotspot
  still works from the car's settings meanwhile. `hmgapid ap2 waiting` gives the answer, and the problem log
  has it. Off-car only.
