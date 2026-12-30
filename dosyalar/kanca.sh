#!/bin/bash
# /etc/libvirt/hooks/qemu.d/tek-gpu : yalnızca ayar.conf'taki MAKINE (ve aynı diski kullanan PENCERELI) için çalışır.
cat >/dev/null
[ -r /etc/tek-gpu/ayar.conf ] || exit 0
. /etc/tek-gpu/ayar.conf
G=/usr/local/lib/tek-gpu/gecis.sh
case "$1:$2:$3" in
    "$MAKINE:prepare:begin") exec "$G" al ;;
    "$MAKINE:started:begin") : >/run/tek-gpu/calisti; timeout 5 systemctl start --no-block tek-gpu-usb.service >/dev/null 2>&1; exit 0 ;;
    "$MAKINE:release:end")   "$G" ver hook; exit 0 ;;
    "${PENCERELI:-?}:prepare:begin")
        p=$(cat "/run/libvirt/qemu/$MAKINE.pid" 2>/dev/null)
        if [ -e /run/tek-gpu/alindi ] || { [ -n "$p" ] && [ -d "/proc/$p" ]; }; then
            echo "$MAKINE aynı diski kullanıyor; ikisi birlikte açılamaz." >&2
            exit 1
        fi ;;
esac
exit 0
