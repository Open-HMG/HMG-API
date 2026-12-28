- **Bluetooth Low Energy scanner and GATT central** (`"ble": {"central": true}` in
  `mod.json`, `hmgapi.client.Ble` in `hmgapi-client.jar`): scan for BLE peripherals,
  connect (up to four at once, shared across mods), negotiate ATT MTU and read, write or
  subscribe to 16-bit and 128-bit GATT characteristics without root, alongside Classic
  Bluetooth phone calls and audio. Behind an owner testing switch that is off by default
  (**Settings > Vehicle > Bluetooth LE (testing)**, `settings/allow/ble`, or `"ble": true`
  in `hmgapi.json`): while off, no BLE code runs in `com.android.bluetooth`, BLE mods still
  install and run, `Ble.connect()` answers that BLE is off by owner setting, and the plan
  and Car Report warn without blocking; while on, `@hmgapi-ble` listens so the Car Report
  can also record which Bluetooth controller answered (#173). See "Bluetooth Low Energy" in
  `docs/mod-reference.md`.
