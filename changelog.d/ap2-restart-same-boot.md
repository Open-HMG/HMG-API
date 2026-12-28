- **The second hotspot comes back after a stop.** With the second hotspot on, stopping it and
  starting it again in the same boot (switching to your own hotspot and back) failed twice and
  then fell back to the car's own hotspot until the next restart. The Wi-Fi driver refused to
  switch its flow control off a second time. It now stays off for the rest of the boot, and is
  put back only when the car's own hotspot takes over. Seen to work on a US EV6.
