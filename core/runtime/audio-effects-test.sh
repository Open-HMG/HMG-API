#!/bin/sh
# Off-car test of mods' audio effects (hmgapi.engine.AudioEffects): patches.json "effects" on
# /system/etc/audio_effects.conf (merged inside its blocks, never a stock entry, back to the
# stock bytes), the install warning, the guard service, and the guard's crash count.
set -e
cd "$(dirname "$0")/../.."
REPO=$PWD
[ -x out/lpatch-host ] || { echo "run ./build.sh lpatch first"; exit 1; }
CP=$(mktemp -d); T=$(mktemp -d); trap 'rm -rf "$T" "$CP"' EXIT
sh tools/engine-classes.sh "$CP" 2>/dev/null
R=$T/root
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
md5() { [ -f "$1" ] && md5sum "$1" | cut -d' ' -f1 || echo absent; }
# the test-load (FxProbe) stood in for: a library whose bytes say "crash" crashes, "nolib" won't load
cat > $T/probe <<'X'
#!/bin/sh
echo "$1" >> "${0%/*}/probe.log"
case $(cat "$1") in
    *crash*) echo "crash 11 get_descriptor ${2%% *}"; exit 3 ;;
    *hang*) echo "hang create_effect ${2%% *}"; exit 4 ;;
    *nolib*) echo "fail load: dlopen failed: cannot locate symbol"; exit 1 ;;
esac
for u in $2; do echo "ok $u created test"; done
X
chmod +x $T/probe
eng() { set +e; out=$(HMGAPI_FXPROBE=$T/probe HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
        HMGAPI_LPATCH=$REPO/out/lpatch-host java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }

mkdir -p $R/system/etc $R/system/lib/soundfx $R/system/onebin/cvev_us $R/data/hmgapi/mods $R/data/hmgapi/settings
printf 'ro.build.product=CVEV.USA.0000.V015\n' > $R/system/build.prop
# an effects list in Android 4.4's format (written for this test)
cat > $R/system/etc/audio_effects.conf <<'X'
# the effects list
libraries {
  bundle {
    path /system/lib/soundfx/libbundlewrapper.so
  }
#  off {
#    path /system/lib/soundfx/liboff.so
#  }
}

effects {
  bassboost {
    library bundle
    uuid 8631f300-72e2-11df-b57e-0002a5d5c51b
  }
}
X
STOCK=$(md5 $R/system/etc/audio_effects.conf)
mod() {   # mod <id> <lib name> <effect name> <uuid>
    mkdir -p $R/data/hmgapi/mods/$1/lib
    printf '{"id": "%s", "version": "1.0.0"}\n' $1 > $R/data/hmgapi/mods/$1/mod.json
    echo "$1 effect" > $R/data/hmgapi/mods/$1/lib/lib$2.so
    printf '{"changes": [{"type": "add", "path": "/system/lib/soundfx/lib%s.so", "src": "lib/lib%s.so", "mode": "644", "stock": "absent"},
 {"type": "effects", "path": "/system/etc/audio_effects.conf", "stock": "any", "libraries": {"%s": "/system/lib/soundfx/lib%s.so"},
  "effects": {"%s": {"library": "%s", "uuid": "%s"}}}]}\n' $2 $2 $2 $2 $3 $2 $4 > $R/data/hmgapi/mods/$1/patches.json
}
mod eqa myeq myeq_eq 11111111-2222-3333-4444-555555555555
eng apply
check "a mod's effect: applied" 0 $rc
x=$(cat $R/system/etc/audio_effects.conf)
has "its library goes last inside libraries {}" '  myeq {
    path /system/lib/soundfx/libmyeq.so
  }
}

effects {' "$x"
has "its effect goes last inside effects {}" '  myeq_eq {
    library myeq
    uuid 11111111-2222-3333-4444-555555555555
  }
}' "$x"
has "the stock entries stay" "  bassboost {
    library bundle" "$x"
has "... comments too" "#  off {" "$x"
check "its library file is there" "eqa effect" "$(cat $R/system/lib/soundfx/libmyeq.so)"
mod eqb other other_eq 66666666-7777-8888-9999-000000000000
eng apply
x=$(cat $R/system/etc/audio_effects.conf)
has "two mods' effects together" "other_eq {" "$x"
has "... the first one's kept" "myeq_eq {" "$x"
check "... the library block once" 1 "$(grep -c '^libraries {' $R/system/etc/audio_effects.conf)"
rm -r $R/data/hmgapi/mods/eqb

mod bad bundle bad_eq 12121212-3434-5656-7878-909090909090
eng plan
has "a stock library's name: refused" "bad: library bundle is already in the stock list" "$out"
rm -r $R/data/hmgapi/mods/bad
mod bad2 bad2 bad2_eq 8631f300-72e2-11df-b57e-0002a5d5c51b
eng plan
has "a stock effect's uuid: refused" "the stock list already has uuid 8631f300-72e2-11df-b57e-0002a5d5c51b" "$out"
rm -r $R/data/hmgapi/mods/bad2
mod eqc myeq myeq_eq 99999999-2222-3333-4444-555555555555
eng plan
has "the same effect name, declared differently: conflict" "conflict: /system/etc/audio_effects.conf: effect myeq_eq: eqa and eqc declare it differently" "$out"
rm -r $R/data/hmgapi/mods/eqc
mkdir -p $R/data/hmgapi/mods/bad3
printf '{"id": "bad3", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/bad3/mod.json
printf '{"changes": [{"type": "effects", "path": "/system/etc/audio_effects.conf", "stock": "any", "libraries": {"x": "/data/local/tmp/x.so"}, "effects": {"x": {"library": "x", "uuid": "12121212-3434-5656-7878-909090909090"}}}]}\n' > $R/data/hmgapi/mods/bad3/patches.json
eng plan
has "a library outside soundfx: refused" "library x: a file in /system/lib/soundfx" "$out"
rm -r $R/data/hmgapi/mods/bad3
mkdir -p $R/data/hmgapi/mods/bad4
printf '{"id": "bad4", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/bad4/mod.json
printf '{"changes": [{"type": "effects", "path": "/system/etc/audio_effects.conf", "stock": "any", "libraries": {"mine": "/system/lib/soundfx/libbundlewrapper.so"}, "effects": {"mine_eq": {"library": "mine", "uuid": "13131313-3434-5656-7878-909090909090"}}}]}\n' > $R/data/hmgapi/mods/bad4/patches.json
eng plan
has "a stock library under a new name (not a file the mod adds): refused" "library mine: /system/lib/soundfx/libbundlewrapper.so isn't a file this mod adds" "$out"
rm -r $R/data/hmgapi/mods/bad4

# the guard runs while a mod's effects are on
eng publish-state
check "the audio effects guard runs, from boot (before Android)" "hmgapi audioguard root boot yes jar /system/framework/hmgapi-hook.jar hmgapi.engine.AudioEffects" \
    "$(grep '^hmgapi audioguard ' $R/data/hmgapi/state/services.txt)"
eng audio-effects
has "engine audio-effects: which mods, on or off" "audio effects: eqa: on" "$out"

# the guard turned them off: the stock list back on the next apply, the guard stops
printf '{"eqa": "Android'"'"'s audio server crashed 2 times in one start with them loaded"}\n' > $R/data/hmgapi/state/audio-effects-off.json
eng apply
check "effects off: the stock list back" "$STOCK" "$(md5 $R/system/etc/audio_effects.conf)"
has "... and says how to turn them on" "eqa's audio effects are off" "$out"
eng publish-state
check "... no guard then" "" "$(grep '^hmgapi audioguard ' $R/data/hmgapi/state/services.txt || true)"
eng audio-effects on
has "audio-effects on" "back on" "$out"
eng apply
has "... back in the list" "myeq_eq {" "$(cat $R/system/etc/audio_effects.conf)"

# the guard's own step (engine audio-effects off): that file only. Another mod installed but not
# applied, with a problem in another file: neither applied with it nor a reason not to (#551)
mkdir -p $R/data/hmgapi/mods/pend/f
printf '{"id": "pend", "version": "1.0.0"}\n' > $R/data/hmgapi/mods/pend/mod.json
echo pend > $R/data/hmgapi/mods/pend/f/p.txt
printf '{"changes": [{"type": "add", "path": "/system/etc/pend.txt", "src": "f/p.txt", "mode": "644", "stock": "absent"},
 {"type": "props", "path": "/system/etc/pend.prop", "stock": "0123456789abcdef0123456789abcdef", "set": {"a": "1"}}]}\n' > $R/data/hmgapi/mods/pend/patches.json
eng plan
has "(the pending mod has a problem a full apply stops on)" "nothing changed" "$out"
printf '{"eqa": "Android'"'"'s audio server crashed 2 times in one start with them loaded"}\n' > $R/data/hmgapi/state/audio-effects-off.json
eng publish-state
eng audio-effects off
check "audio-effects off: done" 0 $rc
check "... the stock list back" "$STOCK" "$(md5 $R/system/etc/audio_effects.conf)"
check "... nothing of the pending mod applied" absent "$(md5 $R/system/etc/pend.txt)"
check "... and the guard stops (the state published)" "" "$(grep '^hmgapi audioguard ' $R/data/hmgapi/state/services.txt || true)"
eng audio-effects off
check "audio-effects off again: nothing to do" 0 $rc
has "... says so" "already without them" "$out"
rm -r $R/data/hmgapi/mods/pend
eng audio-effects on
eng apply
has "(eqa's effects back for what follows)" "myeq_eq {" "$(cat $R/system/etc/audio_effects.conf)"

# the test-load: a library that crashes never reaches the list; its mod's effects go off
: > $T/probe.log; rm -f $R/data/hmgapi/state/audio-probe.json
eng apply
check "(the test-load ran for eqa)" 1 "$(grep -c libmyeq $T/probe.log)"
eng apply
check "a library that test-loaded fine isn't test-loaded again (its md5 and uuids kept)" 1 "$(grep -c libmyeq $T/probe.log)"
mod crashy crashfx crash_eq 66666666-2222-3333-4444-555555555555
eng apply
check "a crashing library: the rest still applies" 0 $rc
has "... says it's left out, and why" "crashy's audio effects left out and turned off: /system/lib/soundfx/libcrashfx.so: its library crashed (signal 11, in get_descriptor for 66666666-2222-3333-4444-555555555555) when HMG-API test-loaded it" "$out"
hasnt "... not in the list" "crash_eq" "$(cat $R/system/etc/audio_effects.conf)"
has "... the other mod's still are" "myeq_eq {" "$(cat $R/system/etc/audio_effects.conf)"
has "... turned off, with the reason" '"crashy":' "$(cat $R/data/hmgapi/state/audio-effects-off.json)"
hasnt "... the crash isn't kept (installing again tries again)" "libcrashfx" "$(cat $R/data/hmgapi/state/audio-probe.json)"
: > $T/probe.log
eng apply
check "... while off, not test-loaded again" 0 "$(grep -c libcrashfx $T/probe.log)"
rm -r $R/data/hmgapi/mods/crashy; rm -f $R/data/hmgapi/state/audio-effects-off.json
mod hangy hangfx hang_eq 77777777-2222-3333-4444-555555555555
eng apply
has "a library that hangs: left out too" "hangy's audio effects left out and turned off: /system/lib/soundfx/libhangfx.so: its library didn't answer in 10 s (create_effect for 77777777-2222-3333-4444-555555555555)" "$out"
rm -r $R/data/hmgapi/mods/hangy; rm -f $R/data/hmgapi/state/audio-effects-off.json
mod nolib nolibfx nolib_eq 88888888-2222-3333-4444-555555555555
eng apply
has "a library that won't load: only a warning (the audio server skips it, no crash)" "nolib: /system/lib/soundfx/libnolibfx.so: load: dlopen failed: cannot locate symbol (Android's audio server skips it)" "$out"
has "... its effect still goes in" "nolib_eq {" "$(cat $R/system/etc/audio_effects.conf)"
rm -r $R/data/hmgapi/mods/nolib
rm -f $R/data/hmgapi/state/audio-probe.json
set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us HMGAPI_LPATCH=$REPO/out/lpatch-host \
    java -cp "$CP" hmgapi.engine.Engine plan 2>&1); set -e
has "nothing to test-load with: a note, the guard still watches" "not test-loaded (HMG-API's test-load library isn't here" "$out"
eng apply

eng restore
check "restore: the stock effects list, byte for byte" "$STOCK" "$(md5 $R/system/etc/audio_effects.conf)"
check "... and the library gone" absent "$(md5 $R/system/lib/soundfx/libmyeq.so)"

# the install check says what the mod does
rm -rf $R/data/hmgapi/mods/eqa
printf '{"overrides": {"allow_unsigned": true}}\n' > $R/data/hmgapi/settings/hmgapi.json
mod pkg myeq myeq_eq 11111111-2222-3333-4444-555555555555
cp -r $R/data/hmgapi/mods/pkg $T/pkg; rm -r $R/data/hmgapi/mods/pkg
eng install $T/pkg --force
has "install: warns the effect runs in the audio server" "WARNING: pkg adds its own audio effects: its code runs inside Android's audio server" "$out"
# an update turns effects the guard turned off back on
printf '{"pkg": "Android'"'"'s audio server crashed 2 times in one start with them loaded", "other": "x"}\n' > $R/data/hmgapi/state/audio-effects-off.json
eng install $T/pkg --force
has "an update: the mod's effects on again, and says so" "pkg's audio effects are on again (the guard had turned them off" "$out"
check "... only that mod's" '{"other":"x"}' "$(tr -d ' \n' < $R/data/hmgapi/state/audio-effects-off.json)"

# the guard's crash count: a new audio server with the same zygote and a new crash dump is a crash
cat > $T/Guard.java <<'J'
package hmgapi.engine;
import java.io.File;
public class Guard {
    static void proc(String root, int pid, String cmd) throws Exception {
        new File(root + "/proc/" + pid).mkdirs();
        Engine.write(new File(root + "/proc/" + pid + "/cmdline"), cmd + "\0");
    }
    static void gone(String root, int pid) {
        new File(root + "/proc/" + pid + "/cmdline").delete(); new File(root + "/proc/" + pid).delete();
    }
    static void dump(String root, String name, int pid) throws Exception {
        new File(root + "/data/tombstones").mkdirs();
        Engine.write(new File(root + "/data/tombstones/" + name), "pid: " + pid + ", tid: " + pid + ", name: mediaserver  >>> /system/bin/mediaserver <<<\n");
    }
    public static void main(String[] a) throws Exception {
        String root = a[0];
        proc(root, 100, "zygote"); proc(root, 200, "/system/bin/mediaserver");
        AudioEffects.Watch w = new AudioEffects.Watch(root);
        System.out.println("first " + AudioEffects.crashed(root, w));
        gone(root, 200); proc(root, 201, "/system/bin/mediaserver");
        System.out.println("restart without a dump " + AudioEffects.crashed(root, w));
        dump(root, "tombstone_00", 201);
        gone(root, 201); proc(root, 202, "/system/bin/mediaserver");
        System.out.println("crash " + (AudioEffects.crashed(root, w) != null));
        proc(root, 101, "zygote"); gone(root, 100);
        dump(root, "tombstone_01", 202);
        gone(root, 202); proc(root, 203, "/system/bin/mediaserver");
        System.out.println("framework restart " + (AudioEffects.crashed(root, w) != null));
        // a dump of another process, or one that was there when the guard started: not this crash
        dump(root, "tombstone_02", 999);
        gone(root, 203); proc(root, 204, "/system/bin/mediaserver");
        System.out.println("someone else's dump " + AudioEffects.crashed(root, w));
        // from boot: no zygote yet (a crash loop can keep Android from starting it), still counted
        String r2 = root + "2";
        dump(r2, "tombstone_05", 300);   // an earlier start's dump of a process with the same pid
        proc(r2, 300, "/system/bin/mediaserver");
        AudioEffects.Watch early = new AudioEffects.Watch(r2);
        AudioEffects.crashed(r2, early);
        gone(r2, 300); proc(r2, 301, "/system/bin/mediaserver");
        System.out.println("an earlier start's dump " + AudioEffects.crashed(r2, early));
        dump(r2, "tombstone_06", 301);
        gone(r2, 301); proc(r2, 302, "/system/bin/mediaserver");
        System.out.println("crash before the zygote " + (AudioEffects.crashed(r2, early) != null));
        // a crash loop: the dump is written while the process dies and init restarts it seconds
        // later, after a look that saw no audio server; the clock may jump meanwhile
        String r3 = root + "3";
        proc(r3, 400, "zygote"); proc(r3, 500, "/system/bin/mediaserver");
        AudioEffects.Watch loop = new AudioEffects.Watch(r3);
        AudioEffects.crashed(r3, loop);
        dump(r3, "tombstone_00", 500);
        new File(r3 + "/data/tombstones/tombstone_00").setLastModified(1000);   // a boot clock's time
        gone(r3, 500);
        AudioEffects.crashed(r3, loop);   // a look with no audio server
        proc(r3, 501, "/system/bin/mediaserver");
        System.out.println("crash seen late " + (AudioEffects.crashed(r3, loop) != null));
        gone(r3, 501); proc(r3, 502, "/system/bin/mediaserver");
        System.out.println("the same dump again " + AudioEffects.crashed(r3, loop));
        System.out.println("toast ok: " + AudioEffects.toast(0));
        System.out.println("toast failed: " + AudioEffects.toast(3));
    }
}
J
javac --release 8 -nowarn -cp "$CP" -d "$CP" $T/Guard.java
G=$(java -cp "$CP" hmgapi.engine.Guard $T/g)
has "the first look only notes the processes" "first null" "$G"
has "a restart with no crash dump (asked for): not a crash" "restart without a dump null" "$G"
has "a new audio server with a crash dump: a crash" "crash true" "$G"
has "a crash that brought the framework down too (a new zygote): counted (the dump proves it)" "framework restart true" "$G"
has "a dump of another process: not counted" "someone else's dump null" "$G"
has "a dump from an earlier start (the same pid): not counted" "an earlier start's dump null" "$G"
has "a crash before the zygote starts: counted (the guard starts at boot)" "crash before the zygote true" "$G"
has "a crash loop's new process seen seconds after the dump: counted" "crash seen late true" "$G"
has "... the same dump never twice" "the same dump again null" "$G"
has "the toast says how they come back" "toast ok: HMG-API turned the mods' audio effects off" "$G"
has "... updating the mod" "Updating the mod turns its effects on again" "$G"
has "a failed rebuild: the toast says so, and what to do" "toast failed: HMG-API couldn't take the mods' audio effects out" "$G"

# after a crash: a frame in a mod's library turns that mod off at once; otherwise the count, which
# keeps early crashes across starts (a reset restarts the count per start)
GR=$T/gc
for m in moda modb; do
    mkdir -p $GR/data/hmgapi/mods/$m
    printf '{"id": "%s", "version": "1.0.0"}\n' $m > $GR/data/hmgapi/mods/$m/mod.json
    printf '{"changes": [{"type": "effects", "path": "/system/etc/audio_effects.conf", "stock": "any", "libraries": {"%s": "/system/lib/soundfx/lib%s.so"}, "effects": {}}]}\n' $m $m > $GR/data/hmgapi/mods/$m/patches.json
done
cat > $T/GuardCount.java <<'J'
package hmgapi.engine;
import java.io.File;
public class GuardCount {
    static File dump(String root, String name, String frame) throws Exception {
        new File(root + "/data/tombstones").mkdirs();
        File f = new File(root + "/data/tombstones/" + name);
        Engine.write(f, "pid: 5, tid: 5, name: mediaserver  >>> /system/bin/mediaserver <<<\nsignal 11 (SIGSEGV)\n\nbacktrace:\n"
                + "    #00  pc 00000412  /system/lib/libc.so (memcpy+20)\n    #01  pc 00001234  " + frame + "\n    #02  pc 00002000  /system/lib/libeffects.so\n\n"
                + "stack:\n    beb1e000  00000000  /system/lib/soundfx/libmodb.so\n");
        return f;
    }
    public static void main(String[] a) throws Exception {
        String root = a[0];
        Engine e = new Engine();
        System.out.println("frames " + AudioEffects.frames(Engine.read(dump(root, "t0", "/system/lib/soundfx/libmoda.so (create+8)"))));
        System.out.println("in moda's library: " + AudioEffects.afterCrash(e, "boot1", "c1", 400, dump(root, "t1", "/system/lib/soundfx/libmoda.so")));
        System.out.println("off now " + AudioEffects.off(e).keySet());
        new File(e.stateDir, AudioEffects.OFF).delete(); new File(e.stateDir, AudioEffects.GUARD).delete();
        File other = dump(root, "t2", "/system/lib/libaudioflinger.so");
        System.out.println("late, once: " + AudioEffects.afterCrash(e, "boot1", "c1", 400, other));
        System.out.println("late, twice in one start: " + AudioEffects.afterCrash(e, "boot1", "c1", 500, other));
        new File(e.stateDir, AudioEffects.OFF).delete(); new File(e.stateDir, AudioEffects.GUARD).delete();
        System.out.println("early, start 1: " + AudioEffects.afterCrash(e, "boot1", "c1", 40, other));
        System.out.println("early, start 2 (after a reset): " + AudioEffects.afterCrash(e, "boot2", "c1", 40, other));
        new File(e.stateDir, AudioEffects.OFF).delete(); new File(e.stateDir, AudioEffects.GUARD).delete();
        AudioEffects.afterCrash(e, "boot1", "c1", 40, other);
        AudioEffects.resetEarly(e, "boot1", "c1");
        System.out.println("the crash's own start doesn't reset it: " + AudioEffects.afterCrash(e, "boot2", "c1", 40, other));
        new File(e.stateDir, AudioEffects.OFF).delete(); new File(e.stateDir, AudioEffects.GUARD).delete();
        AudioEffects.afterCrash(e, "boot1", "c1", 40, other);
        AudioEffects.resetEarly(e, "boot2", "c1");   // start 2 ran 5 minutes with no crash
        System.out.println("a clean start in between: " + AudioEffects.afterCrash(e, "boot3", "c1", 40, other));
        new File(e.stateDir, AudioEffects.OFF).delete(); new File(e.stateDir, AudioEffects.GUARD).delete();
        AudioEffects.afterCrash(e, "boot1", "c1", 40, other);
        System.out.println("a new effects list starts over: " + AudioEffects.afterCrash(e, "boot2", "c2", 40, other));
    }
}
J
javac --release 8 -nowarn -cp "$CP" -d "$CP" $T/GuardCount.java
G=$(HMGAPI_ROOT=$GR HMGAPI_HOST=1 java -cp "$CP" hmgapi.engine.GuardCount $GR 2>&1)
has "the backtrace's libraries (the crashing thread's only, not the stack's)" "frames [/system/lib/libc.so, /system/lib/soundfx/libmoda.so, /system/lib/libeffects.so]" "$G"
has "a crash in a mod's library: that mod off at the first crash" "in moda's library: [moda]" "$G"
has "... only that mod" "off now [moda]" "$G"
has "a crash elsewhere, once, late: nothing off yet" "late, once: []" "$G"
has "... twice in one start: every mod's off" "late, twice in one start: [moda, modb]" "$G"
has "early crashes in two starts (a reset in between): off" "early, start 2 (after a reset): [moda, modb]" "$G"
has "... the start that crashed doesn't clear its own count" "the crash's own start doesn't reset it: [moda, modb]" "$G"
has "... a start that lasted with no crash clears it" "a clean start in between: []" "$G"
has "... and so does a new effects list" "a new effects list starts over: []" "$G"
exit $fail
