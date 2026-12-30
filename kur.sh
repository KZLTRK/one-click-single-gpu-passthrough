#!/bin/bash
# Kurulum. Seçeneksiz çalışınca HİÇBİR ŞEYİ DEĞİŞTİRMEZ, yalnız ne yapacağını gösterir. / No options = dry run.
#   ./kur.sh                  ne yapılacağını göster / show the plan
#   sudo ./kur.sh --uygula    yedek al ve kur        / back up and install (--apply)
# Geri alma / undo: sudo ./kaldir.sh
set -eu
B=$(cd "$(dirname "$0")" && pwd); HEDEF=${HEDEF:-}      # HEDEF: yalnız sınama için sahte kök
DIL=en; case ${LC_ALL:-${LANG:-}} in tr*) DIL=tr ;; esac
m() { if [ "$DIL" = tr ]; then echo "$1"; else echo "$2"; fi; }
UYGULA=""; case ${1:-} in "") ;; --uygula|--apply) UYGULA=1 ;; *) sed -n '2,5p' "$0"; exit 2 ;; esac
AYAR=$B/ayar.conf; L=/usr/local/lib/tek-gpu; Y=/var/lib/tek-gpu-kurulum
[ -r "$AYAR" ] || { m "ayar.conf yok. Önce: ./denetle.sh --ayar MAKINE > ayar.conf" "ayar.conf is missing. First: ./denetle.sh --ayar VMNAME > ayar.conf"; exit 1; }
# shellcheck disable=SC1090
. "$AYAR"
for v in MAKINE GPU GPU_SES KOK DAL CIP KIMLIK BAR0_TAM GEREKEN_MB; do
    [ -n "${!v:-}" ] || { m "ayar.conf içinde $v boş" "$v is empty in ayar.conf"; exit 1; }
done
if [ -z "$HEDEF" ]; then
    kimlik=$(head -c4 "/sys/bus/pci/devices/$GPU/config" 2>/dev/null | od -An -tx1 | tr -d ' \n')
    [ "$kimlik" = "$KIMLIK" ] || { m "GPU=$GPU bu bilgisayardaki kart değil; örnek adresler kalmış olabilir." "GPU=$GPU is not the card in this PC; did you keep the example addresses?"; exit 1; }
    [ ! -e /run/tek-gpu/alindi ] || { m "Geçiş sürüyor; önce sanal makineyi kapatın." "A switch is in progress; shut the VM down first."; exit 1; }
fi
KULLANICI=${SUDO_USER:-}
[ -n "$KULLANICI" ] || [ -z "${PKEXEC_UID:-}" ] || KULLANICI=$(id -nu "$PKEXEC_UID")
[ -n "$KULLANICI" ] || KULLANICI=$(id -nu)
if [ -n "$UYGULA" ]; then
    [ -n "$HEDEF" ] || [ "$(id -u)" = 0 ] || { m "Yönetici izni gerekir: sudo ./kur.sh --uygula" "Needs root: sudo ./kur.sh --uygula"; exit 1; }
    [ "$KULLANICI" != root ] || { m "Root oturumundan değil, kendi kullanıcınızdan sudo ile çalıştırın." "Run this with sudo from your own user, not from a root shell."; exit 1; }
fi
# Aynı makine için başka bir kanca varsa iki düzenek kartı aynı anda taşımaya kalkar.
for f in "$HEDEF"/etc/libvirt/hooks/qemu "$HEDEF"/etc/libvirt/hooks/qemu.d/*; do
    [ -f "$f" ] && [ "${f##*/}" != tek-gpu ] && grep -v '^ *#' "$f" | grep -qwF -- "$MAKINE" || continue
    m "ÇAKIŞMA: $f zaten $MAKINE için çalışıyor. Yedekleyip hooks klasörünün dışına taşıyın." "CONFLICT: $f already handles $MAKINE. Back it up and move it out of the hooks folder."
    [ -z "$UYGULA" ] || exit 1
done
[ -z "$UYGULA" ] || { mkdir -p "$HEDEF$Y/yedek"; touch "$HEDEF$Y/liste"; }
kural=$(mktemp); trap 'rm -f -- "$kural"' EXIT
sed "s/@KULLANICI@/$KULLANICI/" "$B/dosyalar/61-tek-gpu.rules" >"$kural"

koy() { # kip kaynak hedef
    local h=$HEDEF$3 ne
    if [ ! -e "$h" ]; then ne=$(m "yeni" "new"); elif cmp -s "$2" "$h"; then ne=$(m "aynı" "same"); else ne=$(m "değişecek; kurulumdan önce varsa yedeği alınır" "changes; backed up if it predates the install"); fi
    printf '  %-54s %s\n' "$3" "$ne"
    [ -n "$UYGULA" ] || return 0
    # Yalnız kurulumdan önce var olan dosya yedeklenir; yeniden kurulumda ilk yedek korunur.
    if ! grep -qxF "$3" "$HEDEF$Y/liste"; then
        [ ! -e "$h" ] || { mkdir -p "$(dirname "$HEDEF$Y/yedek$3")"; cp -a "$h" "$HEDEF$Y/yedek$3"; }
        echo "$3" >>"$HEDEF$Y/liste"
    fi
    install -D -m "$1" "$2" "$h"
}

if [ -n "$UYGULA" ]; then m "Kuruluyor (kullanıcı: $KULLANICI):" "Installing (user: $KULLANICI):"
else m "PLAN, hiçbir şey değiştirilmedi (kullanıcı: $KULLANICI):" "PLAN, nothing was changed (user: $KULLANICI):"; fi
for f in gecis.sh tek-gpu.sh son-care.sh kart_yazmac.py; do koy 755 "$B/dosyalar/$f" "$L/$f"; done
for f in bekci.py usb_aktar.py; do koy 644 "$B/dosyalar/$f" "$L/$f"; done
for f in tek-gpu.service tek-gpu-bekci.service tek-gpu-usb.service; do koy 644 "$B/dosyalar/$f" "/etc/systemd/system/$f"; done
koy 755 "$B/dosyalar/kapanis-sonu.sh" /usr/lib/systemd/system-shutdown/tek-gpu.sh
koy 644 "$kural" /etc/polkit-1/rules.d/61-tek-gpu.rules
koy 755 "$B/dosyalar/kanca.sh" /etc/libvirt/hooks/qemu.d/tek-gpu
koy 644 "$B/dosyalar/tek-gpu.desktop" /usr/local/share/applications/tek-gpu.desktop
koy 644 "$AYAR" /etc/tek-gpu/ayar.conf
echo
if [ -z "$UYGULA" ]; then m "Kurmak için: sudo ./kur.sh --uygula" "To install: sudo ./kur.sh --uygula"; exit 0; fi
if [ -z "$HEDEF" ]; then
    mkdir -p /var/lib/tek-gpu; touch /var/log/tek-gpu.log; chmod 644 /var/log/tek-gpu.log
    systemctl daemon-reload
fi
m "Kuruldu; hiçbir geçiş başlatılmadı. Sıradaki: sudo $L/gecis.sh denetle" "Installed; no switch was started. Next: sudo $L/gecis.sh denetle"
