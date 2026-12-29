- **Apps can read a mod's file in a folder of its own on `/system`.** When a mod added a file in
  a folder the head unit doesn't have (`/system/etc/<mod>/...`), HMG-API made that folder for root
  only, so no app could open the file. New folders are now open to every app, like the stock ones
  beside them, before the file goes in, and they go away with the last file in them: when the mod
  is removed, on uninstall, and when a change is undone (before, the empty folder stayed). A folder
  an earlier version left closed is listed as a change and opened by the next apply, also when the
  mod is only put back now. A folder an earlier version left is only opened, never removed, because
  it can't be told from an empty stock one: it stays, empty, also after an uninstall, which gives it
  back the mode, owner and label it was found with. Seen on a US Ioniq 5; the fix is tested off-car
  only.
