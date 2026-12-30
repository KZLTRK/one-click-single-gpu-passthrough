#!/bin/bash
# Kurulumu geri alır: kurulan dosyaları siler, kurulumdan önce var olanları yedekten geri koyar.
# Sanal makinelere ve disklerine dokunmaz. / Undo the install; never touches VMs or their disks.   sudo ./kaldir.sh
# --ad ile kurulan ek makine için / for a VM installed with --name:   sudo ./kaldir.sh --ad windows
set -eu
EK=""; case ${1:-} in "") ;; --ad|--name) EK=${2:-}; [[ -n $EK && -z $(printf %s "$EK" | LC_ALL=C tr -d 'a-z0-9') ]] || exit 2 ;; *) sed -n '2,4p' "$0"; exit 2 ;; esac
N=tek-gpu${EK:+-$EK}
HEDEF=${HEDEF:-}; Y=$HEDEF/var/lib/$N-kurulum
[ -n "$HEDEF" ] || [ "$(id -u)" = 0 ] || { echo "sudo ./kaldir.sh"; exit 1; }
[ -n "$HEDEF" ] || [ ! -e /run/$N/alindi ] || { echo "Kart sanal makinede; önce onu kapatın. / The VM has the card; shut it down first."; exit 1; }
[ -r "$Y/liste" ] || { echo "Kurulum kaydı yok / nothing installed: $Y/liste"; exit 1; }
while IFS= read -r f; do
    case $f in
        /usr/local/lib/$N/*|/etc/systemd/system/$N*|/usr/lib/systemd/system-shutdown/$N.sh|/etc/polkit-1/rules.d/61-$N.rules) ;;
        /etc/libvirt/hooks/qemu.d/$N|/usr/local/share/applications/$N.desktop|/etc/$N/ayar.conf) ;;
        *) echo "beklenmeyen satır atlandı / skipped: $f"; continue ;;
    esac
    if [ -e "$Y/yedek$f" ]; then cp -a "$Y/yedek$f" "$HEDEF$f"; echo "geri kondu / restored: $f"
    else rm -f -- "$HEDEF$f"; echo "silindi / removed: $f"; fi
done <"$Y/liste"
mv "$Y/liste" "$Y/liste.kaldirildi"
rmdir "$HEDEF/usr/local/lib/$N" 2>/dev/null || true
rmdir "$HEDEF/etc/$N" 2>/dev/null || true
[ -n "$HEDEF" ] || systemctl daemon-reload
echo "Kaldırıldı. Duranlar / kept: /var/log/$N.log, /var/lib/$N, /var/lib/$N-kurulum"
