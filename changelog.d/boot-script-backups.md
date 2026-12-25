- **Installing again after an uninstall and a firmware update takes new backups of the boot
  scripts** (#511). When both firmwares had the same `app_process`, HMG-API kept its backups of
  `install-recovery.sh` and `qb_runtime.sh` from the old one, so a later uninstall could leave
  `qb_runtime.sh` with a line end the new firmware doesn't have. The install now compares each
  backup with the file on the head unit. An old backup is kept beside the new one, with `.old-`
  in its name. Off-car only.
