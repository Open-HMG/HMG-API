package hmgapi.engine;

/** Exercises the boot keeper's radio checks without depending on interface addresses. */
public final class WifiApTest {
    /** what the process sees: hostapd once the AP is turned on again (unless broken), one phone or none */
    static final class Seen extends WifiAp.Look {
        Boolean hostapd = true, phone = false;
        boolean iface = true, tried, broken;
        String home, homeLater;
        int looks, hostapdAt = -1, stops;
        Runnable meanwhile;   // what happens during the first wait
        Runnable each;        // ... and during every one

        @Override public String home() { return stops > 0 && homeLater != null ? homeLater : home; }
        @Override boolean iface() { return iface; }
        @Override Boolean serving() { return looks++ == hostapdAt ? Boolean.TRUE : hostapd; }
        @Override Boolean phone() { return phone; }
        @Override void nap(long ms) {
            Runnable r = meanwhile;
            meanwhile = null;
            if (r != null) r.run();
            if (each != null) each.run();
        }
        @Override boolean tried() { return tried; }
        @Override void tried(boolean on) { tried = on; }
        void stopped() { stops++; hostapd = false; }
        void started() { if (stops > 0 && !broken) hostapd = true; }
    }

    static Seen dead() {
        Seen s = new Seen();
        s.hostapd = false;
        return s;
    }

    public static final class Wifi {
        int ap, client, mode, starts;
        int nextAp = -1, startMode = 2, stops, clientAfterStop = -1;
        boolean stuck;
        Seen seen = new Seen();
        boolean savedClient;

        Wifi(int ap, int client, int mode) {
            this.ap = ap;
            this.client = client;
            this.mode = mode;
        }

        public int getWifiApEnabledState() {
            int state = ap;
            if (nextAp != -1) {
                ap = nextAp;
                nextAp = -1;
            }
            return state;
        }

        public int getWifiApMode() { return mode; }
        public int getWifiEnabledState() { return client; }
        public boolean getPersistedWifiEnabled() { return savedClient; }

        public void setWifiApEnabledForConnectivity(Object config, boolean enabled) {
            if (!enabled) {
                stops++;
                seen.stopped();
                if (!stuck) ap = 11;
                if (clientAfterStop != -1) client = clientAfterStop;
                return;
            }
            starts++;
            seen.started();
            ap = 13;
            mode = startMode;
        }
    }

    private static void check(String name, Wifi wifi, int status, int starts) throws Exception {
        check(name, wifi, status, starts, 0);
    }

    private static void check(String name, Wifi wifi, int status, int starts, int stops) throws Exception {
        int result = WifiAp.ensureProjection(Wifi.class, wifi, Object.class, wifi.seen);
        if (result != status || wifi.starts != starts || wifi.stops != stops) {
            throw new AssertionError(name + ": status " + result + ", starts " + wifi.starts + ", stops " + wifi.stops);
        }
        System.out.println("ok    " + name);
    }

    /** WifiManager as a mod's app process sees it (the attach path) */
    public static final class Manager {
        boolean on;
        int mode, starts;
        Object startedWith;
        final Object saved = new Object();
        int stops;
        int state = -1;      // while it's going off, or stays on
        int refuses;         // how many starts Android says no to
        boolean fails;       // it says yes, and the AP doesn't come on
        int afterStop = -1;  // the state a stop leads to first

        Seen look = new Seen();

        Manager(boolean on, int mode) {
            this.on = on;
            this.mode = mode;
        }

        public boolean isWifiApEnabled() { return on; }
        public int getWifiApState() { return state != -1 ? state : on ? 13 : 11; }
        public int getWifiApMode() { return mode; }
        public Object getWifiApConfiguration() { return saved; }

        public boolean setWifiApEnabledForConnectivity(Object config, boolean enabled) {
            if (!enabled) {
                stops++;
                look.stopped();
                state = afterStop;
                on = state == 13;
                return true;
            }
            if (getWifiApState() == 10) throw new AssertionError("started while it's still going off");
            if (refuses > 0) {
                refuses--;
                return false;
            }
            starts++;
            startedWith = config;
            if (fails) return true;
            look.started();
            state = -1;
            on = true;
            mode = 2;
            return true;
        }
    }

    private static void attach(String name, Manager m, String home, String says, int starts) throws Exception {
        m.look.home = home;
        attach(name, m, says, "", starts, 0);
    }

    private static void attach(String name, Manager m, String says, String also, int starts, int stops) throws Exception {
        String r = WifiAp.attachProjection(m, Object.class, m.look);
        if (!r.startsWith(says) || !r.contains(also) || m.starts != starts || m.stops != stops) {
            throw new AssertionError(name + ": \"" + r + "\", starts " + m.starts + ", stops " + m.stops);
        }
        if (starts > 0 && m.startedWith != m.saved) throw new AssertionError(name + ": not started with the saved config");
        System.out.println("ok    " + name);
    }

    private static Manager deadAp() {
        Manager m = new Manager(true, 2);
        m.look = dead();
        return m;
    }

    private static Wifi deadWifi(int mode) {
        Wifi w = new Wifi(13, 1, mode);
        w.seen = dead();
        return w;
    }

    /** Android says the projection AP is on, but no hostapd runs (#386) */
    private static void deadApChecks() throws Exception {
        Manager m = deadAp();
        attach("attach: on without hostapd is turned off and on", m, "started in mode 2", "now it is", 1, 1);
        if (m.look.tried) throw new AssertionError("attach: a restart that helped is forgotten");
        m = deadAp();
        m.look.broken = true;
        attach("attach: ... one that doesn't help is said", m, "started in mode 2", "still isn't", 1, 1);
        attach("attach: ... and not done again", m, "already up", "didn't help: left alone", 1, 1);
        m.look.hostapd = true;
        attach("attach: ... hostapd seen since", m, "already up (mode 2)", "", 1, 1);
        m.look.hostapd = m.look.broken = false;
        attach("attach: ... so the next time it's turned off and on again", m, "started in mode 2", "now it is", 2, 2);
        for (int at = 1; at < 3; at++) {
            m = deadAp();
            m.look.hostapdAt = at;
            attach("attach: hostapd starting (look " + (at + 1) + ") is waited for", m, "already up (mode 2)", "", 0, 0);
        }
        m = deadAp();
        m.look.phone = true;
        attach("attach: never under a phone in use", m, "already up", "a phone is using it", 0, 0);
        m = deadAp();
        m.look.phone = null;
        attach("attach: ... nor when that can't be told", m, "already up", "can't tell", 0, 0);
        m = deadAp();
        m.look.hostapd = null;
        attach("attach: processes that can't be read are not \"no hostapd\"", m, "already up", "can't tell", 0, 0);
        m = deadAp();
        m.look.iface = false;
        attach("attach: no wlan0, nothing to restart", m, "already up", "no wlan0", 0, 0);
        goingOff();
        m = deadAp();
        m.look.homeLater = "searching";
        attach("attach: home Wi-Fi taking the radio meanwhile keeps it", m, "not started", "", 0, 1);
        if (m.look.tried) throw new AssertionError("attach: a restart home Wi-Fi cut short counts as tried");
        m.look.home = m.look.homeLater = null;   // home Wi-Fi gives the same broken AP back
        m.on = true;
        attach("attach: ... and once it lets go, the restart is done", m, "started in mode 2", "now it is", 1, 2);
        final Manager no = deadAp();
        no.refuses = 1000;
        no.look.each = new Runnable() {
            int n;
            @Override public void run() { if (no.stops > 0 && ++n == 3) no.look.home = "up"; }
        };
        attach("attach: ... taken while Android refuses the start", no, "not started: home Wi-Fi", "", 0, 1);
        if (no.look.tried) throw new AssertionError("attach: a refused start home Wi-Fi cut short counts as tried");
        final Manager h = deadAp();
        h.look.meanwhile = new Runnable() {
            @Override public void run() { h.look.home = "searching"; h.on = false; }
        };
        attach("attach: ... during the looks too, and the AP isn't touched", h, "not started", "", 0, 0);
        final Manager off = deadAp();
        off.look.meanwhile = new Runnable() {
            @Override public void run() { off.on = false; }
        };
        attach("attach: the AP going off during the looks is only started", off, "started in mode 2", "was on=false", 1, 0);

        Wifi w = deadWifi(2);
        check("keeper: on without hostapd is turned off and on", w, 0, 1, 1);
        w = deadWifi(2);
        w.seen.broken = true;
        check("keeper: ... done once when it doesn't help", w, 0, 1, 1);
        check("keeper: ... and not again", w, 0, 1, 1);
        check("keeper: the owner's own hotspot is never touched", deadWifi(1), 0, 0, 0);
        w = deadWifi(2);
        w.seen.phone = true;
        check("keeper: never under a phone in use", w, 0, 0, 0);
        final Wifi own = deadWifi(2);
        own.seen.meanwhile = new Runnable() {
            @Override public void run() { own.mode = 1; }
        };
        check("keeper: ... nor one the owner turns on during the looks", own, 1, 0, 0);
        w = deadWifi(2);
        w.clientAfterStop = 2;
        check("keeper: a Wi-Fi client that comes on meanwhile keeps the radio", w, 1, 0, 1);
        if (w.seen.tried) throw new AssertionError("keeper: a restart the client cut short counts as tried");
        w.client = 1;
        w.clientAfterStop = -1;
        w.ap = 13;
        check("keeper: ... and once it's off, the restart is done", w, 0, 1, 2);
        w = deadWifi(2);
        w.stuck = true;
        check("keeper: an AP that doesn't go off isn't started over", w, 1, 0, 1);
        check("keeper: ... nor turned off again", w, 0, 0, 1);
    }

    /** the AP takes a while to go off, doesn't go off, or Android won't start it again */
    private static void goingOff() throws Exception {
        final Manager slow = deadAp();
        slow.afterStop = 10;
        slow.look.each = new Runnable() {
            int n;
            @Override public void run() { if (slow.stops > 0 && ++n == 8) slow.state = 11; }
        };
        attach("attach: still going off is waited out before the start", slow, "started in mode 2", "now it is", 1, 1);
        Manager m = deadAp();
        m.afterStop = 10;
        attach("attach: ... not started when it never gets there", m, "not started", "still going off", 0, 1);
        if (m.look.tried) throw new AssertionError("attach: a restart that never started is not tried again");
        m.state = -1;
        attach("attach: ... the next attach starts it", m, "started in mode 2", "was on=false", 1, 1);
        m = deadAp();
        m.afterStop = 13;
        attach("attach: one that doesn't go off is not called started", m, "not started", "didn't go off", 0, 1);
        attach("attach: ... and not turned off again", m, "already up", "left alone", 0, 1);
        m = deadAp();
        m.refuses = 3;
        attach("attach: a start Android refuses is asked again", m, "started in mode 2", "now it is", 1, 1);
        m = deadAp();
        m.refuses = 1000;
        attach("attach: ... for a while, then it's not called started", m, "not started", "Android refused", 0, 1);
        if (m.look.tried) throw new AssertionError("attach: a refused restart is not tried again");
        m = deadAp();
        m.fails = true;
        attach("attach: accepted, but it doesn't come on", m, "not started", "didn't come back on", 1, 1);
        if (m.look.tried) throw new AssertionError("attach: a restart that left it off is not tried again");
        m = new Manager(false, 0);
        m.refuses = 1;
        attach("attach: a plain start Android refuses", m, "not started", "Android refused", 0, 0);
        final Manager other = new Manager(false, 2);
        other.state = 10;
        other.look.each = new Runnable() {
            @Override public void run() { other.state = -1; }
        };
        attach("attach: going off for another reason is waited out too", other, "started in mode 2", "was on=false", 1, 0);
        Wifi w = deadWifi(2);
        w.seen.iface = false;
        check("keeper: no wlan0 is not a finished look", w, WifiAp.NO_IFACE, 0, 0);
        w.seen.iface = true;
        check("keeper: ... once it's there, without hostapd, off and on", w, 0, 1, 1);
        w = deadWifi(1);
        w.seen.iface = false;
        check("keeper: the owner's own hotspot has no such look", w, 0, 0, 0);
        w = new Wifi(11, 1, 0);
        w.seen.iface = false;
        check("keeper: started, but no wlan0: not finished either", w, WifiAp.NO_IFACE, 1, 0);
        w = new Wifi(11, 1, 0);
        w.seen = dead();
        check("keeper: started, but no hostapd: not finished", w, 1, 1, 0);
        check("keeper: ... the next look turns it off and on", w, 0, 2, 1);
        check("keeper: ... and then it's done", w, 0, 2, 1);
        w = new Wifi(11, 1, 0);
        w.seen = dead();
        w.seen.hostapdAt = 3;
        check("keeper: hostapd a moment after the start is waited for", w, 0, 1, 0);
        w = new Wifi(11, 1, 0);
        w.seen.hostapd = null;
        check("keeper: started, /proc can't tell: done", w, 0, 1, 0);
        final Manager other2 = deadAp();
        other2.afterStop = 10;
        other2.look.each = new Runnable() {
            @Override public void run() { if (other2.stops > 0) { other2.state = 13; other2.look.hostapd = true; } }
        };
        attach("attach: something else starts it again first", other2, "already up (mode 2)", "now it is", 0, 1);
    }

    private static void proc(java.io.File d, String pid, String cmdline) throws Exception {
        java.io.File p = new java.io.File(d, pid);
        p.mkdirs();
        if (cmdline != null) java.nio.file.Files.write(new java.io.File(p, "cmdline").toPath(), cmdline.getBytes("US-ASCII"));
    }

    private static void saw(String name, Object want, Object got) {
        if (want == null ? got != null : !want.equals(got)) throw new AssertionError(name + ": " + got);
        System.out.println("ok    " + name);
    }

    /** WifiAp.hostapd on /proc as the unit has it, and the phones ip neigh lists */
    private static void lookChecks() throws Exception {
        java.io.File d = java.nio.file.Files.createTempDirectory("proc").toFile();
        proc(d, "self", "hostapd\0");
        proc(d, "1", "/init\0");
        proc(d, "2", "");   // a kernel thread
        proc(d, "900", "com.example.hostapd\0");
        StringBuilder far = new StringBuilder("/system/bin/app_process");
        while (far.length() < 9000) far.append("/hostapd");
        proc(d, "899", far + "x\0hostapd\0");   // longer than one read
        proc(d, "901", "sh\0-c\0/system/bin/hostapd\0");
        saw("hostapd: without netd in sight, not known", null, WifiAp.hostapd(d));
        proc(d, "160", "/system/bin/netd\0");
        saw("hostapd: not running", false, WifiAp.hostapd(d));
        proc(d, "170", null);
        saw("hostapd: a process that can't be read, not known", null, WifiAp.hostapd(d));
        proc(d, "1385", "/system/bin/hostapd\0-e\0/data/misc/wifi/entropy.bin\0/data/misc/wifi/hostapd.conf\0");
        saw("hostapd: running", true, WifiAp.hostapd(d));
        saw("hostapd: no /proc, not known", null, WifiAp.hostapd(new java.io.File(d, "none")));
        WifiAp.Look one = new WifiAp.Look(), other = new WifiAp.Look();   // no system properties here: the process remembers
        one.tried(true);
        saw("restarted once: remembered for the next attach", true, other.tried());
        other.tried(false);
        saw("... until hostapd is seen", false, one.tried());
        String mac = " lladdr 02:00:00:00:00:02 ";
        saw("phone: talking", true, WifiAp.talking("192.168.0.229" + mac + "STALE\nfe80::1" + mac + "REACHABLE\n"));
        saw("phone: being checked", true, WifiAp.talking("192.168.0.229" + mac + "DELAY\n"));
        saw("phone: one that left", false, WifiAp.talking("192.168.0.229" + mac + "STALE\n192.168.0.230  FAILED\n"));
        saw("phone: none", false, WifiAp.talking(""));
    }

    /** WifiAp.crc: the checksum file the car's Wi-Fi library checks (Ioniq 5 US 260507: its own pair below). */
    private static void crcChecks() throws Exception {
        java.io.File d = java.nio.file.Files.createTempDirectory("crc").toFile();
        java.io.File conf = new java.io.File(d, "wpa_supplicant.conf"), crc = new java.io.File(d, "wpa_supplicant_crc32.conf");
        // the car's template (/system/etc/wifi/wpa_supplicant.conf, 98 bytes) and the checksum its library wrote for it
        String template = "update_config=1\nctrl_interface=wlan0\neapol_version=1\nap_scan=1\nfast_reauth=1\np2p_disabled=1\npmf=1\n";
        java.nio.file.Files.write(conf.toPath(), template.getBytes("US-ASCII"));
        java.io.PrintStream was = System.out;
        System.setOut(new java.io.PrintStream(new java.io.ByteArrayOutputStream()));
        try {
            if (WifiAp.crc(conf) != 0) throw new AssertionError("crc: failed");
            String got = Engine.read(crc);
            if (!"54931C7F".equals(got)) throw new AssertionError("crc: the car's library wrote 54931C7F for its template, got [" + got + "]");
            long t = crc.lastModified();
            crc.setLastModified(t - 100000);
            WifiAp.crc(conf);
            if (crc.lastModified() != t - 100000) throw new AssertionError("crc: rewritten though it matched");
            java.nio.file.Files.write(conf.toPath(), (template + "\nnetwork={\n\tssid=\"x\"\n\tkey_mgmt=NONE\n}\n").getBytes("US-ASCII"));
            WifiAp.crc(conf);
            if ("54931C7F".equals(Engine.read(crc)) || Engine.read(crc).length() != 8) throw new AssertionError("crc: not updated after an edit");
            if (WifiAp.crc(new java.io.File(d, "none")) == 0) throw new AssertionError("crc: no networks file is not ok");
            // homewifi-test.sh's chown fails for a path with "chownfail" in it
            java.io.File bad = new java.io.File(d, "chownfail");
            bad.mkdir();
            java.io.File badConf = new java.io.File(bad, "wpa_supplicant.conf");
            java.nio.file.Files.write(badConf.toPath(), template.getBytes("US-ASCII"));
            boolean threw = false;
            try {
                WifiAp.crc(badConf);
            } catch (java.io.IOException x) {
                threw = x.getMessage().contains("chown");
            }
            if (!threw) throw new AssertionError("crc: a chown that fails is an error that names it");
            String[] left = bad.list();
            if (left.length != 1) throw new AssertionError("crc: after a failure only the networks file, got " + java.util.Arrays.toString(left));
        } finally {
            System.setOut(was);
        }
        System.out.println("ok    WifiAp crc: the car's checksum, 8 upper-case digits, written only when it changed");
        System.out.println("ok    WifiAp crc: a chown that fails is said, nothing left behind");
    }

    /** Android's Wi-Fi service for WifiAp's stop/start/retry: every call recorded ("off2", "on1", ...) */
    public static final class Svc {
        int ap, mode;
        boolean comesUp = true, stuck;   // stuck: a start ignored until a stop (the controller left "on")
        final StringBuilder calls = new StringBuilder();

        Svc(int ap, int mode) {
            this.ap = ap;
            this.mode = mode;
        }

        public int getWifiApEnabledState() { return ap; }
        public int getWifiApMode() { return mode; }
        public void setWifiApEnabled(Object c, boolean on) { set(1, on); }
        public void setWifiApEnabledForConnectivity(Object c, boolean on) { set(2, on); }

        private void set(int m, boolean on) {
            calls.append(calls.length() == 0 ? "" : " ").append(on ? "on" : "off").append(m);
            if (!on) {
                stuck = false;
                if (ap == 13 || ap == 12) ap = 11;
                return;
            }
            if (stuck || !comesUp) { ap = 14; return; }
            ap = 13;
            mode = m;
        }
    }

    private static void sw(String name, String v, int want, Svc s, int rc, String calls) throws Exception {
        java.io.PrintStream out = System.out;
        System.setOut(new java.io.PrintStream(new java.io.ByteArrayOutputStream()));
        int r;
        try {
            r = WifiAp.apSwitch(v, want, Svc.class, s, Object.class, 0);
        } finally {
            System.setOut(out);
        }
        if (r != rc || !calls.equals(s.calls.toString())) throw new AssertionError(name + ": rc " + r + ", calls \"" + s.calls + "\"");
        System.out.println("ok    " + name);
    }

    /** the projection network file: 0600, name=value lines, a key with a backslash and a $ kept, nothing printed */
    static final class Conf {
        String ConnectivitySSID = "Kia_Ab3d", ConnectivityPSK = "k\\ey$HOME12", SSID = "Kia_Hotspot_1", preSharedKey = "plain-key-1";
        boolean is24GHzBand;
        int channel = 149, channel24GHzBand = 6;
        String vendorSpecific = "0000020021";
        int auth = 4;
        public int getAuthType() { return auth; }
    }

    /** Android's Wi-Fi service for projection-config: only its hotspot settings */
    static final class PSvc {
        Object conf;
        PSvc(Object c) { conf = c; }
        public Object getWifiApConfiguration() { return conf; }
    }

    private static void projectionChecks() throws Exception {
        java.io.File d = java.nio.file.Files.createTempDirectory("projconf").toFile();
        java.io.File f = new java.io.File(d, "projection");
        java.io.ByteArrayOutputStream so = new java.io.ByteArrayOutputStream();
        java.io.PrintStream old = System.out;
        java.io.File withIe = new java.io.File(d, "hostapd-803x"), noIe = new java.io.File(d, "hostapd-897x");
        java.nio.file.Files.write(withIe.toPath(), "\0\1time_zone\0apple_device_ie\0Line %d: invalid apple_device_ie\0".getBytes("UTF-8"));
        java.nio.file.Files.write(noIe.toPath(), "\0\1time_zone\0apple_devic\0vendor_elements\0".getBytes("UTF-8"));
        same("hostapd with apple_device_ie (tcc803x)", true, WifiAp.hostapdHasAppleIe(withIe));
        same("... without (tcc897x)", false, WifiAp.hostapdHasAppleIe(noIe));
        same("... unreadable: as the stock config does", true, WifiAp.hostapdHasAppleIe(new java.io.File(d, "none")));
        same("Apple's element: data as it is", "0000020021", WifiAp.ieData("0000020021"));
        same("... upper case: lower", "00000200aa", WifiAp.ieData("00000200AA"));
        same("... with Apple's OUI in front: the data", "0000020021", WifiAp.ieData("00a0400000020021"));
        same("... a whole element (dd, length, OUI): the data", "0000020021", WifiAp.ieData("dd0800a0400000020021"));
        same("... a dd that isn't one element's length: kept", "dd0100", WifiAp.ieData("dd0100"));
        same("... not hex, odd, empty, none: null", "null null null null", WifiAp.ieData("00zz") + " " + WifiAp.ieData("000") + " " + WifiAp.ieData("") + " " + WifiAp.ieData(null));
        StringBuilder big = new StringBuilder();
        for (int i = 0; i < 253; i++) big.append("00");
        same("... over one element (252 bytes of data): null", "null 504", WifiAp.ieData(big.toString()) + " " + WifiAp.ieData(big.substring(2)).length());
        WifiAp.HOSTAPD = withIe;
        System.setOut(new java.io.PrintStream(so, true));
        int rc = WifiAp.projectionConfig(PSvc.class, new PSvc(new Conf()), f);
        System.setOut(old);
        String text = new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8");
        String perms = java.nio.file.attribute.PosixFilePermissions.toString(java.nio.file.Files.getPosixFilePermissions(f.toPath()));
        same("projection-config: written", 0, rc);
        same("... the connectivity name and key, the band and channel, Apple's element (in hostapd's config)", "ssid=Kia_Ab3d\nkey=k\\ey$HOME12\nband=5\nchannel=149\nsource=connectivity\nie=0000020021\nie_via=hostapd\n", text);
        same("... owner-only (rw-------)", "rw-------", perms);
        same("... the key never printed", false, so.toString().contains("ey$HOME"));
        Conf two = new Conf();
        two.is24GHzBand = true;
        WifiAp.projectionConfig(PSvc.class, new PSvc(two), f);
        same("... a 2.4 GHz projection AP: its 2.4 GHz channel", true, new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8").contains("band=2.4\nchannel=6\n"));
        Conf old2 = new Conf();
        old2.ConnectivitySSID = null;
        WifiAp.projectionConfig(PSvc.class, new PSvc(old2), f);
        same("... no connectivity fields (older builds): the hotspot's own", true, new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8").startsWith("ssid=Kia_Hotspot_1\nkey=plain-key-1\n"));
        Conf bad = new Conf();
        bad.ConnectivityPSK = "two\nlines";
        f.delete();
        System.setOut(new java.io.PrintStream(new java.io.ByteArrayOutputStream(), true));
        rc = WifiAp.projectionConfig(PSvc.class, new PSvc(bad), f);
        System.setOut(old);
        same("... a key that can't be one line: refused, nothing written", "1 false", rc + " " + f.exists());
        same("... no settings at all: refused", 1, quiet(() -> WifiAp.projectionConfig(PSvc.class, new PSvc(null), f)));
        // tcc897x: its hostapd has no apple_device_ie: the element goes through the driver (the keeper's hmgapid wifi ie)
        WifiAp.HOSTAPD = noIe;
        quiet(() -> WifiAp.projectionConfig(PSvc.class, new PSvc(new Conf()), f));
        same("... tcc897x's hostapd: through the driver", true, new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8").endsWith("ie=0000020021\nie_via=driver\n"));
        // ... and its settings keep the element empty: the framework's own builder (stub: its constructor throws,
        // as the real one would without a service; the builder runs on a bare instance)
        Conf none = new Conf();
        none.vendorSpecific = "";
        so.reset();
        System.setOut(new java.io.PrintStream(so, true));
        WifiAp.projectionConfig(PSvc.class, new PSvc(none), f);
        System.setOut(old);
        same("... none in the settings: the framework's builder, OUI cut off", true, new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8").endsWith("ie=0000020077\nie_via=driver\n"));
        same("... its size said, never the element", "true false", so.toString().contains("Apple's element 5 bytes through the driver") + " " + so.toString().contains("0000020077"));
        WifiAp.HOSTAPD = withIe;
        // the owner's own hotspot: its own name and key, never the connectivity ones, no Apple element
        rc = quiet(() -> WifiAp.plainConfig(PSvc.class, new PSvc(new Conf()), f));
        same("plain-config: the hotspot's own name, key, band, channel and security (WPA2)", "0 ssid=Kia_Hotspot_1\nkey=plain-key-1\nband=5\nchannel=149\nsource=hotspot\nsecurity=wpa2\n",
                rc + " " + new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8"));
        Conf open = new Conf();
        open.auth = 0;
        open.is24GHzBand = true;
        quiet(() -> WifiAp.plainConfig(PSvc.class, new PSvc(open), f));
        same("... open (as the stock Settings may set it): no key, its 2.4 GHz channel", "ssid=Kia_Hotspot_1\nkey=\nband=2.4\nchannel=6\nsource=hotspot\nsecurity=open\n",
                new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8"));
        Conf shortKey = new Conf();
        shortKey.preSharedKey = "short";
        f.delete();
        same("... a WPA2 key shorter than 8: refused", "1 false", quiet(() -> WifiAp.plainConfig(PSvc.class, new PSvc(shortKey), f)) + " " + f.exists());
        Conf noKey = new Conf();
        noKey.preSharedKey = "";
        quiet(() -> WifiAp.plainConfig(PSvc.class, new PSvc(noKey), f));
        same("... WPA2 with no key: written with none (the keeper makes one)", true, new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8").contains("\nkey=\n"));
        Conf nullKey = new Conf();
        nullKey.preSharedKey = null;
        f.delete();
        same("... WPA2 with no key at all (null): the same", "0 true", quiet(() -> WifiAp.plainConfig(PSvc.class, new PSvc(nullKey), f)) + " "
                + (f.exists() && new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8").contains("\nkey=\nband=5")));
        java.io.File k = new java.io.File(d, "plain.key");
        java.io.ByteArrayOutputStream ko = new java.io.ByteArrayOutputStream();
        System.setOut(new java.io.PrintStream(ko, true));
        int kr = WifiAp.plainKey(k);
        System.setOut(old);
        String key = new String(java.nio.file.Files.readAllBytes(k.toPath()), "UTF-8").trim();
        same("plain-key: made, 16 characters, never printed", "0 made 16 false", kr + " " + ko.toString().trim() + " " + key.length() + " " + ko.toString().contains(key));
        same("... owner-only (rw-------)", "rw-------", java.nio.file.attribute.PosixFilePermissions.toString(java.nio.file.Files.getPosixFilePermissions(k.toPath())));
        same("... kept the next time (the same after a restart)", "kept " + key, quietOut(() -> WifiAp.plainKey(k)).trim() + " "
                + new String(java.nio.file.Files.readAllBytes(k.toPath()), "UTF-8").trim());
    }

    interface Call { int run() throws Exception; }
    private static String quietOut(Call c) throws Exception {
        java.io.PrintStream old = System.out;
        java.io.ByteArrayOutputStream o = new java.io.ByteArrayOutputStream();
        System.setOut(new java.io.PrintStream(o, true));
        try { c.run(); } finally { System.setOut(old); }
        return o.toString();
    }
    private static int quiet(Call c) throws Exception {
        java.io.PrintStream old = System.out;
        System.setOut(new java.io.PrintStream(new java.io.ByteArrayOutputStream(), true));
        try { return c.run(); } finally { System.setOut(old); }
    }

    private static void same(String name, Object want, Object got) {
        if (!want.equals(got)) throw new AssertionError(name + ": wanted [" + want + "], got [" + got + "]");
        System.out.println("ok    " + name);
    }

    public static void main(String[] args) throws Exception {
        sw("retry: the projection AP already on: left alone", "retry", 2, new Svc(13, 2), 3, "");
        sw("retry: the plain hotspot on, the projection AP owed: left alone (not switched to mode 2)", "retry", 2, new Svc(13, 1), 3, "");
        sw("retry: stuck starting: a stop, then a start", "retry", 2, new Svc(12, 2), 0, "off2 on2");
        Svc stuck = new Svc(11, 2);
        stuck.stuck = true;
        sw("retry: reads off, but Android's controller still holds it: the stop gets it out, then up", "retry", 2, stuck, 0, "off2 on2");
        Svc dead = new Svc(14, 2);
        dead.comesUp = false;
        sw("retry: failed, and the start fails again: 1", "retry", 2, dead, 1, "off2 on2");
        sw("stop: on in mode 2: off", "stop", 0, new Svc(13, 2), 0, "off2");
        sw("stop: reads off: still asked to stop", "stop", 0, new Svc(11, 2), 0, "off2");
        sw("start: no stop first", "start", 1, new Svc(11, 0), 0, "on1");
        crcChecks();
        lookChecks();
        deadApChecks();
        projectionChecks();
        attach("attach: projection AP already up is left alone", new Manager(true, 2), null, "already up", 0);
        attach("attach: AP off is started in mode 2", new Manager(false, 0), "off", "started in mode 2", 1);
        attach("attach: plain hotspot is switched to mode 2 (as ensureHotspot did)", new Manager(true, 1), null, "started in mode 2", 1);
        attach("attach: home Wi-Fi joined while parked keeps the radio", new Manager(false, 0), "up", "not started", 0);
        attach("attach: home Wi-Fi searching while parked keeps the radio", new Manager(false, 0), "searching", "not started", 0);
        attach("attach: home Wi-Fi joined but its routes refused keeps the radio", new Manager(false, 0), "failed", "not started", 0);
        attach("attach: home Wi-Fi waiting (car on) doesn't block", new Manager(false, 0), "waiting", "started in mode 2", 1);
        check("personal hotspot with no IP address is left alone", new Wifi(13, 1, 1), 0, 0);
        check("projection AP already on is left alone", new Wifi(13, 1, 2), 0, 0);
        check("AP enabling is left to finish", new Wifi(12, 1, 0), 1, 0);
        check("AP disabling is left to finish", new Wifi(10, 1, 1), 1, 0);
        check("active Wi-Fi client keeps the radio", new Wifi(11, 3, 0), 0, 0);
        check("client enabling is left to finish", new Wifi(11, 2, 0), 1, 0);
        Wifi restoringClient = new Wifi(11, 1, 0);
        restoringClient.savedClient = true;
        check("saved Wi-Fi client can restore at boot", restoringClient, 0, 0);
        Wifi startingAp = new Wifi(11, 1, 0);
        startingAp.nextAp = 12;
        check("factory AP start between reads is left alone", startingAp, 1, 0);
        check("idle radio starts mode 2 once", new Wifi(11, 1, 0), 0, 1);
        Wifi wrongMode = new Wifi(11, 1, 0);
        wrongMode.startMode = 1;
        check("start only succeeds when mode 2 comes up", wrongMode, 1, 1);
    }
}
