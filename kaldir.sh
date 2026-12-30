#!/bin/bash
# Kurulumu geri alır: kurulan dosyaları siler, kurulumdan önce var olanları yedekten geri koyar.
# Sanal makinelere ve disklerine dokunmaz. / Undo the install; never touches VMs or their disks.   sudo ./kaldir.sh
set -eu
HEDEF=${HEDEF:-}; Y=$HEDEF/var/lib/tek-gpu-kurulum
[ -n "$HEDEF" ] || [ "$(id -u)" = 0 ] || { echo "sudo ./kaldir.sh"; exit 1; }
[ -n "$HEDEF" ] || [ ! -e /run/tek-gpu/alindi ] || { echo "Kart sanal makinede; önce onu kapatın. / The VM has the card; shut it down first."; exit 1; }
[ -r "$Y/liste" ] || { echo "Kurulum kaydı yok / nothing installed: $Y/liste"; exit 1; }
while IFS= read -r f; do
    case $f in
        /usr/local/lib/tek-gpu/*|/etc/systemd/system/tek-gpu*|/usr/lib/systemd/system-shutdown/tek-gpu.sh|/etc/polkit-1/rules.d/61-tek-gpu.rules) ;;
        /etc/libvirt/hooks/qemu.d/tek-gpu|/usr/local/share/applications/tek-gpu.desktop|/etc/tek-gpu/ayar.conf) ;;
        *) echo "beklenmeyen satır atlandı / skipped: $f"; continue ;;
    esac
    if [ -e "$Y/yedek$f" ]; then cp -a "$Y/yedek$f" "$HEDEF$f"; echo "geri kondu / restored: $f"
    else rm -f -- "$HEDEF$f"; echo "silindi / removed: $f"; fi
done <"$Y/liste"
mv "$Y/liste" "$Y/liste.kaldirildi"
rmdir "$HEDEF/usr/local/lib/tek-gpu" 2>/dev/null || true
rmdir "$HEDEF/etc/tek-gpu" 2>/dev/null || true
[ -n "$HEDEF" ] || systemctl daemon-reload
echo "Kaldırıldı. Duranlar / kept: /var/log/tek-gpu.log, /var/lib/tek-gpu, /var/lib/tek-gpu-kurulum"
