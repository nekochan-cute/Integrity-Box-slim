MODPATH="${0%/*}"
BOX=/data/adb/Box-Brain
TS=/data/adb/tricky_store
KEYBOX_URL=https://github.com/MeowDump/Integrity-Box/releases/download/archive/Megatron
# --auto: daily update, only restarts Play Services when something changed
[ "$1" = --auto ] && AUTO=1

# ensure not running in busybox ash standalone shell
if [ -n "$ASH_STANDALONE" ]; then
    set +o standalone
    unset ASH_STANDALONE
fi

TMP=$(mktemp -d /data/local/tmp/ibslim.XXXXXX) || exit 1
trap "rm -rf $TMP" EXIT
mkdir -p $TS $BOX
RC=0
KEYBOX_CHANGED=0

download() {
    curl -fsL -o "$2" "$1" 2>/dev/null && return
    for BB in /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox; do
        [ -x $BB ] && $BB wget -q -T 15 -O "$2" "$1" && return
    done
    return 1
}

# Canary build part of the fingerprint, which is the same for every Pixel
build_id() {
    grep -m1 '^FINGERPRINT=' "$1" 2>/dev/null | cut -d/ -f4-5
}

if [ -f $BOX/keep-keybox ]; then
    echo "- Keeping current keybox"
elif ! download $KEYBOX_URL $TMP/keybox; then
    echo "! Keybox download failed"
    RC=1
else
    # base64 encoded 10 times, then hex and ROT13 with filler words
    for i in 1 2 3 4 5 6 7 8 9 10; do
        base64 -d $TMP/keybox > $TMP/keybox.b64 && mv -f $TMP/keybox.b64 $TMP/keybox
    done
    xxd -r -p $TMP/keybox | tr A-Za-z N-ZA-Mn-za-m | sed -E 's/aristotle|socrates|plato|confucius//g' > $TMP/keybox.xml

    CERT_COUNT=$(grep -o '<Certificate' $TMP/keybox.xml 2>/dev/null | grep -c .)
    if ! grep -q '</AndroidAttestation>' $TMP/keybox.xml ||
       ! grep -q '<Keybox' $TMP/keybox.xml ||
       ! grep -q 'BEGIN EC PRIVATE KEY' $TMP/keybox.xml ||
       grep -q 'BEGIN PRIVATE KEY' $TMP/keybox.xml ||
       [ "${CERT_COUNT:-0}" -lt 3 ]; then
        echo "! Downloaded keybox is not usable, keeping current one"
        RC=1
    elif cmp -s $TMP/keybox.xml $TS/keybox.xml; then
        echo "- Keybox is up to date"
    else
        [ -f $TS/keybox.xml.bak ] || cp -f $TS/keybox.xml $TS/keybox.xml.bak 2>/dev/null
        cp -f $TMP/keybox.xml $TS/keybox.xml
        # keys generated with the old keybox
        rm -rf $TS/key_db/* $TS/persistent_keys/*
        KEYBOX_CHANGED=1
        echo "- Keybox updated"
    fi
fi

grep -q '^teeBroken=true' $TS/tee_status 2>/dev/null && SUFFIX="!"
{
    printf '%s\n' com.android.vending com.google.android.gms com.google.android.gsf \
        com.google.android.apps.walletnfcrel com.google.android.apps.messaging \
        io.github.vvb2060.keyattestation io.github.qwq233.keyattestation
    pm list packages -3 | cut -d: -f2
} | sort -u > $TMP/target.txt
if [ -f $BOX/blacklist.txt ]; then
    sed 's/[[:space:]]//g; /^$/d' $BOX/blacklist.txt > $TMP/blacklist.txt
    grep -vxFf $TMP/blacklist.txt $TMP/target.txt > $TMP/target.new
    mv -f $TMP/target.new $TMP/target.txt
fi
[ -f $TS/target.txt.bak ] || cp -f $TS/target.txt $TS/target.txt.bak 2>/dev/null
sed "s/\$/$SUFFIX/" $TMP/target.txt > $TS/target.txt
echo "- Added $(wc -l < $TS/target.txt) apps to target.txt"

if [ -f $MODPATH/autopif4.sh ]; then
    [ -f $MODPATH/skipmatchdevice ] || MATCHFLAG=-m
    UPDATE_PIF=1
    if [ -n "$AUTO" ] && [ -n "$(build_id $MODPATH/custom.pif.prop)" ]; then
        # outside the module directory autopif4.sh only writes pif.prop and does not restart anything
        cp -f $MODPATH/autopif4.sh $TMP/autopif4.sh
        if ! (cd $TMP && sh $TMP/autopif4.sh $MATCHFLAG > $TMP/autopif4.log 2>&1); then
            cat $TMP/autopif4.log
            echo "! Fingerprint check failed"
            RC=1
            UPDATE_PIF=
        elif [ "$(build_id $TMP/pif.prop)" = "$(build_id $MODPATH/custom.pif.prop)" ]; then
            echo "- Fingerprint is up to date"
            UPDATE_PIF=
        fi
    fi
    [ -n "$UPDATE_PIF" ] && { sh $MODPATH/autopif4.sh $MATCHFLAG || RC=1; }
fi
if [ -n "$AUTO" ]; then
    sh "$MODPATH/integrity_setup.sh" --restart || RC=1
    [ $KEYBOX_CHANGED = 1 ] && sh "$MODPATH/killpi.sh"
else
    sh "$MODPATH/integrity_setup.sh" || RC=1
    sh "$MODPATH/killpi.sh"
fi

if [ $RC -eq 0 ]; then
    date +%s > $BOX/last-update
    echo -e "\nDone!"
fi

# warn since KernelSU/APatch's implementation automatically closes if successful
if [ -z "$AUTO" ] && [ "$KSU" = "true" -o "$APATCH" = "true" ] && [ "$KSU_NEXT" != "true" ] && [ "$KSU_SUKISU" != "true" ] && [ "$WKSU" != "true" ] && [ "$MMRL" != "true" ]; then
    echo -e "\nClosing dialog in 5 seconds ..."
    sleep 5
fi
exit $RC
