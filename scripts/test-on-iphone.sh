#!/bin/bash
# Install a .deb on the iPhone with an automatic restore armed, then report.
#   WP11_SUDO=<password> test-on-iphone.sh <test.deb> [restore-after-seconds]
# Restores restore.deb by itself unless you run, on the iPhone in time:
#   touch /var/tmp/wp11_keep
# Restore by hand at any time (SSH or NewTerm):
#   sudo /var/jb/opt/wp11-restore/restore.sh
set -euo pipefail

[ $# -ge 1 ] || { sed -n 2,6p "$0" >&2; exit 2; }
: "${WP11_SUDO:?set WP11_SUDO to the iPhone sudo password}"
DEB=$1
DELAY=${2:-240}
HERE=$(cd "$(dirname "$0")" && pwd)
REMOTE=/var/tmp/wp11_test.deb

run() { timeout 45 ssh -o ConnectTimeout=8 -o BatchMode=yes -o LogLevel=QUIET iphone "$@" 2>&1 | grep -v '^debug1' || true; }
root() { printf '%s\n' "$WP11_SUDO" | run "sudo -k -S -p '' $1"; }

# sudo exits 0 even on a wrong password here, so check the real uid.
[ "$(root "/var/jb/usr/bin/id -u" | tail -1)" = 0 ] || { echo "sudo refused" >&2; exit 1; }
[ -n "$(run 'ls /var/jb/opt/wp11-restore/restore.sh /var/jb/opt/wp11-restore/restore.deb 2>/dev/null | wc -l | tr -d " " | grep -x 2')" ] \
    || { echo "restore kit missing on the iPhone: nothing installed" >&2; exit 1; }

"$HERE/push-to-iphone.sh" "$DEB" "$REMOTE"

root "/var/jb/bin/sh -c 'rm -f /var/tmp/wp11_keep /var/tmp/wp11.log /var/tmp/wp11_*.txt; nohup /var/jb/opt/wp11-restore/restore.sh $DELAY </dev/null >/dev/null 2>&1 &'"
echo "Restore armed for ${DELAY}s at $(date +%T)"
root "/var/jb/usr/bin/dpkg -i $REMOTE" | tail -3
python3 -c 'import time; time.sleep(25)'

run 'dpkg-query -W -f "\${Version}\n" com.watchpair11
echo "-- witnesses:"; ls /var/tmp | grep -E "^wp11_.*\.txt$"
echo "-- log lines:"; wc -l < /var/tmp/wp11.log
echo "-- crashes (3 min):"; find /var/mobile/Library/Logs/CrashReporter -maxdepth 1 -name "*.ips" -mmin -3 | sed "s#.*/##"
echo "-- safe mode:"; ls /var/mobile/.eksafemode 2>/dev/null'
echo "Healthy? ssh iphone 'touch /var/tmp/wp11_keep'   Otherwise wait for the restore."
