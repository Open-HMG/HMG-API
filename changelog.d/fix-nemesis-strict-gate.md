- **No HMG-API install or update on a unit with NEMESIS, or with what an unfinished removal of
  it left.** The install already stopped on a new install with NEMESIS's binary, its app or its
  LivePatch script at `app_process`; it now stops on an update of an HMG-API that's already there
  too, so the two are never on a unit together. The owner wipes NEMESIS (which uninstalls HMG-API
  1.x with it), restarts, and installs HMG-API fresh. When HMG-API 1.x is on the unit, the message
  says to update it to 1.1.0 before the wipe: the wipe runs HMG-API's own uninstall, and before
  1.1.0 that could leave a unit that doesn't start (#397). It also stops, nothing changed, when a
  finished Wipe NEMESIS wouldn't have left something still there: `app_process.real`, or links
  from `/system` into `/data` (LivePatch's); the message names which, and the USB stick has its
  own toast for it. Not a stop, but a `warning:` line in `install.log`:
  HMG-API's files on `/system` with no install record (an install that stopped part-way; this
  install writes them again), `install-recovery.sh` lines that aren't HMG-API's (no stock build
  has the file), a `qb_runtime.sh` that isn't a stock version with HMG-API's block taken out
  (NEMESIS's boot hook named when it's that), and, checked last, `/data/nemesis` still there
  (nothing runs it without NEMESIS). Off-car tested only.
