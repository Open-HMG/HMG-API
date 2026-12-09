- **New hook points for active foreground mode, MICOM audio mode, and camera views:**
  `framework.mode_manager` (`.new`, `.current_mode`), `framework.mode_iface` (`_stub`,
  `.as_interface`, `.current_mode`), `framework.micom_audio` (`.new`, `.mode`), and
  `framework.pgs_service` `.reverse_status`, `.driving_rear_view_on`, and `.front_view_on`
  in `automotive.odex`. Verified on US Ioniq 5 (`260507` and `260903`); listed as missing
  on the remaining maps until checked against stock files (#293).
