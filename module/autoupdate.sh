#!/system/bin/sh
# Daily keybox and fingerprint update while /data/adb/Box-Brain/auto-update exists
# usage: sh autoupdate.sh --start
MODPATH="${0%/*}"
BOX=/data/adb/Box-Brain
PID=$BOX/auto-update.pid

if [ "$1" = --start ]; then
    [ -f $BOX/auto-update ] || exit 0
    P=$(cat $PID 2>/dev/null)
    [ -n "$P" ] && grep -qs autoupdate.sh /proc/$P/cmdline && exit 0
    setsid sh "$0" </dev/null >/dev/null 2>&1 &
    exit 0
fi

echo $$ > $PID
# let the network come up after boot
sleep 120
TRIED=0
# sleep pauses in deep sleep, so compare wall-clock times instead of sleeping a day
while [ -f $BOX/auto-update ] && [ -f $MODPATH/action.sh ]; do
    NOW=$(date +%s)
    LAST=$(cat $BOX/last-update 2>/dev/null)
    if [ $((NOW - ${LAST:-0})) -ge 86400 ] && [ $((NOW - TRIED)) -ge 3600 ] && [ ! -f $MODPATH/disable ]; then
        TRIED=$NOW
        sh $MODPATH/action.sh --auto > $BOX/auto-update.log 2>&1
    fi
    sleep 600
done
rm -f $PID
