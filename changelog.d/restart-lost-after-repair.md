- **The app stops saying "Don't restart" once a repair has fixed it.** When HMG-API had refused a
  restart because Android wouldn't start again, the app kept its "Don't restart: ask for help
  first" notice until the next start, even after a reinstall or an uninstall put back a stock
  `app_process` and asked for a restart. Any install or uninstall that leaves a zygote to start
  now clears the notice, and "Restart needed" comes back until the head unit restarts. Off-car
  tested only.
