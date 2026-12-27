- **`--purge --keep-nothing` deletes HMG-API's data when `--purge` alone won't.** After an Apply
  that was cut off and whose record is damaged, the uninstall keeps `/data/hmgapi`, because a
  system file may still be changed. Nothing cleared that but installing the firmware again. The
  uninstall's warning now names this way out. Off-car only.
- **Uninstalling again to delete the data works once HMG-API is gone.** After an uninstall that
  kept the data, a second one (from the stick, with `UNINSTALL-PURGE`) stopped with "engine restore
  didn't put every file back", though everything already was. Off-car only.
