package hmgapi.hook;

import java.io.File;

/**
 * Owner testing switch gate for HMG-API's BLE support in {@code com.android.bluetooth}.
 *
 * Off by default ({@code settings/allow/ble} absent and {@code hmgapi.json} {@code "ble"}
 * not {@code true}): {@link #shouldEnterProcess} returns {@code false} for
 * {@code com.android.bluetooth}, leaving the car's Bluetooth process completely untouched
 * (no {@code @hmgapi-ble} socket, no receivers, no symbol lookups, no HCI interposition).
 */
final class BleGate {
    private BleGate() {}

    static final String PACKAGE = "com.android.bluetooth";

    static boolean isAllowed(File settingsDir, boolean hmgapiJsonBle) {
        return hmgapiJsonBle || (settingsDir != null && new File(settingsDir, "allow/ble").isFile());
    }

    static boolean shouldEnterProcess(String packageName, boolean bleAllowed) {
        return !PACKAGE.equals(packageName) || bleAllowed;
    }
}
