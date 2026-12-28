- **Updating from 1.1.0: no false warning about `qb_runtime.sh`, and the uninstall puts it back
  exactly.** HMG-API 1.1.0 and older wrote the lines of this boot script back with the shell's
  `echo`, which on the head unit turns the text `\x1b` (a terminal colour code) into the byte it
  stands for. So after an update from 1.1.0 the install warned that the file "isn't a stock
  version HMG-API knows… other lines in it run at every start", although nothing else had
  touched it, and the uninstall took HMG-API's lines out but left those bytes changed. Both now
  recognise that rewrite of a stock copy: no warning, and the uninstall puts the stock bytes
  back. A file with any other change still gets the warning and is left as it is. Seen on an
  emulated head unit; not yet on a car.
