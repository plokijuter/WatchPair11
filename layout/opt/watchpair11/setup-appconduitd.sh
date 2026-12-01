#!/bin/bash
# WatchPair11 — keeps Messages on the Watch (run as root ; postinst runs it).
#
# iOS 16 appconduitd deletes com.apple.MobileSMS from a watchOS 11 Watch at every
# reunion sync ("no longer installed on companion; removing from watch", rule 1).
# hookAppsSupport (Tweak.xm) fixes it, but only loads if appconduitd runs as a
# re-signed twin: nathanlr's launchdhook redirects a daemon to
# /System/Library/VideoCodecs/SysBins + its FULL original path, and injects
# generalhook. The twin needs platform-application + get-task-allow and no
# seatbelt-profiles (see appconduitd_ents.xml).
#
#   setup-appconduitd.sh          install the twin and restart appconduitd
#   setup-appconduitd.sh remove   delete it (Apple's appconduitd runs again)

JB=/var/jb
SRC=/System/Library/PrivateFrameworks/AppConduit.framework/Support/appconduitd
DST=$JB/System/Library/SysBins$SRC
LIVE=/System/Library/VideoCodecs/SysBins$SRC
DIR=$JB/opt/watchpair11
JOB=user/501/com.apple.appconduitd
TMP=/var/tmp/wp11_appconduitd
PATH=$JB/usr/bin:$JB/bin:$JB/usr/sbin:$JB/sbin:/usr/bin:/bin:/usr/sbin:/sbin

say() { echo "[WP11] $*"; }

# Restart appconduitd ; true only if it now runs from the twin.
restart() {
  launchctl kickstart -k "$JOB" >/dev/null 2>&1
  pid=
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 2
    pid=$(launchctl print "$JOB" 2>/dev/null | grep -E '^[[:space:]]*pid =' | tr -dc 0-9)
    [ -n "$pid" ] && break
  done
  [ -n "$pid" ] && launchctl procinfo "$pid" 2>/dev/null | grep -q "program path = $LIVE"
}

[ "$(id -u)" = 0 ] || { say "run as root"; exit 1; }

if [ "$1" = remove ]; then
  rm -f "$DST"
  launchctl kickstart -k "$JOB" >/dev/null 2>&1
  say "appconduitd twin removed"
  exit 0
fi

# roothide has no SysBins redirect : nothing to do there.
[ -f "$JB/usr/lib/hooks/launchdhook.dylib" ] || { say "not nathanlr: appconduitd step skipped"; exit 0; }

BUILD=$(sw_vers -buildVersion 2>/dev/null)
PRE=$DIR/appconduitd_signed_$BUILD.bin
if [ -f "$PRE" ]; then
  cp "$PRE" "$TMP"
elif command -v ldid >/dev/null 2>&1; then
  # shortcut: appconduitd_ents.xml was dumped from 20G75 ; dump it again if another build fails to start.
  cp "$SRC" "$TMP"
  # arm64e -> arm64_ALL (cpusubtype, offset 8) : the CoreTrust bypass needs arm64.
  printf '\000\000\000\000' | dd of="$TMP" bs=1 seek=8 count=4 conv=notrunc 2>/dev/null
  ldid -S"$DIR/appconduitd_ents.xml" -Icom.apple.appconduitd "$TMP" && "$DIR/ct_bypass_ios" "$TMP" >/dev/null \
    || { rm -f "$TMP"; say "signing appconduitd failed"; exit 1; }
else
  say "no pre-signed appconduitd for build $BUILD and no ldid: install ldid, then run $0"
  exit 1
fi

mkdir -p "$(dirname "$DST")"
cp "$TMP" "$DST" && chmod 755 "$DST"
rm -f "$TMP"

if restart; then
  say "appconduitd runs with WatchPair11: Messages stays on the Watch"
  exit 0
fi
rm -f "$DST"
restart
say "appconduitd did not start from the twin: removed, Apple's appconduitd is back"
exit 1
