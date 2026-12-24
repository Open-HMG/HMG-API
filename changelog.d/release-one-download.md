- **One download: `hmgapi-<version>.zip`, for installing and updating.** The USB stick (the
  route that needs nothing on the head unit first) is now named for the release alone.
  Plugged into a unit with an older HMG-API it updates it, and its `HMGAPI/updates/` holds
  the signed update, so the app's Check the USB stick (and a 1.1.0 unit's Check USB updates)
  finds it there too. It doesn't install an older release over a newer one (a stick left in
  after the app updated over Wi-Fi): it says the installed release is newer, that its own
  stick repairs it, and changes nothing. Going back is the uninstall stick, then the older
  stick. A release also has
  `hmgapi-<version>-update.zip`, the same update on its own, which the app's home Wi-Fi
  update downloads by itself, plus the mod SDK and `SHA256SUMS`.
- **Releases no longer carry mods.** Get mods installs them from the catalogue; without home
  Wi-Fi in reach, put a mod's own release zip in `HMGAPI/updates/`. Each release is still
  checked against every catalogue mod first. `tools/release-mods.txt` is gone.
- **The adb (`-adb.zip`) download is no longer in a release, and the Engineering Mode one
  (`-usb.zip`) is no longer listed.** The Engineering Mode stick stays attached for a car
  that doesn't read the USB stick (it isn't confirmed on every car yet, #468): the install
  page points to it when the stick's ready file never appears. Both still build
  (`tools/mkinstallers.sh`) for maintainers and testers. Uninstall is the app's Settings →
  Uninstall, over adb (`adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"`), or the new
  uninstall stick.
- **An uninstall stick: `hmgapi-<version>-uninstall.zip`.** For an owner whose app won't
  open and who has no adb: the same route as the install stick (stick in, restart, stick
  out, restart), with HMG-API's uninstaller in place of the install. It uses the head unit's
  own uninstaller, or its own when that's missing or from an older release, keeps HMG-API's
  data, and never says to restart a head unit that wouldn't start again. With NEMESIS
  installed it changes nothing and says what to do first, as the install stick does. The app's messages
  that named the Engineering Mode stick's `UNINSTALL` file now name this one. The stick's
  `HMGAPI/updates/` update is now `hmgapi-<version>-update.zip`, the name the release gives
  it, so it isn't mixed up with the stick itself. Off-car tested only.
