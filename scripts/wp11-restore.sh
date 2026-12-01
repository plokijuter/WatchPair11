#!/var/jb/bin/sh
# On the iPhone, as root. Puts back the package saved before a test.
#   wp11-restore.sh           restore now
#   wp11-restore.sh <seconds> restore after that delay, unless /var/tmp/wp11_keep exists
DIR=/var/jb/opt/wp11-restore
DEB=$DIR/restore.deb
LOG=/var/tmp/wp11-restore.log
PATH=/var/jb/usr/bin:/var/jb/bin:/var/jb/usr/sbin:/var/jb/sbin:/usr/bin:/bin:/usr/sbin:/sbin

if [ -n "${1:-}" ]; then
    sleep "$1"
    if [ -f /var/tmp/wp11_keep ]; then
        echo "$(date) keep flag present, nothing restored" >> "$LOG"
        exit 0
    fi
fi

[ -f "$DEB" ] || { echo "$(date) ERROR missing $DEB" | tee -a "$LOG"; exit 1; }
{
    echo "$(date) restoring $DEB"
    dpkg -i --force-downgrade "$DEB"
    echo "$(date) dpkg exit $?"
} 2>&1 | tee -a "$LOG"
rm -f /var/mobile/.eksafemode
killall -9 bluetoothd 2>/dev/null
echo "Restored. If SpringBoard is in safe mode, tap Exit Safe Mode." | tee -a "$LOG"
