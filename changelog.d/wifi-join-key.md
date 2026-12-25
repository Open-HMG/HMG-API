- **Home Wi-Fi no longer saves a network with a password as open.** Adding a network with no key
  saved it as an open network, so if the key didn't arrive (an empty field, or a key lost on its
  way in) the car never joined it and only kept searching. Now a network that home Wi-Fi last saw
  with a password (WPA, WEP or SAE) needs its key, and says so; a network it saw open still saves
  open. For adding networks over adb, `HMGAPI_WIFI_PSK_FILE` can name a file holding the key: it's
  taken as it is, where a key in a command line is read again by a shell and a `$` in it is lost.
  Off-car only.
