#!/bin/bash
# Kurulum. Seçeneksiz çalışınca HİÇBİR ŞEYİ DEĞİŞTİRMEZ, yalnız ne yapacağını gösterir. / No options = dry run.
#   ./kur.sh                  ne yapılacağını göster / show the plan
#   sudo ./kur.sh --uygula    yedek al ve kur        / back up and install (--apply)
# İkinci bir makine için / for a second VM:  --ad windows  (--name windows); ayarı / settings: ayar-windows.conf
# Geri alma / undo: sudo ./kaldir.sh [--ad windows]
set -eu
B=$(cd "$(dirname "$0")" && pwd); HEDEF=${HEDEF:-}      # HEDEF: yalnız sınama için sahte kök
DIL=en; case ${LC_ALL:-${LANG:-}} in tr*) DIL=tr ;; esac
m() { if [ "$DIL" = tr ]; then echo "$1"; else echo "$2"; fi; }
UYGULA="" EK="" SEC=""
while [ $# -gt 0 ]; do case $1 in
    --uygula|--apply) UYGULA=1 ;;
    --ad|--name) EK=${2:-}; [ $# -gt 1 ] && shift
        # Bu adlar kendi birim ve klasör adlarımızla çakışırdı.
        # tr: Türkçe dil ayarında [a-z] aralığı "w" harfini kapsamaz.
        [[ -n $EK && -z $(printf %s "$EK" | LC_ALL=C tr -d 'a-z0-9') && ! $EK =~ ^(bekci|usb|kurulum|donus|son)$ ]] || { m "--ad: yalnız küçük harf ve rakam (bekci, usb, kurulum, donus, son olamaz)" "--name: lowercase letters and digits only (not bekci, usb, kurulum, donus, son)"; exit 2; } ;;
    *) sed -n '2,6p' "$0"; exit 2 ;; esac; shift; done
N=tek-gpu${EK:+-$EK}      # bu kurulumun adı; bütün dosya, birim ve klasör adları bundan türer
[ -z "$EK" ] || SEC=" --ad $EK"
AYARAD=ayar${EK:+-$EK}.conf; AYAR=$B/$AYARAD; L=/usr/local/lib/$N; Y=/var/lib/$N-kurulum
[ -r "$AYAR" ] || { m "$AYARAD yok. Önce: ./denetle.sh --ayar MAKINE > $AYARAD" "$AYARAD is missing. First: ./denetle.sh --ayar VMNAME > $AYARAD"; exit 1; }
# shellcheck disable=SC1090
. "$AYAR"
for v in MAKINE GPU GPU_SES KOK DAL CIP KIMLIK BAR0_TAM GEREKEN_MB; do
    [ -n "${!v:-}" ] || { m "$AYARAD içinde $v boş" "$v is empty in $AYARAD"; exit 1; }
done
if [ -z "$HEDEF" ]; then
    kimlik=$(head -c4 "/sys/bus/pci/devices/$GPU/config" 2>/dev/null | od -An -tx1 | tr -d ' \n')
    [ "$kimlik" = "$KIMLIK" ] || { m "GPU=$GPU bu bilgisayardaki kart değil; örnek adresler kalmış olabilir." "GPU=$GPU is not the card in this PC; did you keep the example addresses?"; exit 1; }
    for f in /run/tek-gpu*/alindi; do [ ! -e "$f" ] || { m "Geçiş sürüyor; önce sanal makineyi kapatın." "A switch is in progress; shut the VM down first."; exit 1; }; done
fi
KULLANICI=${SUDO_USER:-}
[ -n "$KULLANICI" ] || [ -z "${PKEXEC_UID:-}" ] || KULLANICI=$(id -nu "$PKEXEC_UID")
[ -n "$KULLANICI" ] || KULLANICI=$(id -nu)
if [ -n "$UYGULA" ]; then
    [ -n "$HEDEF" ] || [ "$(id -u)" = 0 ] || { m "Yönetici izni gerekir: sudo ./kur.sh$SEC --uygula" "Needs root: sudo ./kur.sh$SEC --uygula"; exit 1; }
    [ "$KULLANICI" != root ] || { m "Root oturumundan değil, kendi kullanıcınızdan sudo ile çalıştırın." "Run this with sudo from your own user, not from a root shell."; exit 1; }
fi
# Aynı makine için başka bir kanca varsa iki düzenek kartı aynı anda taşımaya kalkar. Yalnız "started" ve
# "stopped" anlarında çalışan kancalar (ör. klasör paylaşımı) kartla ilgilenemez, onlara karışılmaz.
for f in "$HEDEF"/etc/libvirt/hooks/qemu "$HEDEF"/etc/libvirt/hooks/qemu.d/*; do
    [ -f "$f" ] || continue
    case ${f##*/} in tek-gpu|tek-gpu-*) continue ;; esac
    grep -v '^ *#' "$f" | grep -qwF -- "$MAKINE" && grep -v '^ *#' "$f" | grep -qE 'prepare|release' || continue
    m "ÇAKIŞMA: $f zaten $MAKINE için çalışıyor. Yedekleyip hooks klasörünün dışına taşıyın." "CONFLICT: $f already handles $MAKINE. Back it up and move it out of the hooks folder."
    [ -z "$UYGULA" ] || exit 1
done
for f in "$HEDEF"/etc/tek-gpu*/ayar.conf; do
    [ -f "$f" ] && [ "$f" != "$HEDEF/etc/$N/ayar.conf" ] && ( . "$f"; [ "$MAKINE" = "$(. "$AYAR"; echo "$MAKINE")" ] ) || continue
    m "ÇAKIŞMA: $MAKINE zaten başka adla kurulu: $f" "CONFLICT: $MAKINE is already installed under another name: $f"
    [ -z "$UYGULA" ] || exit 1
done
[ -z "$UYGULA" ] || { mkdir -p "$HEDEF$Y/yedek"; touch "$HEDEF$Y/liste"; }
G=$(mktemp -d); trap 'rm -rf -- "$G"' EXIT
for f in "$B"/dosyalar/*; do
    [ -f "$f" ] || continue
    sed "s/@KULLANICI@/$KULLANICI/; s/tek-gpu/$N/g" "$f" >"$G/$(basename "$f" | sed "s/tek-gpu/$N/")"
done
[ -z "$EK" ] || sed -i "/^Name/s/\$/: $EK/" "$G/$N.desktop"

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
for f in gecis.sh $N.sh son-care.sh kart_yazmac.py; do koy 755 "$G/$f" "$L/$f"; done
for f in bekci.py usb_aktar.py; do koy 644 "$G/$f" "$L/$f"; done
for f in $N.service $N-bekci.service $N-usb.service; do koy 644 "$G/$f" "/etc/systemd/system/$f"; done
koy 755 "$G/kapanis-sonu.sh" /usr/lib/systemd/system-shutdown/$N.sh
koy 644 "$G/61-$N.rules" /etc/polkit-1/rules.d/61-$N.rules
koy 755 "$G/kanca.sh" /etc/libvirt/hooks/qemu.d/$N
koy 644 "$G/$N.desktop" /usr/local/share/applications/$N.desktop
koy 644 "$AYAR" /etc/$N/ayar.conf
echo
if [ -z "$UYGULA" ]; then m "Kurmak için: sudo ./kur.sh$SEC --uygula" "To install: sudo ./kur.sh$SEC --uygula"; exit 0; fi
if [ -z "$HEDEF" ]; then
    mkdir -p /var/lib/$N; touch /var/log/$N.log; chmod 644 /var/log/$N.log
    systemctl daemon-reload
fi
m "Kuruldu; hiçbir geçiş başlatılmadı. Sıradaki: sudo $L/gecis.sh denetle" "Installed; no switch was started. Next: sudo $L/gecis.sh denetle"
