#!/system/bin/sh
# NEMESIS preuninstall (full root, a child of the nemesis process). NEMESIS runs it
# for an uninstall and also before an update: its update runs the old package's
# preuninstall with the new package already staged in
# /data/local/tmp/nemesis/stage/hmgapi (native/pkg.c cmd_install). An update keeps
# HMG-API installed: the new postinstall updates it in place, mods and all.
# Only an HMG-API package in the stage counts, and never when the nemesis command
# that runs this is an uninstall: a stage left by an interrupted install mustn't
# turn an uninstall into nothing. A failure here keeps NEMESIS's package (exit 5).
# HMG-API's NEMESIS sync (HMGAPI_NEMESIS_SYNC=1) unlists or re-lists only: HMG-API did (or
# keeps) the real work. Otherwise this uninstalls HMG-API, if it's installed
# (installed.txt: uninstall.sh stays in /data/hmgapi after an uninstall).
umask 077
if [ "$HMGAPI_NEMESIS_SYNC" = 1 ]; then echo "HMG-API's NEMESIS sync: list only, nothing uninstalled"; exit 0; fi
STAGE=${ROOT:-}/data/local/tmp/nemesis/stage/hmgapi
caller=$(cat /proc/$PPID/cmdline 2>/dev/null)
case $caller in
    *uninstall*) ;;
    *)
        if grep -q '^id=hmgapi$' "$STAGE/NEMESIS.data" 2>/dev/null; then
            echo "update: HMG-API stays installed, the new package updates it"
            exit 0
        fi ;;
esac
export HMGAPI_FROM_NEMESIS=1   # uninstall.sh: NEMESIS is unlisting it already, no NEMESIS sync
if [ -f "${ROOT:-}/data/hmgapi/installed.txt" ] && [ -f "${ROOT:-}/data/hmgapi/uninstall.sh" ]; then
    # Prefer this package's recovery code, including the LivePatch remount fix.
    [ -f ./payload/uninstall.sh ] && exec sh ./payload/uninstall.sh
    exec sh "${ROOT:-}/data/hmgapi/uninstall.sh"
fi
# #477: copying the hook library failed after hmgapid and lpatch were installed,
# before installed.txt and the on-unit uninstaller existed. Use the package's
# uninstaller: it validates the stock binary before touching /system and keeps
# NEMESIS's zygote script. A failure must keep the package listed for recovery.
if [ -e "${ROOT:-}/system/bin/hmgapid" ] || [ -e "${ROOT:-}/system/bin/lpatch" ] \
    || [ -e "${ROOT:-}/system/bin/app_process.hmgapi-stock" ] \
    || [ -f "${ROOT:-}/data/hmgapi/installed.txt" ]; then
    if [ -f ./payload/uninstall.sh ] && [ -s "${ROOT:-}/data/hmgapi/stock/system/bin/app_process" ]; then
        echo "HMG-API's install is incomplete: removing it with the package's uninstaller"
        exec sh ./payload/uninstall.sh
    fi
    echo "HMG-API files remain, but the recovery uninstaller or stock backup is missing. Nothing was removed. See https://github.com/Open-HMG/HMG-API/issues/477"
    exit 1
fi
echo "HMG-API isn't installed"
exit 0
