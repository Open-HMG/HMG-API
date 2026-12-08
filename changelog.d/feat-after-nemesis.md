- **After NEMESIS is removed, HMG-API checks itself.** On a unit that had both, the first start
  after NEMESIS is gone (the owner's Wipe NEMESIS in NEMESIS Manager) runs `after-nemesis.sh`, after
  `hook-check.sh` has put the boot line back. It checks `app_process` (HMG-API's wrapper with a
  known stock binary behind it), the boot line in both boot scripts, HMG-API's `/system` files
  against its install record, and that the hooks are on. It names what NEMESIS left: a LivePatch
  script still at `app_process` is a problem; `/data/nemesis`, NEMESIS's boot lines (which do
  nothing without it) and SELinux now Enforcing are notes. HMG-API never removes or changes any of
  NEMESIS's files. The app shows a pill with the result; an all-clear can be hidden, and problems
  are checked again at every start until they're gone. Off-car tested only.
