- **No apply and no restart while HMG-API is being installed, updated or uninstalled.** An apply
  started in the middle of an uninstall could change files after they had gone back to stock, and
  leave them changed with their stock copies gone. A restart in the middle of an install (the one
  HMG-API owes after rolling back a cut-off apply, or Restart unit) could cut it off half done.
  Apply and `hmgapid reboot` now refuse with exit 77 until it has finished, and the app says so;
  HMG-API's own waiting restart, and the DSP USB stick's, wait for it. An install that was killed
  holds nothing up. A copy that fails on a full `/system` no longer leaves its half-written file
  there. Off-car tested only.
