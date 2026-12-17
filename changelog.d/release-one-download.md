- **One download: `hmgapi-<version>.zip`, for installing and updating.** The USB stick (the
  route that needs nothing on the head unit first) is now named for the release alone. Plugged
  into a unit with an older HMG-API it updates it, and its `HMGAPI/updates/` holds the signed
  update, so the app's Check the USB stick (and a 1.1.0 unit's Check USB updates) finds it there
  too. A release also has `hmgapi-<version>-update.zip`, the same update on its own, which the
  app's home Wi-Fi update downloads by itself, plus the mod SDK and `SHA256SUMS`.
- **Releases no longer carry mods.** Get mods installs them from the catalogue; without home
  Wi-Fi in reach, put a mod's own release zip in `HMGAPI/updates/`. Each release is still
  checked against every catalogue mod first. `tools/release-mods.txt` is gone.
- **The Engineering Mode (`-usb.zip`) and adb (`-adb.zip`) downloads are no longer in a
  release.** They still build (`tools/mkinstallers.sh`) for maintainers and testers. Uninstall
  is the app's Settings → Uninstall, or over adb:
  `adb shell "hmgapid sh 'sh /data/hmgapi/uninstall.sh'"`.
