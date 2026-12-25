- **Uninstalling after an Apply that was cut off puts the changed files back first** (#630). When
  the first Apply was cut off (the power went, for example), the uninstall didn't see that it had
  changed files: it removed HMG-API and left them changed, and with "Also delete my mods and
  settings" their stock copies were gone too. Now it rolls that Apply back first. If that fails, it
  stops with HMG-API still installed and says what to do. With Android down it still puts
  `app_process` back to stock and turns the hooks off. HMG-API's data is kept, with a warning,
  while a changed file or a stopped app still needs it. Off-car only.
- **The uninstall also removes half-written copies of HMG-API's own files** (#630) that a cut-off
  install left on `/system`. Nothing used them. Off-car only.
- **A damaged saved copy no longer leaves a file changed when HMG-API's stock backup is good**
  (#630). Rolling back a cut-off Apply uses that backup when it has the same bytes. If no good copy
  is left, HMG-API names the file instead of saying that nothing had changed. Off-car only.
- **Apps that a cut-off Apply had stopped start again at the next start** (#630). The boot step
  that does it was refused by `hmgapid`, so they stayed off until the next Apply or uninstall.
  The uninstall doesn't leave them off either. Off-car only.
