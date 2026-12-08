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
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 HMGAPI_ONEBIN=cvev_us \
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

# the guard runs while a mod's effects are on
eng publish-state
check "the audio effects guard runs" "hmgapi audioguard root android yes jar /system/framework/hmgapi-hook.jar hmgapi.engine.AudioEffects" \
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

# the guard's crash count: a new audio server with the same zygote and a new crash dump is a crash
cat > $T/Guard.java <<'J'
package hmgapi.engine;
import java.io.File;
public class Guard {
    static void proc(String root, int pid, String cmd) throws Exception {
        new File(root + "/proc/" + pid).mkdirs();
        Engine.write(new File(root + "/proc/" + pid + "/cmdline"), cmd + "\0");
    }
    public static void main(String[] a) throws Exception {
        String root = a[0];
        proc(root, 100, "zygote"); proc(root, 200, "/system/bin/mediaserver");
        long[] last = { 0, 0, 1000 };
        System.out.println("first " + AudioEffects.crashed(root, last, 2000));
        new File(root + "/proc/200").delete(); new File(root + "/proc/200/cmdline").delete();
        proc(root, 201, "/system/bin/mediaserver");
        System.out.println("restart without a dump " + AudioEffects.crashed(root, last, 3000));
        new File(root + "/data/tombstones").mkdirs();
        File t = new File(root + "/data/tombstones/tombstone_00");
        Engine.write(t, "pid: 201, tid: 201, name: mediaserver  >>> /system/bin/mediaserver <<<\n");
        proc(root, 202, "/system/bin/mediaserver");
        new File(root + "/proc/201/cmdline").delete(); new File(root + "/proc/201").delete();
        System.out.println("crash " + (AudioEffects.crashed(root, last, System.currentTimeMillis()) != null));
        proc(root, 101, "zygote"); new File(root + "/proc/100/cmdline").delete(); new File(root + "/proc/100").delete();
        proc(root, 203, "/system/bin/mediaserver"); new File(root + "/proc/202/cmdline").delete(); new File(root + "/proc/202").delete();
        Engine.write(new File(root + "/data/tombstones/tombstone_01"), ">>> /system/bin/mediaserver <<<\n");
        System.out.println("framework restart " + AudioEffects.crashed(root, last, System.currentTimeMillis()));
    }
}
J
javac --release 8 -nowarn -cp "$CP" -d "$CP" $T/Guard.java
G=$(java -cp "$CP" hmgapi.engine.Guard $T/g)
has "the first look only notes the processes" "first null" "$G"
has "a restart with no crash dump (asked for): not a crash" "restart without a dump null" "$G"
has "a new audio server with a crash dump: a crash" "crash true" "$G"
has "the framework restarting (a new zygote): not counted" "framework restart null" "$G"
exit $fail
