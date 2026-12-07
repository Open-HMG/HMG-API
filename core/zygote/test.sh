#!/bin/sh
# Off-car test of the zygote wrapper under qemu-arm (binfmt): argument passthrough,
# the preload switch and the boot guard.
set -e
cd "$(dirname "$0")"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/stock" <<'S'
#!/bin/sh
echo "ARGS:$*"
echo "PRELOAD:${LD_PRELOAD:-none}"
[ -n "$STAY" ] && sleep "$STAY"
exit 0
S
chmod +x "$T/stock"
: > "$T/lib.so"
mkdir -p "$T/hook"
echo 5e1d0c34-aaaa-4bbb-8ccc-000000000001 > "$T/boot_id"   # one kernel boot, until a test changes it
. ../../tools/env.sh
clang $ARM_STATIC -DGUARD_DELAY=1 -DSTOCK="\"$T/stock\"" -DSTOCKBAK="\"$T/bak\"" -DBAKDIRS=0 -DKMSG="\"$T/kmsg\"" -DHOOKDIR="\"$T/hook\"" -DHOOKLIB="\"$T/lib.so\"" -DHMGAPID="\"$T/hmgapid\"" -DBOOTID="\"$T/boot_id\"" \
  -o "$T/wrap" zygote.c
fail=0
check() {  # name, expected-substring, actual
    case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted '$2' in: $3"; fail=1 ;; esac
}
run() { : > "$T/kmsg"; LD_PRELOAD=old.so "$T/wrap" "$@" 2>/dev/null; }

out=$(run -Xzygote /system/bin --zygote --start-system-server)
check "passes arguments" "ARGS:-Xzygote /system/bin --zygote --start-system-server" "$out"
check "no enable file: keeps env" "PRELOAD:old.so" "$out"
check "kernel log line" "hmgapi-hook: zygote, exec $T/stock" "$(cat "$T/kmsg")"

touch "$T/hook/enable"
out=$(run --zygote)
check "enabled: preload set" "PRELOAD:$T/lib.so" "$out"
check "start counter" "1" "$(cat "$T/hook/starts")"
check "log says on" "hooks on, start 1" "$(cat "$T/kmsg")"

: > "$T/kmsg"; out=$(NO_ADDR_COMPAT_LAYOUT_FIXUP=1 LD_PRELOAD="$T/lib.so" "$T/wrap" --zygote 2>/dev/null)
check "re-exec: preload kept" "PRELOAD:$T/lib.so" "$out"
check "re-exec: not counted" "1" "$(cat "$T/hook/starts")"
check "re-exec: logged" "zygote (re-exec), exec" "$(cat "$T/kmsg")"

# hmgapid: started by every zygote start (not the re-exec, not other app_process runs)
printf '#!/bin/sh\necho "$*" >> %s/hmgapid.ran\n' "$T" > "$T/hmgapid"; chmod +x "$T/hmgapid"
run --zygote >/dev/null; sleep 0.3
check "zygote starts hmgapid daemon" "daemon" "$(cat "$T/hmgapid.ran" 2>/dev/null)"
check "... and logs it" ", hmgapid, exec" "$(cat "$T/kmsg")"
: > "$T/hmgapid.ran"
NO_ADDR_COMPAT_LAYOUT_FIXUP=1 "$T/wrap" --zygote >/dev/null 2>&1; "$T/wrap" /system/bin com.android.commands.am.Am >/dev/null 2>&1; sleep 0.3
check "re-exec and plain app_process don't" "" "$(cat "$T/hmgapid.ran")"
rm "$T/hmgapid" "$T/hmgapid.ran"
echo 1 > "$T/hook/starts"; echo "$(cat "$T/boot_id") 1" > "$T/hook/boot"   # one earlier start, in this boot

out=$(run /system/bin com.android.commands.am.Am)
check "not zygote: no preload" "PRELOAD:old.so" "$out"

run --zygote >/dev/null; run --zygote >/dev/null
out=$(run --zygote)
check "boot guard after 3 starts" "PRELOAD:old.so" "$out"
check "log says boot guard" "boot guard, starts=3" "$(cat "$T/kmsg")"

echo 0 > "$T/hook/starts"; rm -f "$T/hook/boot"; touch "$T/hook/disable"
out=$(run --zygote)
check "disable file" "PRELOAD:old.so" "$out"
rm "$T/hook/disable"; rm "$T/lib.so"
out=$(run --zygote)
check "missing lib" "hooks off (no $T/lib.so)" "$(cat "$T/kmsg")"

# boot guard reset by the watcher: zygote alive past GUARD_DELAY -> starts=0
: > "$T/lib.so"
echo 0 > "$T/hook/starts"; rm -f "$T/hook/boot"
: > "$T/kmsg"; STAY=3 LD_PRELOAD=old.so "$T/wrap" --zygote >/dev/null 2>&1 &
zp=$!
sleep 0.4
check "watcher: counted" "1" "$(cat "$T/hook/starts")"
sleep 1.4
check "watcher: reset while zygote alive" "0" "$(cat "$T/hook/starts")"
wait $zp
check "watcher: logged" "boot guard reset" "$(cat "$T/kmsg")"
check "watcher: this boot's count gone too" no "$([ -e "$T/hook/boot" ] && echo yes || echo no)"
echo 0 > "$T/hook/starts"

# the boot guard tells a crash loop (one kernel boot) from restarts (a new boot_id each)
id() { echo "5e1d0c34-aaaa-4bbb-8ccc-00000000000$1" > "$T/boot_id"; }
echo 0 > "$T/hook/starts"; rm -f "$T/hook/boot"; id 1
run --zygote >/dev/null; run --zygote >/dev/null; run --zygote >/dev/null
out=$(run --zygote)
check "crash loop in one boot: off after 3" "PRELOAD:old.so" "$out"
check "... logged with this boot's count" "boot guard, starts=3, this boot 3" "$(cat "$T/kmsg")"
check "... this boot's count kept" "5e1d0c34-aaaa-4bbb-8ccc-000000000001 4" "$(cat "$T/hook/boot")"
echo 0 > "$T/hook/starts"; rm -f "$T/hook/boot"
for n in 1 2 3 4 5 6; do id $n; out=$(run --zygote); done
check "6 short restarts (6 boots): hooks still on" "PRELOAD:$T/lib.so" "$out"
check "... logged as the first start of its boot" "hooks on, start 6 (this boot 1)" "$(cat "$T/kmsg")"
id 7; out=$(run --zygote)
check "the 7th in a row: off (a restart loop)" "PRELOAD:old.so" "$out"
check "... logged" "boot guard, starts=6, this boot 0" "$(cat "$T/kmsg")"
echo 0 > "$T/hook/starts"; rm -f "$T/hook/boot" "$T/boot_id"
run --zygote >/dev/null; run --zygote >/dev/null; run --zygote >/dev/null
out=$(run --zygote)
check "no boot_id: every start counts, off after 3 as before" "PRELOAD:old.so" "$out"
check "... no boot file written" no "$([ -e "$T/hook/boot" ] && echo yes || echo no)"
echo 0 > "$T/hook/starts"
: > "$T/kmsg"; STAY= LD_PRELOAD=old.so "$T/wrap" --zygote >/dev/null 2>&1
sleep 2
check "watcher: no reset after zygote died" "1" "$(cat "$T/hook/starts")"

# fallback to the install's stock backup (#397: stock copy gone; #400: it's a wrapper)
printf '#!/bin/sh\necho "BAK:$*"\n' > "$T/bak"; chmod +x "$T/bak"
cp "$T/stock" "$T/stock.good"; rm "$T/stock"
: > "$T/kmsg"; out=$("$T/wrap" --zygote 2>/dev/null)
check "stock gone: runs the backup" "BAK:--zygote" "$out"
check "... logged" "falling back to $T/bak" "$(cat "$T/kmsg")"
cp "$T/wrap" "$T/stock"
: > "$T/kmsg"; out=$("$T/wrap" --zygote 2>/dev/null)
check "stock is a wrapper: not run, backup instead" "BAK:--zygote" "$out"
check "... logged" "$T/stock is a wrapper or LivePatch script" "$(cat "$T/kmsg")"
printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec %s/wrap "$@"\n' "$T" > "$T/stock"; chmod +x "$T/stock"
out=$("$T/wrap" --zygote 2>/dev/null)
check "stock is LivePatch's script: backup instead" "BAK:--zygote" "$out"
: > "$T/stock"; chmod +x "$T/stock"
out=$("$T/wrap" --zygote 2>/dev/null)
check "stock empty (exec fails): backup instead" "BAK:--zygote" "$out"
printf 'short' > "$T/stock"; chmod 755 "$T/stock"   # cut short: no binary, not a script (#436)
: > "$T/kmsg"; out=$("$T/wrap" -Xzygote --zygote 2>/dev/null)
check "stock cut short (exec: wrong format): backup instead, same arguments" "BAK:-Xzygote --zygote" "$out"
cp "$T/stock.good" "$T/stock"
out=$("$T/wrap" --zygote 2>/dev/null)
check "stock fine: backup not used" "ARGS:--zygote" "$out"
rm "$T/stock"; cp "$T/wrap" "$T/bak"
: > "$T/kmsg"; set +e; out=$("$T/wrap" --zygote 2>/dev/null); rc=$?; set -e
check "backup is a wrapper too: not run, exits 127 (no loop)" "127" "$rc"
check "... logged" "$T/bak is a wrapper or LivePatch script" "$(cat "$T/kmsg")"
{ printf '\177ELF'; printf 'garbage'; } > "$T/bak"; chmod 600 "$T/bak"   # a backup that won't exec either (#436)
: > "$T/kmsg"; set +e; "$T/wrap" --zygote 2>/dev/null; rc=$?; set -e
check "backup won't exec either: exits 127" "127" "$rc"
check "... the backup's failure logged, with its errno" "exec $T/bak failed, errno 8" "$(cat "$T/kmsg")"
rm "$T/bak"
: > "$T/kmsg"; set +e; "$T/wrap" --zygote 2>/dev/null; rc=$?; set -e
check "exec failure exits 127" "127" "$rc"
check "exec failure logged" "failed, errno 2" "$(cat "$T/kmsg")"

# USB rescue: a known stock app_process from a stick becomes the backup. USBTEST reads $T/usb
# instead of mounting sticks (the mount, sys.boot.vbus and /dev/block need a head unit)
mkdir -p "$T/usb/HMGAPI-RESCUE" "$T/edge"
for n in 0 55 56 63 64 119 120 9492; do head -c $n /dev/urandom > "$T/edge/$n"; done
SUMS=$(md5sum < "$T/stock.good" | cut -c1-32)
for n in 0 55 56 63 64 119 120 9492; do SUMS="$SUMS,$(md5sum < "$T/edge/$n" | cut -c1-32)"; done
clang $ARM_STATIC -DUSBTEST -DUSBMNT="\"$T/usb\"" -DSTOCKSUMS="\"$SUMS\"" -DSTOCK="\"$T/stock\"" -DSTOCKBAK="\"$T/st/bak/app_process\"" -DBAKDIRS=2 \
  -DKMSG="\"$T/kmsg\"" -DHOOKDIR="\"$T/hook\"" -DHOOKLIB="\"$T/lib.so\"" -DHMGAPID="\"$T/hmgapid\"" -DBOOTID="\"$T/boot_id\"" \
  -o "$T/wrapu" zygote.c
urun() { : > "$T/kmsg"; set +e; out=$("$T/wrapu" "$@" 2>/dev/null); rc=$?; set -e; }
urun --zygote
check "USB: no stick file, nothing to run: 127" "127" "$rc"
printf '#!/bin/sh\necho NOT-STOCK\n' > "$T/usb/HMGAPI-RESCUE/app_process"
urun --zygote
check "USB: unknown file not used: 127" "127" "$rc"
check "... logged" "not a known stock build: not used" "$(cat "$T/kmsg")"
check "... no backup written" no "$([ -e "$T/st/bak/app_process" ] && echo yes || echo no)"
cp "$T/stock.good" "$T/usb/HMGAPI-RESCUE/app_process"
urun -Xzygote /system/bin --zygote
check "USB: known stock runs, same arguments" "ARGS:-Xzygote /system/bin --zygote" "$out"
check "... logged" "is now $T/st/bak/app_process" "$(cat "$T/kmsg")"
check "... it is the backup now (folders made)" "$(md5sum < "$T/stock.good")" "$(md5sum < "$T/st/bak/app_process")"
check "... any caller can run it (am, pm): folders 711, file 755" "711 711 755" "$(stat -c %a "$T/st" "$T/st/bak" "$T/st/bak/app_process" | xargs)"
rm "$T/usb/HMGAPI-RESCUE/app_process"
chmod 600 "$T/st/bak/app_process"; chmod 700 "$T/st/bak" "$T/st"   # as an older install left them
urun --zygote
check "USB: next start runs the backup, no stick needed" "ARGS:--zygote" "$out"
check "... root-only backup opened before running it" "711 711 755" "$(stat -c %a "$T/st" "$T/st/bak" "$T/st/bak/app_process" | xargs)"
cp "$T/wrapu" "$T/st/bak/app_process"; cp "$T/wrapu" "$T/usb/HMGAPI-RESCUE/app_process"
urun --zygote
check "USB: a wrapper on the stick is not stock: 127" "127" "$rc"
for n in 0 55 56 63 64 119 120 9492; do
    rm -f "$T/st/bak/app_process"; cp "$T/edge/$n" "$T/usb/HMGAPI-RESCUE/app_process"
    urun --zygote
    check "md5 matches md5sum, $n bytes" "known stock" "$(cat "$T/kmsg")"
done
exit $fail
