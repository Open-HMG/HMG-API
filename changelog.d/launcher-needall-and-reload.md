- **Live home-screen tile reload (`ModContext.reloadLauncher()`) and `launcher.menu_list.new`:**
  Turning a tile-bearing mod on or off (or calling `ModContext.reloadLauncher()` from a hook in
  `com.android.launcher3`) notifies `all_menu` observers, resets `savedSynced`, and coalesces a
  non-killing `Activity.recreate()` on the `CATEGORY_HOME` `Launcher` activity the next time it
  starts (`onActivityStarted`), avoiding both mid-interaction flashes on the home screen and
  Android 4.4's stopped-activity `recreate()` resume bug. Also adds constructor hook point
  `launcher.menu_list.new` (verified on US Ioniq 5 `260507` and `260903`; listed as missing on
  the remaining maps until checked against stock files) (#304).
