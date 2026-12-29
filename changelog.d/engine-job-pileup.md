- **HMG-API's own background work no longer slows the head unit for minutes.** After a mod with
  native patches for the car's Android Auto library (EV routing) was installed, HMG-API searched
  that library for minutes on one full core, and every change made meanwhile (a mod turned on, a
  setting saved) left another copy of the engine waiting behind it: about 15 were seen on an
  Ioniq 5, 35 MB each. The search now does about a sixth of the work when the mod's patches fit
  the car's library (when they don't, it can still take minutes), runs at the lowest priority and
  no longer holds up anything else, and what it found waits up to an hour for a long apply instead
  of being lost; and changes are passed on to running apps by one process at a time, any number of
  them together, with nothing lost when one fails, hangs or the unit restarts in it. Off-car
  checked only.
- **Changes made soon after the head unit started no longer wait for minutes.** After each change
  HMG-API tells the running apps, and it waited until Android had delivered that, behind
  everything Android sends at a start. Until then the next change, such as switching home Wi-Fi off, or
  an apply had to wait: over six minutes on a busy emulated head unit. It no longer waits for it:
  half a second there.
