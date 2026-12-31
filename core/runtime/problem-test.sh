#!/bin/sh
# Off-car test of the problem log (engine problem record | stop, ProblemLog): a fake logcat
# with lines from allowlisted and other tags, a tombstone with raw memory and its process's
# log lines. What it keeps, what it must never keep (other apps' lines, addresses, numbers,
# phone ids, GPS positions, a dump's memory and log), and that stop ends a recording early.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root
D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }

mkdir -p "$D/mods/wireless/" "$R/system/bin" "$R/system/lib" "$R/data/tombstones" "$R/storage/usb0"
printf 'ro.build.product=ZZEV.USA.0000.V015.012.260507\nro.board.platform=tcc897x\n' > "$R/props.txt"
printf '{"id": "wireless", "version": "1.0", "hooks": {"native": {"libCarPlayUtils.so": ["recipes/x.recipe"], "libGone.so": []}}}' > "$D/mods/wireless/mod.json"
printf '{"changes": [{"type": "add", "path": "/system/lib/libleafiaaac.so", "src": "files/libleafiaaac.so"}, {"type": "prop", "key": "persist.x", "value": "1"}]}' > "$D/mods/wireless/patches.json"
printf 'stock bytes' > "$R/system/lib/libCarPlayUtils.so"
cat > "$R/system/bin/logcat" <<'EOF'
#!/bin/sh
cat <<'L'
--------- beginning of /dev/log/main
11-19 13:02:01.100  1151  1170 I TccCarPlay: audio stream start fmt=aac rate=44100
11-19 13:02:01.200  1151  1170 E LeafiaAAC: FDK from libstagefright_soft_aacdec.so: ok
11-19 13:02:01.300   900   920 I BluetoothPbapManager: contact Jane Doe +1 (555) 123-4567
11-19 13:02:01.400   900   921 D CarPlay_Session: iPhone 00008030-001A2B3C4D5E802E at 3c:22:fb:12:34:56
11-19 13:02:01.500   700   710 I ActivityManager: START u0 {act=android.intent.action.CALL dat=tel:5551234567}
11-19 13:02:01.600   700   710 I ActivityManager: Process com.daudio.app.dipo (pid 1151) has died
11-19 13:02:01.700   600   610 I Navi: position 37.774929, -122.419416
11-19 13:02:01.800  1151  1170 F libc: Fatal signal 11 (SIGSEGV) at 0x00000000 (code=1), thread 1170 (CarPlayAudio)
11-19 13:02:01.900  1151  1170 I AudioFlinger: route at 47.6062 -122.3321 vin KNAC0000000000000
11-19 13:02:02.000  1364  1866 I BTCMStateMachine: <BTCM> Bluetooth start disconnection to (Andr***, B0:EC:69:5B:E4:E2) by User Actions
11-19 13:02:02.100  2001  2001 I HMG-API : [hmgapi:wifi] home Wi-Fi joined Maple Street 12 at 10.1.4.20
11-19 13:02:02.200  2002  2002 W HMG-API : [hmgapi:net] refused by iptables: IPv4 filter HMGAPI_OUT -d 203.0.113.77 -j ACCEPT
L
# then stream until killed, like logcat
while :; do sleep 1; done
EOF
chmod +x "$R/system/bin/logcat"
cat > "$R/data/tombstones/tombstone_00" <<'EOF'
*** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***
Build fingerprint: 'tcc/tcc897x/tcc897x:4.4.2/KOT49H/1:user/release-keys'
pid: 1151, tid: 1170, name: CarPlayAudio  >>> com.daudio.app.dipo <<<
signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 00000000
    r0 00000000  r1 4f2a1000  r2 00000400  r3 00000000
backtrace:
    #00  pc 00004a10  /system/lib/libleafiaaac.so (LeafiaAudioConverterFillComplexBuffer+88)
    #01  pc 00012345  /system/lib/libCarPlayCore.so
stack:
         5f3e2a00  6a616e65  SECRETSTACK
memory near r1:
    4f2a1000 4a616e65 20446f65 Jane Doe SECRETMEM
code around pc:
    00004a00 e5901000 e3510000
memory map around fault addr 00000000:
    (no map below)
    40000000-40010000 r-x /system/lib/libleafiaaac.so
--- --- --- --- --- --- --- --- --- --- --- --- --- --- --- ---
pid: 1151, tid: 1180, name: Binder_1  >>> com.daudio.app.dipo <<<
backtrace:
    #00  pc 00021a3c  /system/lib/libc.so (__ioctl+8)
stack:
         5f3e2b00  SECRETSTACK2
--------- tail end of log /dev/log/main
11-19 13:01:59.000  1151  1151 I DiPOManager: caller Jane Doe SECRETLOG
EOF

# the home Wi-Fi keeper's log: its older file and the current one, with what a tool's error could carry
mkdir -p "$D/logs/hmgapi" "$D/wifi" "$R/data/misc/wifi"
printf 'network={\n\tssid="Maple Street 12"\n\tpsk="maple-secret-1"\n}\nnetwork={\n\tssid="Maple"\n\tpsk="x"\n}\n' > "$R/data/misc/wifi/wpa_supplicant.conf"
printf '2437\t-60\t[WPA2-PSK-CCMP][ESS]\tNeighbour_5G\n' > "$D/wifi/seen"
printf '12-28 11:19:52 older line: home Wi-Fi on\n' > "$D/logs/hmgapi/wifi.log.1"
cat > "$D/logs/hmgapi/wifi.log" <<'EOF'
12-28 11:23:12 home Wi-Fi on: the idle client joins again (the projection hotspot stays on tether: OK)
12-28 11:23:23 home Wi-Fi moved to channel 1: the projection hotspot follows from channel 36 (1 phone(s) drop for a moment)
12-28 11:23:30 the hotspot on tether is back: up: channel 1 (20 MHz); client COMPLETED 2412 MHz; subnet 192.168.77.0/24; gateway: 10.1.0.1
12-28 11:23:30 home Wi-Fi uses the same addresses as the hotspot (192.168.77.x), and moving the hotspot would keep Android Auto from connecting
12-28 11:23:31 a tool said: Line 4: bad network Maple Street 12 near Neighbour_5G, ssid="Hidden Net" psk="hidden-secret-9"
12-28 11:23:32 a tool said: joined 3c:22:fb:12:34:56 at fe80::3e22:fbff:fe12:3456 and 2001:db8:0:1:2:3:4:5
EOF

# HMG-API's log keeper: running, its file with a Wi-Fi keeper's warning and hmgapid's (in hmgapid.log already)
mkdir -p "$D/state"
printf 'hmgapi log running 321 0\n' > "$D/state/services.status"
cat > "$D/logs/hmgapi/log.log" <<'EOF'
11-19 13:00:01.000 W/HMG-API( 2001): [hmgapi:wifi] home Wi-Fi joined, but Maple Street 12 gave no address: the mods that asked have no internet through it
11-19 13:00:01.500 W/HMG-API( 2001): [hmgapi:wifi] projection hotspot on tether: not up yet, trying again in a minute (the car's client on for tether 11-19 13:00:01 ap2: couldn't start the hotspot on tether, using the car's own hotspot until the next restart)
11-19 13:00:02.000 W/HMG-API(  300): [hmgapi:daemon] uid 1234 (other) mods -> 13
11-19 13:00:03.000 I/HMG-API( 2001): [hmgapi:wifi] home Wi-Fi up
11-19 13:00:04.000 W/HMG-API( 2002): [hmgapi:net] refused by iptables: IPv4 filter HMGAPI_OUT -d 203.0.113.77 -d 192.168.0.9 -j ACCEPT
EOF
# many rules refused at every pass: each once, or they'd be all of the report's last 60
for n in 1 2 3; do for r in $(seq 1 25); do echo "11-19 13:00:0$((n + 4)).000 W/HMG-API( 2002): [hmgapi:net] refused by iptables: IPv4 filter HMGAPI_IN -p many$r"; done; done > "$D/logs/hmgapi/log.log.1"
# hmgapid's own log: what it gives logcat as a warning (its log_warns), and what it gives as info
cat > "$D/hmgapid.log" <<'EOF'
1765000000 hmgapid 2.0 started, pid 400
1765000001 boot: can't run boot.sh
1765000002 service exited, code demo/web 1
1765000003 service keeps exiting, given up demo/web
1765000004 uid 10050 (other) mods -> 13
1765000005 uid 10050 (other) mods -> 13
1765000006 uid 10060 (app) wifi -> 1
1765000007 uid 0 (root) engine -> 137
1765000008 uid 0 (root) engine -> 3
1765000009 uid 1000 (system) ap2 -> 1 (the Wi-Fi keeper isn't set up)
1765000010 uid 10060 (app) wifi -> 1 (home Wi-Fi is off)
1765000011 uid 0 (root) disable -> 0
1765000012 service stopped, code demo/web 143
1765000013 service exited, code demo/once 0
1765000014 service started, pid failover/web 512
1765000015 mod disabled: failover
EOF

# a short recording that runs to its time limit
set +e
out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem record --crash-dumps --usb --seconds 2 2>&1); rc=$?
set -e
check "record runs" 0 $rc
has "file named for the car" "problem: problem-zzev-usa-260507-" "$out"
has "count of kept lines" "kept: 9 of 13 log lines" "$out"
has "logcat columns left as they are" "11-19 13:02:01.100  1151  1170 I TccCarPlay:" "$(cat "$D"/public/reports/problem-*.txt)"
has "ended by the time limit" "ended by time limit (2 s)" "$out"
has "saved on the USB stick" "usb: /storage/usb0/HMG-API reports/problem-" "$out"
f=$(cat "$D"/public/reports/problem-*.txt)
check "same file on the stick" "$f" "$(cat "$R/storage/usb0/HMG-API reports"/problem-*.txt)"
has "unit" "model=ZZEV region=USA firmware=260507 platform=tcc897x" "$f"
has "CarPlay line kept" "TccCarPlay: audio stream start fmt=aac" "$f"
has "the Wi-Fi keeper's line in HMG-API's tag kept, without the network's name or address" "I HMG-API : [hmgapi:wifi] home Wi-Fi joined [network] at [removed]" "$f"
has "errors: the Wi-Fi keeper's warning, without the network's name" "[hmgapi:wifi] home Wi-Fi joined, but [network] gave no address" "$f"
hasnt "... not hmgapid's lines twice (its own file has them)" "[hmgapi:daemon]" "$f"
has "the network keeper's line: no public address" "W HMG-API : [hmgapi:net] refused by iptables: IPv4 filter HMGAPI_OUT -d 203.0.x.x -j ACCEPT" "$f"
has "errors: the same" "[hmgapi:net] refused by iptables: IPv4 filter HMGAPI_OUT -d 203.0.x.x -d 192.168.0.9 -j ACCEPT" "$f"
er=$(printf '%s\n' "$f" | sed -n '/^== HMG-API errors/,/^== /p')
check "errors: each of many refused rules once" 25 "$(printf '%s\n' "$er" | grep -c 'HMGAPI_IN -p many')"
for l in "boot: can't run boot.sh" "service exited, code demo/web 1" "service keeps exiting, given up demo/web" \
    "uid 10050 (other) mods -> 13" "uid 10060 (app) wifi -> 1" "uid 0 (root) engine -> 137"; do
    check "errors: hmgapid's warning, once ($l)" "[removed] $l" "$(printf '%s\n' "$er" | grep -F "$l")"
done
for l in "started, pid 400" "engine -> 3" "ap2 -> 1" "(home Wi-Fi is off)" "disable -> 0" "143" "demo/once" "failover"; do hasnt "errors: not hmgapid's info ($l)" "$l" "$er"; done
check "hmgapid and the report call the same lines warnings (log_bad, DAEMON_BAD)" "$(sed -n 's/^static const char \*const log_bad\[\] = { \(.*\), 0 };/\1/p' core/hmgapid/hmgapid.c)" \
    "$(sed -n 's/^ *static final String\[\] DAEMON_BAD = { \(.*\) };/\1/p' core/runtime/java/hmgapi/engine/Report.java)"
# the Car Report (public) has the same lines, with nothing to say when home Wi-Fi was near
HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine report > /dev/null 2>&1 || true
cr=$(cat "$D"/public/reports/car-report-*.json)
has "Car Report: hmgapid's warnings" "[removed] service keeps exiting, given up demo/web" "$cr"
has "... the Wi-Fi keeper's, with no date or time" '"W/HMG-API( 2001): [hmgapi:wifi] home Wi-Fi joined, but [network] gave no address' "$cr"
has "... nor with one in the middle (a line that quotes another)" "(the car's client on for tether ap2: couldn't start the hotspot on tether, using" "$cr"
check "... nor the network keeper's, nor a home Wi-Fi request's" "" "$(printf '%s' "$cr" | grep -oE '17650000|11-19|13:00:0[14]' || true)"
hasnt "... no public address" "203.0.113" "$cr"
rm -f "$D"/public/reports/car-report-*
has "... the log keeper's state" "log keeper: running; its file 1 KB, last written " "$f"
has "converter line kept" "LeafiaAAC: FDK from" "$f"
has "native crash line kept" "F libc: Fatal signal 11" "$f"
has "ActivityManager: process death kept" "com.daudio.app.dipo (pid 1151) has died" "$f"
hasnt "ActivityManager: intents left out" "act=android.intent.action.CALL" "$f"
hasnt "other apps left out (contacts)" "Jane Doe" "$f"
hasnt "other apps left out (navigation)" "122.419416" "$f"
has "kept tags counted" "  CarPlay_Session: 1" "$f"
has "Bluetooth manager line kept" "BTCMStateMachine: <BTCM> Bluetooth start disconnection to" "$f"
hasnt "Bluetooth manager line: no address" "5B:E4:E2" "$f"
hasnt "no Bluetooth address" "3c:22:fb" "$f"
hasnt "no iPhone UDID" "001A2B3C4D5E802E" "$f"
hasnt "no GPS position in a kept line" "47.6062" "$f"
hasnt "no VIN" "KNAC0000000000000" "$f"
has "home Wi-Fi's log: its lines, times kept" "12-28 11:23:23 home Wi-Fi moved to channel 1: the projection hotspot follows from channel 36" "$f"
has "... the older file's before them" "12-28 11:19:52 older line" "$f"
has "... channels and frequencies readable" "client COMPLETED 2412 MHz; subnet [removed]; gateway: [removed]" "$f"
hasnt "... no saved network's name" "Maple" "$f"
hasnt "... nor one seen" "Neighbour" "$f"
hasnt "... nor any other after ssid=" "Hidden Net" "$f"
hasnt "... no key" "secret" "$(printf '%s' "$f" | tr 'A-Z' 'a-z')"
hasnt "... no IPv4 address" "192.168.77" "$f"
has "... nor its first three parts" "the same addresses as the hotspot ([removed]), and moving" "$f"
has "... the app's page lists that log among what's always in the file" "The end of the home Wi-Fi log" "$(cat core/app/java/hmgapi/app/ProblemPage.java)"
hasnt "... no IPv6 address" "fbff:fe12" "$f"
hasnt "... however it's written" "2001:db8" "$f"
has "mod listed" "wireless 1.0 (on)" "$f"
has "patched library's md5" "libCarPlayUtils.so $(printf 'stock bytes' | md5sum | cut -c1-32)" "$f"
has "absent library" "libGone.so absent" "$f"
has "dump: crashed process" "name: CarPlayAudio  >>> com.daudio.app.dipo <<<" "$f"
has "dump: signal" "signal 11 (SIGSEGV), code 1 (SEGV_MAPERR)" "$f"
has "dump: registers" "r0 00000000  r1 4f2a1000" "$f"
has "dump: backtrace" "LeafiaAudioConverterFillComplexBuffer+88" "$f"
has "dump: other threads' backtraces" "__ioctl+8" "$f"
has "dump: map near the fault" "40000000-40010000 r-x /system/lib/libleafiaaac.so" "$f"
hasnt "dump: no stack" "SECRETSTACK" "$f"
hasnt "dump: no memory near registers" "SECRETMEM" "$f"
hasnt "dump: no code bytes" "e5901000" "$f"
hasnt "dump: no log lines" "SECRETLOG" "$f"

# collect only, with Android's crash reports, the kernel log and HMG-API's state
mkdir -p "$R/data/system/dropbox" "$D/hook"
cat > "$R/data/system/dropbox/system_server_crash@1795114800000.txt" <<'X'
Process: system_server
Build: tcc/tcc897x/tcc897x:4.4.2/KOT49H/1:user/release-keys

java.lang.NullPointerException: hotspot for Jane Doe +1 555 123 4567
	at com.android.server.wifi.WifiApService.start(WifiApService.java:120)
	at hmgapi.hook.ProjectionAp.before(ProjectionAp.java:42)
X
printf 'Process: com.daudio.app.dipo\n\njava.lang.IllegalStateException: older\n\tat com.daudio.app.dipo.X.y(X.java:1)\n' | gzip > "$R/data/system/dropbox/system_app_crash@1795114700000.txt.gz"
printf 'Process: com.android.settings\nSubject: Input dispatching timed out\n' > "$R/data/system/dropbox/system_app_anr@1795114600000.txt"
cp "$R/data/tombstones/tombstone_00" "$R/data/system/dropbox/system_app_native_crash@1795114500000.txt"
printf 'unrelated' > "$R/data/system/dropbox/event_data@1795114400000.txt"
printf '3\n' > "$D/hook/starts"; printf 'boot 3 3\n' > "$D/hook/tripped"; : > "$D/hook/enable"
cat > "$R/system/bin/dmesg" <<'X'
#!/bin/sh
echo "<6>[   10.1] hmgapi-hook: zygote pid 120, hooks on, start 3"
echo "<6>[   41.7] hmgapi-hook: zygote pid 340, hooks off (boot guard, starts=3)"
echo "<6>[   50.2] usb 1-1: SerialNumber: 0123456789ABCDEF"
echo "<6>[   51.0] wlan0: associated with 3c:22:fb:12:34:56"
X
chmod +x "$R/system/bin/dmesg"
rm -f "$D"/public/reports/problem-*
start=$(date +%s)
out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem record --no-log --crash-reports --kernel 2>&1)
check "collect only: at once" yes "$([ $(( $(date +%s) - start )) -lt 20 ] && echo yes || echo no)"
has "collect only: said so" "kept: no log lines (collected only)" "$out"
f=$(cat "$D"/public/reports/problem-*.txt)
hasnt "collect only: no log section" "== Log (" "$f"
has "state: boot guard" "hook/starts: 3" "$f"
has "state: explained" "boot guard: tripped" "$f"
has "state: why" "Android had to start again 3 times in one boot" "$f"
has "state: HMG-API's kernel lines" "hooks off (boot guard, starts=3)" "$f"
has "mods: the files it adds, absent here" "adds /system/lib/libleafiaaac.so absent" "$f"
has "reports: counted by type" "system_server_crash=1" "$f"
has "reports: system_server's stack" "at com.android.server.wifi.WifiApService.start(WifiApService.java:120)" "$f"
has "reports: gzipped one read" "java.lang.IllegalStateException: older" "$f"
has "reports: freezes" "Input dispatching timed out" "$f"
has "reports: native crash trimmed like a dump" "LeafiaAudioConverterFillComplexBuffer+88" "$f"
hasnt "reports: native crash's memory dropped" "SECRETMEM" "$f"
hasnt "reports: other dropbox kinds left out" "unrelated" "$f"
hasnt "reports: scrubbed (phone number)" "555 123 4567" "$f"
has "kernel log: kept" "wlan0: associated" "$f"
hasnt "kernel log: no MAC" "3c:22:fb" "$f"
hasnt "kernel log: no USB serial" "0123456789ABCDEF" "$f"

# by default (no options): HMG-API's state yes, reports and the whole kernel log no
rm -f "$D"/public/reports/problem-*
HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem record --no-log > /dev/null 2>&1
f=$(cat "$D"/public/reports/problem-*.txt)
has "default: HMG-API's kernel lines" "hmgapi-hook: zygote pid 340" "$f"
hasnt "default: no crash reports" "WifiApService" "$f"
hasnt "default: no other kernel lines" "wlan0: associated" "$f"
has "default: said so" "crash reports: not included" "$f"

# engine boot-guard: what the app shows when its hooks aren't running, and the owner's reset
eng() { HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1; }
mkdir -p "$R/proc/sys/kernel/random"; echo 5e1d0c34-aaaa-4bbb-8ccc-000000000009 > "$R/proc/sys/kernel/random/boot_id"
echo "5e1d0c34-aaaa-4bbb-8ccc-000000000009 4" > "$D/hook/boot"
out=$(eng boot-guard)
has "boot-guard: tripped" "boot guard: tripped" "$out"
has "boot-guard: why, for the owner" "why: Android had to start again 3 times in one boot" "$out"
has "boot-guard: this boot's starts (by the current boot_id)" "starts this boot: 4" "$out"
printf 'row 6 0\n' > "$D/hook/tripped"
has "boot-guard: the other limit" "6 starts in a row with HMG-API's hooks didn't get to the home screen" "$(eng boot-guard)"
out=$(eng boot-guard reset)
has "boot-guard reset: said" "reset: hooks on again from the next restart" "$out"
has "... ok now" "boot guard: ok" "$out"
check "... starts 0, boot and tripped gone" "0 no no" "$(cat "$D/hook/starts") $([ -e "$D/hook/boot" ] && echo yes || echo no) $([ -e "$D/hook/tripped" ] && echo yes || echo no)"
printf '7\n' > "$D/hook/starts"
has "boot-guard: 6 in a row not yet tripped by the wrapper counts as tripped" "boot guard: tripped" "$(eng boot-guard)"
# a count the zygote wrapper can't read (empty, zeros, garbled) keeps the hooks off at every start: its own state
for c in empty zeros garbled space; do
    case $c in empty) : ;; zeros) printf '\000\000' ;; garbled) echo x3 ;; space) echo ' 0' ;; esac > "$D/hook/starts"
    out=$(eng boot-guard)
    has "boot-guard: hook/starts $c: unreadable, not ok" "boot guard: unreadable" "$out"
    has "... why, for the owner" "why: HMG-API can't read its count of failed starts" "$out"
    has "... and the count says so" "starts in a row that didn't boot: can't be read" "$out"
done
printf 'row 6 0\n' > "$D/hook/tripped"
has "boot-guard: tripped wins over an unreadable count" "boot guard: tripped" "$(eng boot-guard)"
out=$(eng boot-guard reset)
has "boot-guard reset: an unreadable count is ok again" "boot guard: ok" "$out"
check "... and 0" "0" "$(cat "$D/hook/starts")"
rm -f "$D/hook/starts"
has "boot-guard: no count yet is ok (the wrapper counts it as 0)" "boot guard: ok" "$(eng boot-guard)"
rm -rf "$R/proc"
rm -rf "$R/data/system/dropbox" "$D/hook" "$R/system/bin/dmesg"

# without --crash-dumps: none
rm -f "$D"/public/reports/problem-*
out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem record --seconds 1 2>&1)
f=$(cat "$D"/public/reports/problem-*.txt)
has "dumps off: said so" "crash dumps: not included" "$f"
hasnt "dumps off: no dump" "CarPlayAudio  >>>" "$f"

# public/reports keeps the newest 3 problem logs (each up to 16 MB); Car Reports aren't counted
P=$D/public/reports
for i in 1 2 3; do echo old > $P/problem-zzev-usa-260507-2026010$i-1200.txt; touch -t 2026010${i}1200 $P/problem-zzev-usa-260507-2026010$i-1200.txt; done
echo car > $P/car-report-zzev-usa-260507-20260101-1200.json; touch -t 202601010000 $P/car-report-zzev-usa-260507-20260101-1200.json
out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem record --no-log 2>&1)
check "the newest 3 problem logs kept" 3 "$(ls $P/problem-*.txt | wc -l | tr -d ' ')"
check "... the oldest two went" "no no yes" "$([ -e $P/problem-zzev-usa-260507-20260101-1200.txt ] && echo yes || echo no) $([ -e $P/problem-zzev-usa-260507-20260102-1200.txt ] && echo yes || echo no) $([ -e $P/problem-zzev-usa-260507-20260103-1200.txt ] && echo yes || echo no)"
has "... said" "removed: 2 older problem log(s) (the newest 3 are kept)" "$out"
check "... a Car Report isn't a problem log" yes "$([ -e $P/car-report-zzev-usa-260507-20260101-1200.json ] && echo yes || echo no)"
rm -f $P/car-report-*

# the engine lock (one run at a time: another run holds it here) holds up neither a recording nor its stop
mkdir -p "$D/state"
python3 -I -c 'import fcntl,sys,time; f=open(sys.argv[1],"a+"); fcntl.lockf(f,fcntl.LOCK_EX); time.sleep(40)' "$D/state/engine.lock" &
holder=$!
sleep 1
# stop ends a long recording early
rm -f "$D"/public/reports/problem-*
start=$(date +%s)
HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem record --seconds 60 > "$T/long.out" 2>&1 &
bg=$!
sleep 3
HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 java -cp "$CP" hmgapi.engine.Engine problem stop > /dev/null 2>&1
wait $bg
took=$(( $(date +%s) - start ))
has "stop: ended by stop" "ended by stopped" "$(cat "$T/long.out")"
[ $took -lt 30 ] && echo "ok    stop: ended early (${took} s)" || { echo "FAIL  stop: took ${took} s"; fail=1; }
check "stop: its flag cleared" "no" "$([ -e "$D/state/problem.stop" ] && echo yes || echo no)"
kill $holder 2>/dev/null; wait $holder 2>/dev/null || true

set +e
HMGAPI_ROOT=$R HMGAPI_HOST=1 java -cp "$CP" hmgapi.engine.Engine problem > /dev/null 2>&1; rc=$?
set -e
check "no subcommand: usage" 2 $rc

[ $fail = 0 ] && echo "problem: all ok" || { echo "problem: FAILED"; exit 1; }
