#!/bin/sh
# Off-car test of HMG-API's BLE stack:
#   1. core/loader/ble.c's Bluedroid HCI/ACL coexistence filter (non-blocking O_NONBLOCK
#      pipe backpressure, 0x3E capture and immediate LE handle tracking, Classic vs LE ACL
#      routing, 0x13 mixed Classic+LE credit zeroing, 0x0E copy-and-forward, 0x05 untrack,
#      and adapter-restart shutdown/restore);
#   2. BleAuth caller authorization via hmgapid public/services.txt session IDs & UID map,
#      BleSession non-blocking bounded queue, BleCentral scoped LE_Host_Support & BT off/on
#      recovery, controller version identification (0x1001), shared ACL buffer guard,
#      27-byte LE ACL fragmentation/reassembly, live per-mod revocation, and hmgapi.client.Ble;
#   3. BleGate + BleHooks owner switch gate (settings/allow/ble, off by default): nothing
#      hooks or touches com.android.bluetooth when the switch is off.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

cc -DBLE_HOST_TEST -O2 -Wall -o "$T/ble-filter-test" core/runtime/test/ble_filter_test.c
"$T/ble-filter-test"

# Minimal Android stand-ins so Ble.java, BleHooks.java, and BleSwitchTest compile in --fast runs (no Android SDK)
mkdir -p "$T/src/android/net" "$T/src/android/content/pm" "$T/src/android/os" "$T/src/android/bluetooth" \
         "$T/src/hmgapi/hook" "$T/classes" "$T/settings"
cat > "$T/src/android/net/LocalSocketAddress.java" <<'J'
package android.net;
public class LocalSocketAddress {
    public enum Namespace { ABSTRACT, RESERVED, FILESYSTEM }
    public LocalSocketAddress(String name, Namespace ns) {}
}
J
cat > "$T/src/android/net/Credentials.java" <<'J'
package android.net;
public class Credentials {
    public int getUid() { return 0; }
    public int getPid() { return 0; }
}
J
cat > "$T/src/android/net/LocalSocket.java" <<'J'
package android.net;
import java.io.*;
public class LocalSocket implements Closeable {
    public static volatile int connectCalls = 0;
    public void connect(LocalSocketAddress a) throws IOException {
        connectCalls++;
        throw new IOException("stub");
    }
    public Credentials getPeerCredentials() throws IOException { return new Credentials(); }
    public FileDescriptor getFileDescriptor() { return null; }
    public void setSoTimeout(int ms) throws IOException {}
    public InputStream getInputStream() throws IOException { return null; }
    public OutputStream getOutputStream() throws IOException { return null; }
    public void shutdownInput() throws IOException {}
    public void shutdownOutput() throws IOException {}
    public void close() throws IOException {}
}
J
cat > "$T/src/android/net/LocalServerSocket.java" <<'J'
package android.net;
import java.io.*;
public class LocalServerSocket implements Closeable {
    public static volatile int bindCalls = 0;
    private volatile boolean closed = false;
    public LocalServerSocket(String name) throws IOException { bindCalls++; }
    public synchronized LocalSocket accept() throws IOException {
        while (!closed) {
            try { wait(200); } catch (InterruptedException e) { break; }
        }
        throw new IOException("closed");
    }
    public synchronized void close() throws IOException {
        closed = true;
        notifyAll();
    }
}
J
cat > "$T/src/android/content/Intent.java" <<'J'
package android.content;
public class Intent {
    public String getAction() { return null; }
    public int getIntExtra(String name, int def) { return def; }
}
J
cat > "$T/src/android/content/IntentFilter.java" <<'J'
package android.content;
public class IntentFilter {
    public IntentFilter(String action) {}
}
J
cat > "$T/src/android/content/BroadcastReceiver.java" <<'J'
package android.content;
public abstract class BroadcastReceiver {
    public abstract void onReceive(Context context, Intent intent);
}
J
cat > "$T/src/android/content/pm/PackageManager.java" <<'J'
package android.content.pm;
public class PackageManager {
    public String[] getPackagesForUid(int uid) { return null; }
}
J
cat > "$T/src/android/content/Context.java" <<'J'
package android.content;
import android.content.pm.PackageManager;
public class Context {
    public volatile int registeredReceivers = 0;
    public volatile int unregisteredReceivers = 0;
    public Intent registerReceiver(BroadcastReceiver r, IntentFilter f) {
        registeredReceivers++;
        return null;
    }
    public void unregisterReceiver(BroadcastReceiver r) {
        unregisteredReceivers++;
    }
    public PackageManager getPackageManager() { return null; }
}
J
cat > "$T/src/android/os/ParcelFileDescriptor.java" <<'J'
package android.os;
import java.io.*;
public class ParcelFileDescriptor implements Closeable {
    public static ParcelFileDescriptor[] createPipe() throws IOException {
        return new ParcelFileDescriptor[] { new ParcelFileDescriptor(), new ParcelFileDescriptor() };
    }
    public int getFd() { return -1; }
    public void close() throws IOException {}
    public static class AutoCloseOutputStream extends ByteArrayOutputStream {
        public AutoCloseOutputStream(ParcelFileDescriptor pfd) {}
    }
    public static class AutoCloseInputStream extends ByteArrayInputStream {
        public AutoCloseInputStream(ParcelFileDescriptor pfd) { super(new byte[0]); }
    }
}
J
cat > "$T/src/android/bluetooth/BluetoothAdapter.java" <<'J'
package android.bluetooth;
public class BluetoothAdapter {
    public static BluetoothAdapter getDefaultAdapter() { return null; }
    public int getState() { return 12; }
}
J
cat > "$T/src/hmgapi/hook/Bridge.java" <<'J'
package hmgapi.hook;
import java.io.*;
public final class Bridge {
    public static volatile int bleInitCalls = 0;
    public static volatile int bleStateCalls = 0;
    public static volatile int bleStatCalls = 0;
    public static volatile int bleShutdownCalls = 0;
    static void log(int priority, String message) {}
    static String trace(Throwable t) {
        StringWriter w = new StringWriter();
        t.printStackTrace(new PrintWriter(w));
        return w.toString();
    }
    static int bleInitNative(int txFd, int rxFd) { bleInitCalls++; return -1; }
    static int bleStateNative(int listening, int handleOp) { bleStateCalls++; return 0; }
    static int bleStatNative(int which) { bleStatCalls++; return 0; }
    static void bleShutdownNative() { bleShutdownCalls++; }
}
J

javac --release 8 -Xlint:-options -nowarn -d "$T/classes" \
    $(find "$T/src" -name '*.java') \
    $(find core/runtime/stubs/libcore -name '*.java') \
    core/runtime/java/hmgapi/ble/*.java \
    core/client/java/hmgapi/client/Ble.java \
    core/runtime/java/hmgapi/hook/BleGate.java \
    core/runtime/java/hmgapi/hook/LoadedApp.java \
    core/runtime/java/hmgapi/hook/BleHooks.java \
    core/runtime/test/hmgapi/ble/BleTest.java \
    core/runtime/test/hmgapi/hook/BleSwitchTest.java
# the native filter's LE handle slots (core/loader/ble.c), for BleTest's check that links stay below them
SLOTS=$(sed -n 's/^#define MAX_TRACKED_LE_HANDLES *\([0-9][0-9]*\).*/\1/p' core/loader/ble.c)
java -Dble.native_slots="$SLOTS" -cp "$T/classes" hmgapi.ble.BleTest
java -cp "$T/classes" hmgapi.hook.BleSwitchTest "$T/settings"
