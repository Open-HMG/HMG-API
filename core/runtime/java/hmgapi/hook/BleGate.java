package hmgapi.hook;

import java.io.File;

/**
 * Owner testing switch gate for HMG-API's BLE support in {@code com.android.bluetooth}.
 *
 * Off by default ({@code settings/allow/ble} absent and {@code hmgapi.json} {@code "ble"}
 * not {@code true}): {@link BleHooks} stays completely inert in {@code com.android.bluetooth}
 * (no {@code @hmgapi-ble} socket, no BT state receiver, no symbol lookups, no HCI interposition),
 * while ordinary mod hooks, driving restrictions, and live state continue to run normally.
 */
final class BleGate {
    private BleGate() {}

    static final String PACKAGE = "com.android.bluetooth";

    static boolean isAllowed(File settingsDir, boolean hmgapiJsonBle) {
        return hmgapiJsonBle || (settingsDir != null && new File(settingsDir, "allow/ble").isFile());
    }
}
