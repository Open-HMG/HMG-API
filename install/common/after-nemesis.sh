#!/system/bin/sh
# HMG-API after NEMESIS: once NEMESIS is gone from a unit that had both (the owner's Wipe NEMESIS
# in NEMESIS Manager), HMG-API checks its own state at the next start and says so in the app.
# HMG-API never removes NEMESIS and never fixes what NEMESIS leaves behind: it names it.
# Run by boot.sh after hook-check.sh (which puts HMG-API's boot line back first). While NEMESIS
# is on the unit it only remembers that (state/nemesis.seen; install.sh marks it too).
# Writes /data/hmgapi/public/after-nemesis for the app: "when <date>", "result ok|problems",
# then one line per finding: "ok <text>", "problem <text>" (HMG-API's own state isn't right),
# "leftover <text>" (something NEMESIS left that changes how the unit starts: NEMESIS's to remove),
# "note <text>" (left behind but harmless, or worth knowing).
# Everything right: it runs no more (the mark goes). Anything not: checked again at every start.
# ROOT prefixes every path, for off-car tests only.
exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-   # hmgapid waits for its pipe to close: don't hold it
umask 077
ROOT=${ROOT:-}
D=$ROOT/data/hmgapi
[ -f "$D/installed.txt" ] && [ -f "$D/lib.sh" ] || exit 0
. "$D/lib.sh"
SEEN=$D/state/nemesis.seen
OUT=$D/public/after-nemesis

# NEMESIS still there (its binary or its app): remember it, nothing to check yet
if [ -e "$ROOT/system/xbin/nemesis" ] || [ -e "$ROOT/system/app/NEMESIS.apk" ]; then
    mkdir -p "$D/state" && : > "$SEEN"
    exit 0
fi
[ -f "$SEEN" ] || exit 0

n=0 fix=0 found=
add() { found="$found
$1 $2"; }
ok() { add ok "$1"; }
problem() { add problem "$1"; n=$((n + 1)); fix=$((fix + 1)); }
leftover() { add leftover "$1"; n=$((n + 1)); }   # NEMESIS's to remove: shown, but no reason to look again
note() { add note "$1"; }

# 1. app_process: HMG-API's wrapper, with a stock binary behind it
w=
for f in $(zygote_files); do is_wrapper "$ROOT$f" && w=$f; done
if [ -n "$w" ]; then ok "app_process: HMG-API's wrapper ($w)"
else problem "app_process isn't HMG-API's wrapper, so HMG-API's hooks don't start. Install HMG-API again with the USB stick."; fi
K=$ROOT/system/bin/app_process.hmgapi-stock
s=$(sum "$K") known=
[ -n "$s" ] && while read m label; do [ "$m" = "$s" ] && known=$label; done < "$D/stock.txt"
if [ -n "$known" ]; then ok "app_process.hmgapi-stock: the stock binary ($known)"
else problem "app_process.hmgapi-stock isn't a stock binary HMG-API knows, so Android may not start after an uninstall. Please open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose with this line."; fi
nemesis_livepatch && leftover "NEMESIS's LivePatch script is still at /system/bin/app_process (it runs app_process.real)"
[ -f "$ROOT/system/bin/app_process.real" ] && ! nemesis_livepatch \
    && note "/system/bin/app_process.real is still there (NEMESIS LivePatch's; nothing runs it now)"

# 2. HMG-API's boot line in both boot scripts
for f in /system/etc/install-recovery.sh /system/etc/qb_runtime.sh; do
    if grep -q "^$HOOK_BEGIN" "$ROOT$f" 2>/dev/null; then ok "boot line in $f"
    else problem "HMG-API's boot line is missing from $f. HMG-API still starts from the other one; see install.log."; fi
done

# 3. HMG-API's files in /system, as installed (app_process is checked above)
bad=
while read k m f; do
    [ "$k" = file ] && [ "$f" != /system/bin/app_process ] || continue
    [ "$(sum "$ROOT$f")" = "$m" ] || bad="$bad $f"
done < "$D/installed.txt"
if [ -z "$bad" ]; then ok "HMG-API's files in /system, as installed"
else problem "changed or missing since HMG-API installed them:$bad. Install HMG-API again with the USB stick."; fi

# 4. the hooks
if [ -f "$D/hook/disable" ]; then note "hooks are switched off (the owner's switch in the HMG-API app)"
elif [ -f "$D/hook/enable" ]; then ok "hooks on"
else problem "hooks are off (the boot guard, after starts that failed): the HMG-API app says why"; fi

# 5. what NEMESIS left that does nothing now (named, not touched): its boot lines check for its
# binary first
[ -d "$ROOT/data/nemesis" ] && note "/data/nemesis is still there (NEMESIS's data folder)"
grep -q NEMESIS_QB_HOOK "$ROOT/system/etc/qb_runtime.sh" 2>/dev/null && note "NEMESIS's boot hook is still in /system/etc/qb_runtime.sh (it does nothing without NEMESIS)"
grep -q -i -e 'nemesis watchdog' -e 'xbin/nemesis' "$ROOT/system/etc/install-recovery.sh" 2>/dev/null \
    && note "NEMESIS's lines are still in /system/etc/install-recovery.sh (they do nothing without NEMESIS)"

# 6. SELinux, which NEMESIS may have kept Permissive
[ "$(getenforce 2>/dev/null)" = Enforcing ] \
    && note "SELinux is Enforcing (NEMESIS may have kept it Permissive). If HMG-API's hooks stop working, send a Car Report."

if [ $n = 0 ]; then result=ok; else result=problems; fi
mkdir -p "$D/public" && chmod 755 "$D/public"
{ echo "when $(date)"; echo "result $result"; echo "${found#?}"; } > "$OUT.new" && chmod 644 "$OUT.new" && mv "$OUT.new" "$OUT"
echo "$(date) after NEMESIS: $result ($n to look at)" >> "$D/install.log" 2>/dev/null
# checked again at the next start only while HMG-API's own state isn't right (a problem): the
# owner's switch is a note, and what NEMESIS left is NEMESIS's, so neither keeps it running.
# The result file stays for the app either way.
[ $fix = 0 ] && rm -f "$SEEN"
exit 0
