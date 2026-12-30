package hmgapi.app;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;

/**
 * One try at connecting: the network saved when it's new (or its password is), the request (hmgapid wifi
 * now, then use for a chosen network), then WifiSteps every second until it's connected, given up or
 * stopped, and the request taken back unless it's connected. One at a time: a new try stops the one
 * before and waits until that one's request is taken back, or it would end the new one's; of several
 * waiting, only the newest goes on. Plain Java, so
 * core/app/wifi-test.sh runs it off-car against a made-up hmgapid.
 */
final class WifiTry {
    static final class Answer {
        final int code;
        final String output;

        Answer(int code, String output) {
            this.code = code;
            this.output = output;
        }
    }

    /** the car, as the app reaches it (WifiConnect), or the test's */
    interface Car {
        Answer call(String... args) throws Exception;

        /** WifiSteps.state */
        String state();

        void show(String text);

        /** seconds, from any start */
        long clock();

        /** about a second */
        void pause() throws InterruptedException;
    }

    /** SAVED: kept, but the car isn't using it yet (text says when) */
    static final int CONNECTED = 0, SAVED = 1, STOPPED = 2, FAILED = 3;

    private final String name;       // null: any saved network
    private final String key;        // null: it's saved already; "": save it as an open network
    private final boolean rejoin;    // the car is on it now, with what was saved before
    private final int minutes;       // 0: no limit
    /** set by Stop, from another thread */
    volatile boolean stopped;
    /** stopped by a newer try */
    volatile boolean replaced;
    /** why it failed, or what SAVED means; for STOPPED null */
    String text;
    /** a failure a new password may fix */
    boolean password;
    /** SAVED: only a restart gets the car to use it */
    boolean restart;

    private static final java.util.concurrent.locks.ReentrantLock ONE = new java.util.concurrent.locks.ReentrantLock();
    private static WifiTry newest;   // running, or waiting for the one before

    WifiTry(String name, String key, boolean rejoin, int minutes) {
        this.name = name;
        this.key = key;
        this.rejoin = rejoin;
        this.minutes = minutes;
    }

    int go(Car car) throws Exception {
        WifiTry last;
        synchronized (WifiTry.class) {
            last = newest;
            newest = this;
            if (last != null) last.replaced = last.stopped = true;
        }
        if (last != null) car.show("Stopping the last try first…");
        try {
            while (!ONE.tryLock(200, java.util.concurrent.TimeUnit.MILLISECONDS)) if (stopped) return STOPPED;   // nothing asked for yet
            try {
                return run(car);
            } finally {
                ONE.unlock();
            }
        } finally {
            synchronized (WifiTry.class) {
                if (newest == this) newest = null;
            }
        }
    }

    private int run(Car car) throws Exception {
        if (stopped) return STOPPED;
        car.show("Starting the car's Wi-Fi…");
        Answer r;
        boolean unproven = rejoin;
        if (key != null) {
            r = key.isEmpty() ? car.call("wifi", "join", name) : car.call("wifi", "join", name, key);
            if (r.code != 0) {
                password = true;
                return failed(WifiSteps.sentence(r.output));
            }
            if (later(r)) return SAVED;
            // it has left the old connection: being connected from here on is with the new password
            if (WifiSteps.line(r.output, WifiSteps.RECONNECTING) != null) unproven = false;
        }
        if (stopped) return STOPPED;
        r = ask(car);
        if (r.code != 0) return later(r) ? SAVED : failed(WifiSteps.sentence(r.output));
        WifiSteps steps = new WifiSteps(name, unproven);
        int at = WifiSteps.GOING;
        tells = true;
        String on = null;
        int look = 0;
        for (long asked = car.clock(); at == WifiSteps.GOING && !stopped; car.pause()) {
            String state = car.state();
            // while it searches too: joined with no address yet reads "searching". Only every third time then (it's a shell script)
            if (!"searching".equals(state) || look++ % 3 == 0) on = current(car);
            at = steps.look(car.clock() - asked, state, on);
            car.show(steps.text);
        }
        if (at == WifiSteps.DONE) return CONNECTED;
        if (at == WifiSteps.SAVED) {   // still on the old connection: nothing to take back
            text = steps.text;
            return SAVED;
        }
        password = steps.password;
        r = car.call("wifi", "back");   // nothing goes on trying unseen
        String why = at == WifiSteps.FAILED ? steps.text : null;
        if (r.code != 0) return failed((why == null ? "" : why + "\n\n") + "It couldn't be stopped: " + WifiSteps.sentence(r.output));
        return why == null ? STOPPED : failed(why);
    }

    /** the car's client uses it only after a restart: text says so */
    private boolean later(Answer r) {
        String why = WifiSteps.later(r.output);
        if (why != null) text = why;
        restart = why != null;
        return restart;
    }

    private int failed(String why) {
        text = why;
        return FAILED;
    }

    private boolean tells;   // hmgapid wifi current (an older hmgapid doesn't know it)

    private String current(Car car) throws InterruptedException {
        if (!tells) return null;
        try {
            Answer c = car.call("wifi", "current");
            if (c.code == 0) return WifiNets.name(WifiNets.line(c.output));
            tells = c.code != 2;
            return tells ? WifiSteps.NO_ANSWER : null;
        } catch (InterruptedException e) {
            throw e;
        } catch (Exception e) {
            return WifiSteps.NO_ANSWER;   // asked again in a second; giving up here would leave the request behind
        }
    }

    /** the request itself: any saved network (wifi now), then this one (wifi use; an older hmgapid has only now) */
    private Answer ask(Car car) throws Exception {
        boolean had = WifiSteps.active(car.state());
        // now first, always: use alone keeps the limit of a request that's still running
        Answer r = car.call("wifi", "now", String.valueOf(minutes));
        if (r.code != 0 || name == null) return r;
        r = car.call("wifi", "use", name);
        if (r.code == 2 && r.output.startsWith("usage")) return new Answer(0, "");
        if (r.code != 0 && !had) car.call("wifi", "back");
        return r;
    }

    // ---- for the test

    /** a car that answers as it's told, on a clock of its own */
    private static class Fake implements Car {
        final List<String> calls;
        final List<String> rules;
        WifiTry self;
        long sec;
        long stopAt = -1;

        Fake(List<String> calls, List<String> rules) {
            this.calls = calls;
            this.rules = rules;
        }

        @Override
        public Answer call(String... a) throws Exception {
            String said = a[1] + (a.length > 2 ? " " + a[2] : "") + (a.length > 3 ? " (key)" : "");
            if (!"current".equals(a[1])) calls.add(said);
            else {
                String c = at(2);
                return c == null ? new Answer(2, "usage") : "?".equals(c) ? new Answer(1, "busy") : new Answer(0, c + "\n");
            }
            for (String r : rules) {   // <verb>=<code>:<output>
                if (r.startsWith(a[1] + "=")) {
                    String[] f = r.substring(a[1].length() + 1).split(":", 2);
                    return new Answer(Integer.parseInt(f[0]), f[1]);
                }
            }
            return new Answer(0, "");
        }

        /** the newest <sec>:<state>[:<current>] by now */
        private String at(int field) {
            String is = field == 1 ? "off" : null;
            for (String r : rules) {
                String[] f = r.split(":", 3);
                if (!r.matches("[0-9]+:.*") || Long.parseLong(f[0]) > sec) continue;
                is = f.length > field ? f[field] : null;
            }
            return is;
        }

        @Override
        public String state() {
            return at(1);
        }

        @Override
        public void show(String text) {}

        @Override
        public long clock() {
            return sec;
        }

        @Override
        public void pause() throws InterruptedException {
            if (++sec == stopAt) self.stopped = true;
        }
    }

    /**
     * <name|-> <key|-> <rejoin> <minutes> <second Stop is tapped|-1> <verb>=<code>:<output>|<sec>:<state>[:<current>]...
     * prints what was asked of hmgapid, then the end. two: a second try started while the first is still going, with a slow back;
     * many: four more, one after the other.
     */
    public static void main(String[] a) throws Exception {
        java.io.PrintStream out = new java.io.PrintStream(System.out, true, "UTF-8");
        final List<String> calls = Collections.synchronizedList(new ArrayList<String>());
        if ("two".equals(a[0]) || "many".equals(a[0])) {
            final java.util.concurrent.CountDownLatch going = new java.util.concurrent.CountDownLatch(1);
            final WifiTry first = new WifiTry("Willows", null, false, 30);
            final int[] end = new int[1];
            Thread t = new Thread() {
                @Override
                public void run() {
                    try {
                        end[0] = first.go(new Fake(calls, Arrays.asList("0:searching")) {
                            @Override
                            public Answer call(String... c) throws Exception {
                                if ("back".equals(c[1])) Thread.sleep(600);
                                return super.call(c);
                            }

                            private int pauses;

                            @Override
                            public void pause() throws InterruptedException {
                                going.countDown();
                                Thread.sleep(10);
                                if (++pauses == 500) sec = 1000;   // never stopped: it gives up, so the test ends
                            }
                        });
                    } catch (Exception e) {
                        calls.add("" + e);
                    }
                }
            };
            t.setDaemon(true);
            t.start();
            going.await();
            if ("many".equals(a[0])) {
                final int[] ends = new int[4];
                Thread[] more = new Thread[4];
                for (int i = 0; i < 4; i++) {
                    final int n = i;
                    more[i] = new Thread() {
                        @Override
                        public void run() {
                            try {
                                ends[n] = new WifiTry("Net" + n, null, false, 30).go(new Fake(calls, Arrays.asList("0:up:Net" + n)));
                            } catch (Exception e) {
                                calls.add("" + e);
                            }
                        }
                    };
                    more[i].start();
                    Thread.sleep(60);
                }
                t.join(5000);
                StringBuilder all = new StringBuilder(END[end[0]]);
                for (int i = 0; i < 4; i++) {
                    more[i].join(5000);
                    all.append(' ').append(END[ends[i]]);
                }
                out.println(calls + " " + all);
                return;
            }
            int r = new WifiTry("Barn", null, false, 30).go(new Fake(calls, Arrays.asList("0:up:Barn")));
            t.join(5000);
            out.println(calls + " first " + END[end[0]] + ", second " + END[r]);
            return;
        }
        WifiTry w = new WifiTry("-".equals(a[0]) ? null : a[0], "-".equals(a[1]) ? null : a[1], "true".equals(a[2]), Integer.parseInt(a[3]));
        Fake car = new Fake(calls, Arrays.asList(a).subList(5, a.length));
        car.self = w;
        car.stopAt = Long.parseLong(a[4]);
        if (car.stopAt == 0) w.stopped = true;
        int r = w.go(car);
        out.println(calls + " " + END[r] + (w.password ? " (password)" : "") + (w.restart ? " (restart)" : "") + (w.text == null ? "" : ": " + w.text));
    }

    private static final String[] END = { "connected", "saved", "stopped", "failed" };
}
