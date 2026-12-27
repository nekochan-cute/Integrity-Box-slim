#!/system/bin/sh
# Load the ROM's Device RKP (DuckRkp) keybox into Tricky Store.
MODPATH="${0%/*}"
BOX=/data/adb/Box-Brain
TS=/data/adb/tricky_store
RKP=/data/system/duck_rkp.xml
WAIT=120

if [ ! -s "$RKP" ] && [ ! -x /vendor/bin/duck_rkp ] &&
   ! service list 2>/dev/null | grep -q 'vendor.evo.duckrkp'; then
    echo "Device RKP is not available on this ROM" >&2
    exit 1
fi

if command -v settings >/dev/null 2>&1; then
    IMPORTED=$(settings --user 0 get secure spoof_trickystore_keybox 2>/dev/null)
    case "$IMPORTED" in
        ''|null) ;;
        *)
            echo "Remove the keybox imported in Settings before using Device RKP" >&2
            exit 1
            ;;
    esac
fi

if [ ! -s "$RKP" ]; then
    command -v settings >/dev/null 2>&1 || {
        echo "Settings command is unavailable" >&2
        exit 1
    }
    MASTER=$(settings --user 0 get system spoof_trickystore_enabled 2>/dev/null)
    PROP=$(getprop ro.crdroid.spoof.trickystore 2>/dev/null)
    if [ "$MASTER" = "0" ] ||
       { [ "$MASTER" != "1" ] && { [ "$PROP" = "0" ] || [ "$PROP" = "false" ]; }; }; then
        echo "Enable Tricky Store spoofing in ROM Settings before using Device RKP" >&2
        exit 1
    fi
    CUR=$(settings --user 0 get secure spoof_duck_rkp_enabled 2>/dev/null)
    if [ "$CUR" != "1" ]; then
        settings --user 0 put secure spoof_duck_rkp_enabled 1 >/dev/null 2>&1 || {
            echo "Could not enable Device RKP in ROM Settings" >&2
            exit 1
        }
    fi
    echo "Waiting for Device RKP provisioning (up to ${WAIT}s) ..."
    ELAPSED=0
    while [ ! -s "$RKP" ]; do
        if [ "$ELAPSED" -ge "$WAIT" ]; then
            echo "Device RKP provisioning did not finish; open Settings, Device RKP and provision" >&2
            exit 1
        fi
        sleep 2
        ELAPSED=$((ELAPSED + 2))
        [ $((ELAPSED % 10)) -eq 0 ] && echo "Waiting for Device RKP ... ${ELAPSED}s"
    done
fi

grep -q '</AndroidAttestation>' "$RKP" &&
    grep -q '<Key algorithm=' "$RKP" &&
    grep -q 'BEGIN CERTIFICATE' "$RKP" &&
    grep -q 'BEGIN PRIVATE KEY' "$RKP" || {
    echo "Device RKP keybox is missing a usable key" >&2
    exit 1
}

mkdir -p "$BOX" "$TS" || exit 1
touch "$BOX/keep-keybox" || exit 1
if cmp -s "$RKP" "$TS/keybox.xml"; then
    echo "Device RKP keybox is already loaded"
    exit 0
fi
if [ -f "$TS/keybox.xml" ] && [ ! -f "$TS/keybox.xml.bak" ]; then
    cp -f "$TS/keybox.xml" "$TS/keybox.xml.bak" || exit 1
fi
T=$(mktemp /data/local/tmp/ibrkp.XXXXXX) || exit 1
trap 'rm -f "$T"' EXIT
cp -f "$RKP" "$T" || exit 1
cp -f "$T" "$TS/keybox.xml" || exit 1
chmod 644 "$TS/keybox.xml" || exit 1
rm -rf "$TS/key_db/"* "$TS/persistent_keys/"* 2>/dev/null || true
sh "$MODPATH/killpi.sh" >/dev/null 2>&1 || true
echo "Device RKP keybox loaded"
