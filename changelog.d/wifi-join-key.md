- **Home Wi-Fi no longer saves a network with a password as open.** Adding a network with no key
  saved it as an open network, so if the key didn't arrive (an empty field, or a key lost on its
  way in) the car never joined it and only kept searching. Now a network that home Wi-Fi last saw
  with a password (by its strongest signal, as the app shows it), or one already saved with a key,
  needs its key and says so; a network it saw open still saves open, and forgetting a saved one
  first still allows an open one. WEP and company sign-in (WPA Enterprise) networks, which home
  Wi-Fi can't join, are refused with a message. The first network ever added, before home Wi-Fi
  has seen any, is taken as given. For adding networks over adb, `HMGAPI_WIFI_PSK_FILE` can name a
  file holding the key on its first line: it's taken as it is (a Windows line ending dropped),
  where a key in a command line is read again by a shell and a `$` in it is lost; an empty key
  file is refused. Off-car only.
