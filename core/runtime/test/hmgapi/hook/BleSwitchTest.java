package hmgapi.hook;

import android.content.Context;
import android.net.LocalServerSocket;

import java.io.File;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Off-car test verifying that when the owner's BLE testing switch is off (the default),
 * HMG-API does not touch {@code com.android.bluetooth} at all — even when an enabled mod
 * declares {@code "ble": {"central": true}} — and starts {@code @hmgapi-ble} only when
 * {@code settings/allow/ble} or {@code hmgapi.json} {@code "ble": true} is set.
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

    public static void main(String[] args) throws Exception {
        File settingsDir = new File(args[0]);
        settingsDir.mkdirs();

        Map<String, Object> modsWithBle = new LinkedHashMap<String, Object>();
        Map<String, Object> batt = new LinkedHashMap<String, Object>();
        batt.put("enabled", Boolean.TRUE);
        batt.put("ble", Boolean.TRUE);
        batt.put("apps", Collections.singletonList("dev.example.batt"));
        modsWithBle.put("batt", batt);

        Context btCtx = new Context();
        LoadedApp btApp = new LoadedApp("com.android.bluetooth", "com.android.bluetooth",
                BleSwitchTest.class.getClassLoader(), btCtx);

        // 1. Default state: settings/allow/ble absent and hmgapi.json "ble" not set
        BleHooks.resetForTest();
        resetCounters(btCtx);
        check("switch-off: BleGate.isAllowed is false by default",
                Boolean.FALSE, Boolean.valueOf(BleGate.isAllowed(settingsDir, false)));
        check("switch-off: HmgApi.appLoaded skips com.android.bluetooth completely",
                Boolean.FALSE, Boolean.valueOf(BleGate.shouldEnterProcess("com.android.bluetooth", false)));
        check("switch-off: other app processes still enter HmgApi.appLoaded",
                Boolean.TRUE, Boolean.valueOf(BleGate.shouldEnterProcess("com.android.launcher3", false)));

        // Even if BleHooks.init / BleHooks.sync are called directly with bleAllowed=false,
        // nothing binds, registers, or calls native Bluedroid functions.
        BleHooks.init(btApp, false);
        BleHooks.sync(false, modsWithBle);
        BleHooks.sync(true, modsWithBle);   // btContext stayed null because init saw bleAllowed=false
        check("switch-off: zero @hmgapi-ble LocalServerSocket binds",
                Integer.valueOf(0), Integer.valueOf(LocalServerSocket.bindCalls));
        check("switch-off: zero BroadcastReceiver registrations in com.android.bluetooth",
                Integer.valueOf(0), Integer.valueOf(btCtx.registeredReceivers));
        check("switch-off: zero BleCentral instances created",
                Boolean.FALSE, Boolean.valueOf(BleHooks.hasCentral()));
        check("switch-off: zero Bridge.bleInitNative / HCI interposition calls",
                Integer.valueOf(0), Integer.valueOf(Bridge.bleInitCalls + Bridge.bleStateCalls + Bridge.bleStatCalls));

        // 2. Owner turns on settings/allow/ble (or hmgapi.json "ble": true)
        File allowDir = new File(settingsDir, "allow");
        allowDir.mkdirs();
        File allowBle = new File(allowDir, "ble");
        allowBle.createNewFile();
        check("switch-on: settings/allow/ble enables BleGate",
                Boolean.TRUE, Boolean.valueOf(BleGate.isAllowed(settingsDir, false)));
        allowBle.delete();
        check("switch-on: hmgapi.json \"ble\": true also enables BleGate",
                Boolean.TRUE, Boolean.valueOf(BleGate.isAllowed(settingsDir, true)));
        check("switch-on: com.android.bluetooth enters HmgApi.appLoaded when switch is on",
                Boolean.TRUE, Boolean.valueOf(BleGate.shouldEnterProcess("com.android.bluetooth", true)));

        // Boot with switch on: @hmgapi-ble binds, while native HCI hook stays lazy until a session
        BleHooks.resetForTest();
        resetCounters(btCtx);
        BleHooks.init(btApp, true);
        BleHooks.sync(true, modsWithBle);
        check("switch-on: @hmgapi-ble LocalServerSocket bound once",
                Integer.valueOf(1), Integer.valueOf(LocalServerSocket.bindCalls));
        check("switch-on: BT state BroadcastReceiver registered once",
                Integer.valueOf(1), Integer.valueOf(btCtx.registeredReceivers));
        check("switch-on: server running", Boolean.TRUE, Boolean.valueOf(BleHooks.isServerRunning()));
        check("switch-on: native Bluedroid HCI hook still unattached while idle",
                Integer.valueOf(0), Integer.valueOf(Bridge.bleInitCalls));

        // Live toggle off in public/state.json tears down @hmgapi-ble and unregisters receiver
        BleHooks.sync(false, modsWithBle);
        for (int i = 0; i < 40 && Bridge.bleShutdownCalls == 0; i++) Thread.sleep(10);
        check("live-off: @hmgapi-ble server stopped", Boolean.FALSE, Boolean.valueOf(BleHooks.isServerRunning()));
        check("live-off: BT state BroadcastReceiver unregistered",
                Integer.valueOf(1), Integer.valueOf(btCtx.unregisteredReceivers));
        check("live-off: BleCentral cleared", Boolean.FALSE, Boolean.valueOf(BleHooks.hasCentral()));

        BleHooks.resetForTest();
        System.exit(fail);
    }

    private static void resetCounters(Context ctx) {
        LocalServerSocket.bindCalls = 0;
        ctx.registeredReceivers = 0;
        ctx.unregisteredReceivers = 0;
        Bridge.bleInitCalls = 0;
        Bridge.bleStateCalls = 0;
        Bridge.bleStatCalls = 0;
        Bridge.bleShutdownCalls = 0;
    }
}
