- **HMG-API says when the USB port is left in computer mode.** adb over USB sets the port
  (`persist.sys.usb.config`) to `adb` instead of the car's own `host,adb`, and the car then reads
  no USB stick and no phone: no HMG-API stick, no wired CarPlay or Android Auto. With the ADB mod
  on that's the owner's choice, but left behind by anything else, nothing said so. `engine plan`
  and `engine status` now warn, and the app's header says **USB port in computer mode**, with
  a **Set it back** button behind it (`hmgapid engine usb-port reset`), offered only when the head
  unit's own `/default.prop` says `host,adb`. The Car Report has the setting. The install page
  and the sticks' READMEs say to turn ADB over USB off before Wipe NEMESIS. Off-car tested only.
