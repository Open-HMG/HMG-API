HMG-API @VERSION@ - install over adb
===================================

Needs adb (Android platform-tools) on a computer, and the head unit on adb
(USB or Wi-Fi). Root comes from HMG-API itself, so the first install is with the
USB stick (hmgapi-@VERSION@.zip); after that, this updates and uninstalls.

  ./hmgapi-adb.sh install              install or update
  ./hmgapi-adb.sh uninstall [--purge]  everything back to stock (--purge: also HMG-API's data;
                                       add --keep-nothing if the log says the data was kept because
                                       a file may still be changed)
  ./hmgapi-adb.sh status               what's installed

Restart the head unit afterwards.
