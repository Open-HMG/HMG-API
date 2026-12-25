- **After a factory reset, HMG-API can be uninstalled, and no longer calls changed files stock**
  (#625). A factory reset deletes HMG-API's stock copies and its list of changed system files,
  while HMG-API and the changes stay on `/system`. The uninstall stick now works then: the stock
  `app_process` comes from the copy on `/system`, checked against the known builds as before.
  HMG-API's own two Wi-Fi feature files are recognised by their content and removed. Files that
  can't be told from stock ones stay as they are: the install, `engine status` and the uninstall
  say so, name `featurexml.cfg` when it has lines commented out, and say that installing the head
  unit's own firmware again puts every file back. A mod refused over its own
  leftovers says that too. If neither stock copy of `app_process` is left (an install or uninstall
  was cut off before the reset), the uninstall names the way out: install HMG-API again, then
  uninstall it. Off-car only.
- **Two mods that ask for the same feature no longer block every Apply when its file was already
  there** (#625). The same file from two mods, or from a mod and HMG-API, is shared whatever was
  on the head unit before. Off-car only.
