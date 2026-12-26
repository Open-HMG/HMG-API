package hmgapi.engine;

/** The Wi-Fi hooks' reading of the keeper's ap2 state, and Android Auto's interface names in ap2 mode. */
public final class Ap2StateTest {
    static int fail;

    static void check(String what, Object want, Object got) {
        boolean ok = want == null ? got == null : want.equals(got);
        System.out.println((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : ": wanted [" + want + "], got [" + got + "]"));
        if (!ok) fail = 1;
    }

    public static void main(String[] a) {
        Object[] r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 13, \"iface\": \"wlan1\", \"channel\": 149}", "b-1");
        check("ap2 on, up: on", true, r[0]);
        check("... state 13 (enabled)", 13, r[1]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-0\", \"state\": 13}", "b-1");
        check("a file from before a restart: off", false, r[0]);
        check("... and reads as disabled", 11, r[1]);
        r = Ap2State.parse("{\"mode\": \"off\", \"boot\": \"b-1\", \"state\": 13}", "b-1");
        check("ap2 mode off: off", false, r[0]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 14}", "b-1");
        check("a start that failed: 14 (failed)", 14, r[1]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 99}", "b-1");
        check("a state outside WIFI_AP_STATE_*: disabled", 11, r[1]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\"}", "b-1");
        check("no state: disabled", 11, r[1]);
        check("Android Auto, ap2 mode: wlan1 answers wlan0", "wlan0", Ap2State.displayName("wlan1", true));
        check("... the car's own client answers wlan0-client", "wlan0-client", Ap2State.displayName("wlan0", true));
        check("... others their own", null, Ap2State.displayName("rmnet0", true));
        check("ap2 mode off: every interface its own", null, Ap2State.displayName("wlan1", false));
        System.exit(fail);
    }
}
