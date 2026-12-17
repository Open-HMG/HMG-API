- **Installs check their files in batches.** Before anything changes, an install checks the
  md5 of every payload file and every hook map file, then the maps' copy on `/data` again. It
  ran `md5` once per file, about 2,500 times for the hook maps alone, which was most of an
  install's time in the off-car tests. It now gives `md5` 64 files at a time (Android 4.4's
  toolbox `md5` takes many). A batch whose answer isn't exactly the expected one is checked
  again a file at a time, so a damaged or missing file is still named as before. Off-car only:
  how much quicker an install is on a head unit isn't measured yet.
- **The SDK's plan test finds a mod's cars in one go.** `plan_cars` started the engine once per
  product of every map (459 of them) to ask whether the mod's `"system"` takes it, about 30 s of
  each plan test. `SystemCheck --products` answers all of them in one run (0.2 s), with the same
  cars as before (compared for seven kinds of `"system"`).
