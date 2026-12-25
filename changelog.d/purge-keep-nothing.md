- **`--purge --keep-nothing` deletes HMG-API's data when `--purge` alone won't.** After an Apply
  that was cut off and whose record is damaged, the uninstall keeps `/data/hmgapi`, because a
  system file may still be changed. Nothing cleared that but installing the firmware again. The
  uninstall's warning now names this way out. Off-car only.
