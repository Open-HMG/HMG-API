- **A file damaged while it's being installed can't get onto the head unit.** The installer checks
  its files against its list, `MANIFEST`, before it changes anything. But when it then copied each
  one to `/system`, it compared the copy only with the file as it was at that moment, so a stick
  that went bad in between could still put a damaged file in, the one that starts Android included.
  Each copy is now compared with the list. If it doesn't match, the install stops and that
  file on the head unit stays as it was. The list is read once, so the copies go by the same list
  that was checked. Off-car only.
