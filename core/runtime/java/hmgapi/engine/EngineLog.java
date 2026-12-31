package hmgapi.engine;

/**
 * Lines for HMG-API's log: logcat's HMG-API tag, which the log keeper (LogKeeper) keeps for the
 * app's Logs tab and the Car Report. The hooks have Bridge.log; the engine and the services it
 * runs are command-line app_process programs, so android.util.Log is there, reached by
 * reflection because the off-car tests run on a desktop JVM, which has none. There a line goes
 * to the file $HMGAPI_TEST_LOG names ("W/HMG-API: text"), when it's set, else nowhere.
 *
 * What's shown to the owner and only kept in a file of its own (a failed catalogue check, an
 * engine error) gets a line here too, and so does what a command changed (Engine.didLine: an
 * apply, an install, a setting by name), so the Logs tab says what HMG-API did. Never a secret: no command arguments past the op's name,
 * no setting values, Wi-Fi names or keys, tokens, VIN or serials. Best effort: a line that can't
 * be written never fails what it's about.
 */
public final class EngineLog {
    private EngineLog() {}

    static final String TAG = "HMG-API";
    private static java.lang.reflect.Method println;
    private static boolean looked;

    public static void i(String msg) {
        put(4, msg);
    }

    public static void w(String msg) {
        put(5, msg);
    }

    public static void e(String msg) {
        put(6, msg);
    }

    /** the most of one line kept: a whole engine answer never goes in by accident */
    static final int MAX = 500;

    /** one line, at most MAX characters: a line break (a catalogue entry's id, a reason) would start a line that reads as another of HMG-API's own */
    static String oneLine(String msg) {
        String s = msg.replace("\r", "\\r").replace("\n", "\\n").replaceAll("[\\x00-\\x1f\\x7f]", " ");
        return s.length() > MAX ? s.substring(0, MAX - 3) + "..." : s;
    }

    /** an exception's message for the log: none for a file that can't be opened (its path can be what the command was given), paths taken out of the rest */
    static String message(Throwable t) {
        if (t instanceof java.io.FileNotFoundException || t.getMessage() == null) return "";
        return ": " + t.getMessage().replaceAll("/[^\\s:,;)\"']*", "<path>");
    }

    static synchronized void put(int priority, String msg) {
        msg = oneLine(String.valueOf(msg));
        try {
            if (!looked) {
                looked = true;
                try {
                    println = Class.forName("android.util.Log").getMethod("println", int.class, String.class, String.class);
                } catch (Throwable t) {
                    println = null;   // a desktop JVM: the tests' file
                }
            }
            if (println != null) {
                println.invoke(null, priority, TAG, msg);
                return;
            }
            String f = System.getenv("HMGAPI_TEST_LOG");
            if (f == null) return;
            java.io.Writer w = new java.io.OutputStreamWriter(new java.io.FileOutputStream(f, true), "UTF-8");
            try {
                w.write("??VDIWEF".charAt(priority) + "/" + TAG + ": " + msg + "\n");
            } finally {
                w.close();
            }
        } catch (Throwable t) {
            // best effort (above)
        }
    }
}
