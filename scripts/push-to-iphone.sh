#!/bin/bash
# Copy files to the iPhone over Wi-Fi, because uploads over the USB tunnel freeze the link.
#   push-to-iphone.sh <local-file> <remote-path> [<local-file> <remote-path>...]
# Serves them from Windows on a random URL, checks each SHA-256, then stops the server.
set -euo pipefail

[ $# -ge 2 ] && [ $(($# % 2)) -eq 0 ] || { sed -n 2,3p "$0" >&2; exit 2; }

PC_IP=${WP11_PC_IP:-192.168.2.32}
PORT=${WP11_PORT:-8765}
WIN_TEMP=$(powershell.exe -NoProfile -Command '$env:TEMP' | tr -d '\r')
WSL_TEMP=$(wslpath "$WIN_TEMP")
TOKEN=$(python3 -c 'import secrets; print(secrets.token_hex(8))')
SERVE="$WSL_TEMP/wp11srv-$TOKEN"
SSH_OPTS=(-o ConnectTimeout=8 -o BatchMode=yes -o LogLevel=QUIET)
PID=""

cleanup() {
    [ -n "$PID" ] && powershell.exe -NoProfile -Command "taskkill /T /F /PID $PID" >/dev/null 2>&1 || true
    rm -rf "$SERVE"
}
trap cleanup EXIT

mkdir -p "$SERVE/$TOKEN"
n=0
args=("$@")
while [ $n -lt $# ]; do
    cp "${args[$n]}" "$SERVE/$TOKEN/f$n"
    n=$((n + 2))
done

PID=$(powershell.exe -NoProfile -Command "\$p = Start-Process -FilePath 'py.exe' -ArgumentList '-m','http.server','$PORT','--bind','$PC_IP','--directory','$WIN_TEMP\\wp11srv-$TOKEN' -WindowStyle Hidden -PassThru; \$p.Id" | tr -d '\r' | tail -1)
python3 -c 'import time; time.sleep(2)'

n=0
while [ $n -lt $# ]; do
    local_file=${args[$n]}
    remote=${args[$((n + 1))]}
    want=$(sha256sum "$local_file" | cut -d' ' -f1)
    # shellcheck disable=SC2029  # $remote and the URL are meant to expand here.
    got=$(timeout 90 ssh "${SSH_OPTS[@]}" iphone \
        "cd /var/tmp && /var/jb/usr/libexec/apt/apt-helper download-file http://$PC_IP:$PORT/$TOKEN/f$n '$remote' >/dev/null 2>&1; sha256sum '$remote' | cut -d' ' -f1" \
        2>&1 | grep -v '^debug1' | tail -1)
    [ "$got" = "$want" ] || { echo "FAILED $remote: hash $got != $want" >&2; exit 1; }
    echo "OK $remote"
    n=$((n + 2))
done
