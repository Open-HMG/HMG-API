package hmgapi.hook;

import android.content.Context;
import android.net.LocalServerSocket;

import java.io.File;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Off-car test verifying the owner's BLE testing switch ({@code settings/allow/ble} or
 * {@code hmgapi.json} {@code "ble": true}, off by default) end-to-end through
 * {@link HmgApi#appLoaded}, {@link Live#start}, {@link Live#sync}, and {@link BleHooks}:
 *   1. When off at boot, {@code HmgApi.appLoaded} still runs {@code Mods.appLoaded},
 *      {@code Driving.appLoaded}, and {@code Live.start} in {@code com.android.bluetooth}
 *      (matching {@code release/2.0}), while gating {@code BleHooks} completely (zero
 *      {@code @hmgapi-ble} sockets, BT state receivers, {@code BleCentral} instances, or
 *      native Bluedroid calls — even if {@code state.json} flips {@code "ble": true} before
 *      a restart).
 *   2. When on at boot, {@code HmgApi.appLoaded} + {@code Live.start} open {@code @hmgapi-ble}
 *      even before a BLE mod is enabled (so Car Reports can query {@code CONTROLLER}), while
 *      leaving native Bluedroid HCI interposition unattached until the first session opens.
 *   3. Toggling {@code "ble"} off and back on again live via {@code state.json} /
 *      {@code Live.sync} cleanly stops and restarts {@code @hmgapi-ble} without a restart.
 */
public final class BleSwitchTest {
    private static int fail = 0;

    private static void check(String name, Object want, Object got) {
        if (want == null ? got == null : want.equals(got)) {
            System.out.println("ok    " + name);
        } else {
            System.out.println("FAIL  " + name + " (want: " + want + ", got: " + got + ")");
            fail = 1;
        }
    }

    private static void writeState(File stateFile, long serial, boolean ble) throws Exception {
        String json = "{\"serial\":" + serial + ",\"ble\":" + ble
                + ",\"mods\":{\"batt\":{\"enabled\":true,\"ble\":true,\"apps\":[\"dev.example.batt\"]}}}\n";
        java.io.FileOutputStream out = new java.io.FileOutputStream(stateFile);
        try {
            out.write(json.getBytes("UTF-8"));
        } finally {
            out.close();
        }
    }

    public static void main(String[] args) throws Exception {
        File settingsDir = new File(args[0]);
        settingsDir.mkdirs();
        File stateFile = new File(settingsDir, "state.json");
        Live.STATE = stateFile;

        Context btCtx = new Context();
        LoadedApp btApp = new LoadedApp("com.android.bluetooth", "com.android.bluetooth",
                BleSwitchTest.class.getClassLoader(), btCtx);

        // 1. Default state: settings/allow/ble absent and hmgapi.json "ble" not set
        BleHooks.resetForTest();
        resetCounters(btCtx);
        Mods.testBleAllowed = false;
        Live.serial = -1;
        writeState(stateFile, 1001L, false);

        check("switch-off: BleGate.isAllowed is false by default",
                Boolean.FALSE, Boolean.valueOf(BleGate.isAllowed(settingsDir, false)));

        HmgApi.appLoaded(btApp);
        check("switch-off: HmgApi.appLoaded still calls Mods.appLoaded in com.android.bluetooth",
                Integer.valueOf(1), Integer.valueOf(Mods.appLoadedCalls));
        check("switch-off: HmgApi.appLoaded still calls Driving.appLoaded in com.android.bluetooth",
                Integer.valueOf(1), Integer.valueOf(Driving.appLoadedCalls));
        check("switch-off: HmgApi.appLoaded still starts Live receiver in com.android.bluetooth",
                Integer.valueOf(1), Integer.valueOf(btCtx.registeredReceivers));
        check("switch-off: zero @hmgapi-ble LocalServerSocket binds",
                Integer.valueOf(0), Integer.valueOf(LocalServerSocket.bindCalls));
        check("switch-off: zero BleHooks BT state receivers",
                Boolean.FALSE, Boolean.valueOf(BleHooks.hasReceiver()));
        check("switch-off: zero BleCentral instances created",
                Boolean.FALSE, Boolean.valueOf(BleHooks.hasCentral()));
        check("switch-off: zero Bridge.bleInitNative / HCI interposition calls",
                Integer.valueOf(0), Integer.valueOf(Bridge.bleInitCalls + Bridge.bleStateCalls + Bridge.bleStatCalls));

        // Even if state.json is published with "ble": true before the unit restarts,
        // a Bluetooth process booted with bleAllowed=false stays inert until restart.
        writeState(stateFile, 1002L, true);
        Live.sync();
        check("switch-off-boot: live publish before restart keeps @hmgapi-ble off",
                Boolean.FALSE, Boolean.valueOf(BleHooks.isServerRunning()));

        // 2. Owner turns on settings/allow/ble (or hmgapi.json "ble": true) and restarts
        File allowDir = new File(settingsDir, "allow");
        allowDir.mkdirs();
        File allowBle = new File(allowDir, "ble");
        allowBle.createNewFile();
        check("switch-on: settings/allow/ble enables BleGate",
                Boolean.TRUE, Boolean.valueOf(BleGate.isAllowed(settingsDir, false)));
        allowBle.delete();
        check("switch-on: hmgapi.json \"ble\": true also enables BleGate",
                Boolean.TRUE, Boolean.valueOf(BleGate.isAllowed(settingsDir, true)));

        BleHooks.resetForTest();
        resetCounters(btCtx);
        Mods.testBleAllowed = true;
        Live.serial = -1;
        // Empty mods map: @hmgapi-ble still binds so Car Report CONTROLLER queries work
        java.io.FileOutputStream emptyModsOut = new java.io.FileOutputStream(stateFile);
        emptyModsOut.write("{\"serial\":2001,\"ble\":true,\"mods\":{}}\n".getBytes("UTF-8"));
        emptyModsOut.close();

        HmgApi.appLoaded(btApp);
        check("switch-on: @hmgapi-ble LocalServerSocket bound via HmgApi.appLoaded -> Live.start",
                Integer.valueOf(1), Integer.valueOf(LocalServerSocket.bindCalls));
        check("switch-on: Live + BT state BroadcastReceivers both registered",
                Integer.valueOf(2), Integer.valueOf(btCtx.registeredReceivers));
        check("switch-on: server running even with no BLE mod enabled (for CONTROLLER)",
                Boolean.TRUE, Boolean.valueOf(BleHooks.isServerRunning()));
        check("switch-on: native Bluedroid HCI hook still unattached while idle",
                Integer.valueOf(0), Integer.valueOf(Bridge.bleInitCalls));

        // 3. Live toggle off -> on -> off via state.json + Live.sync without restarting
        writeState(stateFile, 2002L, false);
        Live.sync();
        for (int i = 0; i < 40 && Bridge.bleShutdownCalls == 0; i++) Thread.sleep(10);
        check("live-off: @hmgapi-ble server stopped and listening fd shut down",
                Boolean.FALSE, Boolean.valueOf(BleHooks.isServerRunning()));
        check("live-off: BT state BroadcastReceiver unregistered",
                Integer.valueOf(1), Integer.valueOf(btCtx.unregisteredReceivers));
        check("live-off: BleCentral cleared", Boolean.FALSE, Boolean.valueOf(BleHooks.hasCentral()));

        writeState(stateFile, 2003L, true);
        Live.sync();
        check("live-on-again: @hmgapi-ble rebinds cleanly after live off->on",
                Integer.valueOf(2), Integer.valueOf(LocalServerSocket.bindCalls));
        check("live-on-again: server running and BT state receiver re-registered",
                Boolean.TRUE, Boolean.valueOf(BleHooks.isServerRunning() && BleHooks.hasReceiver()));

        writeState(stateFile, 2004L, false);
        Live.sync();
        check("live-off-again: second off stops re-bound @hmgapi-ble server",
                Boolean.FALSE, Boolean.valueOf(BleHooks.isServerRunning()));

        BleHooks.resetForTest();
        System.exit(fail);
    }

    private static void resetCounters(Context ctx) {
        LocalServerSocket.bindCalls = 0;
        ctx.registeredReceivers = 0;
        ctx.unregisteredReceivers = 0;
        Mods.appLoadedCalls = 0;
        Driving.appLoadedCalls = 0;
        Bridge.bleInitCalls = 0;
        Bridge.bleStateCalls = 0;
        Bridge.bleStatCalls = 0;
        Bridge.bleShutdownCalls = 0;
    }
}
