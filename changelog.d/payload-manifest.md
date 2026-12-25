- **A stick copied badly can't put a damaged start file on the head unit.** The installer
  checks its files against a list, `MANIFEST`, but took an empty, missing or cut-short list as
  "all good". With `app_process` damaged as well, it then wrote that over the file that starts
  Android, and a restart would have left the screen dark. Now a list like that stops the
  install with nothing changed, and the list must name every file the installer uses. The
  replacement for `app_process` must also be HMG-API's own and in one piece, checked at the
  start and again right before it goes in. Copy the stick's files again if you see it.
  Off-car only (#624).
