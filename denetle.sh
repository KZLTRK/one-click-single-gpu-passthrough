#!/bin/bash
# Bu bilgisayar uygun mu? YALNIZCA OKUR: hiçbir dosyayı, ayarı ya da sürücüyü değiştirmez, yönetici izni istemez.
# Read-only check: changes nothing, needs no root.   ./denetle.sh [--en]      rapor / report
#                                                    ./denetle.sh --ayar AD   AD makinesi için ayar.conf taslağı (ekrana)
set -u
SYS=${SYS:-/sys}; PROC=${PROC:-/proc}; P=$SYS/bus/pci/devices
DIL=en; case ${LC_ALL:-${LANG:-}} in tr*) DIL=tr ;; esac
MOD=rapor; AD=""
while [ $# -gt 0 ]; do case $1 in
    --en) DIL=en ;; --tr) DIL=tr ;; --ayar) MOD=ayar; AD=${2:-}; [ $# -gt 1 ] && shift ;;
    *) echo "./denetle.sh [--tr|--en] [--ayar MAKINE]"; exit 2 ;; esac; shift; done
KOTU=0; UYARI=0
m()   { if [ "$DIL" = tr ]; then echo "$1"; else echo "$2"; fi; }
iyi() { [ $MOD = ayar ] || echo "  [OK] $(m "$1" "$2")"; }
uy()  { UYARI=$((UYARI + 1)); [ $MOD = ayar ] || echo "  [!]  $(m "$1" "$2")"; }
kotu() { KOTU=$((KOTU + 1)); if [ $MOD = ayar ]; then echo "# [X] $(m "$1" "$2")"; else echo "  [X]  $(m "$1" "$2")"; fi; }
bas() { [ $MOD = ayar ] || { echo; m "$1" "$2"; }; }
surucu() { local l; l=$(readlink "$P/$1/driver") && basename "$l"; }
sinif()  { cat "$P/$1/class" 2>/dev/null; }
grupta() { local d; for d in "$P/$1/iommu_group/devices/"*; do [ -e "$d" ] && echo "${d##*/}"; done; }
adi()    { { command -v lspci >/dev/null && lspci -s "$1" 2>/dev/null | cut -d' ' -f2-; } || echo "$1"; }
bar_us() { # BAR0'ın üssü (2^n MB)
    local a b _ i=0 mb; read -r a b _ <"$P/$1/resource"; mb=$(((b - a + 1) / 1048576))
    while [ $((1 << i)) -lt "$mb" ]; do i=$((i + 1)); done; echo $i; }

bas "1) İşlemci ve IOMMU" "1) CPU and IOMMU"
if grep -qwE 'svm|vmx' "$PROC/cpuinfo"; then iyi "Donanım sanallaştırması açık" "Hardware virtualization is on"
else kotu "Sanallaştırma kapalı. BIOS'ta SVM Mode (AMD) ya da VT-x (Intel) seçeneğini açın" "Virtualization is off. Enable SVM Mode (AMD) or VT-x (Intel) in the BIOS"; fi
if [ -n "$(ls -A "$SYS/kernel/iommu_groups" 2>/dev/null)" ]; then iyi "IOMMU grupları var" "IOMMU groups exist"
else kotu "IOMMU kapalı. BIOS'ta IOMMU (AMD) ya da VT-d (Intel) açın; Intel'de çekirdek satırına intel_iommu=on gerekebilir" "IOMMU is off. Enable IOMMU (AMD) or VT-d (Intel); Intel may also need intel_iommu=on"; fi

bas "2) Ekran kartı" "2) Graphics card"
KARTLAR=(); for d in "$P"/*; do case $(sinif "${d##*/}") in 0x0300*|0x0302*|0x0380*) KARTLAR+=("${d##*/}") ;; esac; done
GPU=""; for d in ${KARTLAR[@]+"${KARTLAR[@]}"}; do [ "$(cat "$P/$d/vendor")" = 0x1002 ] && GPU=$d; done
[ -n "$GPU" ] || GPU=${KARTLAR[0]:-}
YAZMAC=hayir KOK="" DAL="" CIP="" GPU_SES="" KIMLIK="" BAR0=""
if [ -z "$GPU" ]; then kotu "Ekran kartı bulunamadı" "No graphics card found"; else
    [ $MOD = ayar ] || echo "       $GPU  $(adi "$GPU")"
    if [ ${#KARTLAR[@]} = 1 ]; then iyi "Tek ekran kartı var; bu düzenek bunun için" "One graphics card; this is what the setup is for"
    else uy "${#KARTLAR[@]} ekran kartı var. İkinci kartla daha kolay yollar da bulunur" "${#KARTLAR[@]} graphics cards. With a second card there are easier methods"; fi
    if [ "$(surucu "$GPU")" = amdgpu ]; then iyi "Kart amdgpu sürücüsünde" "The card uses amdgpu"
    else kotu "Kart '$(surucu "$GPU")' sürücüsünde. Betikler yalnız amdgpu için yazıldı; NVIDIA ve Intel desteklenmiyor" "The card uses '$(surucu "$GPU")'. The scripts only support amdgpu; NVIDIA and Intel are not supported"; fi
    if [ "$(cat "$P/$GPU/device")" = 0x73ff ]; then YAZMAC=evet; iyi "Navi 23 (1002:73ff): denenmiş yonga" "Navi 23 (1002:73ff): the tested chip"
    else uy "Bu kart denenmedi (denenen: RX 6600, 1002:73ff)" "This card is untested (tested: RX 6600, 1002:73ff)"; fi
    GPU_SES=${GPU%.*}.1; [ -e "$P/$GPU_SES" ] || { kotu "Kartın HDMI ses işlevi ($GPU_SES) yok" "The card's HDMI audio function ($GPU_SES) is missing"; GPU_SES=""; }
    y=$(readlink -f "$P/$GPU"); y=${y%/*}; CIP=${y##*/}; y=${y%/*}; DAL=${y##*/}; y=${y%/*}; KOK=${y##*/}
    B='^[0-9a-f]{4}:.*\.[0-7]$'
    if [[ $KOK =~ $B && $DAL =~ $B && $(cat "$P/$DAL/vendor") = 0x1002 && -e $P/$CIP/reset_subordinate ]]; then
        iyi "Kart içi köprü yolu: $KOK > $DAL > $CIP > $GPU" "On-card bridge path: $KOK > $DAL > $CIP > $GPU"
    else kotu "Kart beklenen köprü yapısında değil; sıfırlama adımı bu kartta çalışmaz" "The card does not have the expected bridge layout; the reset step will not work"; KOK="" DAL="" CIP=""; fi
    KIMLIK=$(head -c4 "$P/$GPU/config" | od -An -tx1 | tr -d ' \n'); BAR0=$(bar_us "$GPU")
    if [ -e "$P/$GPU/resource2_resize" ]; then iyi "BAR boyutu değiştirilebiliyor (BAR0 şu an $((1 << BAR0)) MB)" "BARs are resizable (BAR0 is $((1 << BAR0)) MB now)"
    else uy "BAR boyutu değiştirilemiyor; BAR2 8 MB'tan büyükse geçiş başlamaz" "BARs are not resizable; the switch refuses to start if BAR2 is larger than 8 MB"; fi
    for g in $(grupta "$GPU") $([ -n "$GPU_SES" ] && grupta "$GPU_SES"); do case $g in "$GPU"|"$GPU_SES") ;; *)
        kotu "IOMMU grubunda başka aygıt var: $g $(adi "$g")" "Another device shares the IOMMU group: $g $(adi "$g")" ;; esac; done
fi

bas "3) Klavye, fare ve ses" "3) Keyboard, mouse and sound"
EK="" TEK=""
for d in "$P"/*; do d=${d##*/}; [ "$d" = "$GPU_SES" ] && continue
    case $(sinif "$d") in 0x0c03*) tur=USB ;; 0x0403*) tur=$(m Ses Audio) ;; *) continue ;; esac
    if [ "$(grupta "$d" | wc -l)" = 1 ]; then EK="$EK $d"; iyi "$tur $d grubunda tek başına: bütünüyle verilebilir" "$tur $d is alone in its group: can be passed whole"
    elif [ "$tur" = USB ]; then
        k=""; for i in "$SYS"/bus/usb/devices/*:*; do [ "$(cat "$i/bInterfaceClass" 2>/dev/null)" = 03 ] && [[ $(readlink -f "$i") = */$d/* ]] && k=1; done
        if [ -n "$k" ] || [ -z "$TEK" ]; then TEK=$d; fi
        uy "USB $d paylaşılan grupta: aygıtları tek tek aktarılır (USB_TEKTEK)" "USB $d is in a shared group: its devices are passed one by one (USB_TEKTEK)"
    else uy "$tur $d paylaşılan grupta: verilemez" "$tur $d is in a shared group: cannot be passed"; fi
done
EK=${EK# }

bas "4) Dönüş (uyku)" "4) Return path (sleep)"
if grep -qw mem "$SYS/power/state" 2>/dev/null && grep -q deep "$SYS/power/mem_sleep" 2>/dev/null; then iyi "Derin uyku (S3) var; kart bununla temizlenir" "Deep sleep (S3) is available; it is used to clean the card"
else kotu "Derin uyku (S3) yok. BIOS'ta S3 / Suspend to RAM açın; yoksa kart temizlenemez ve bilgisayar yeniden başlar" "No deep sleep (S3). Enable S3 / Suspend to RAM; without it the card cannot be cleaned and the PC reboots"; fi
if [ -e "$SYS/class/rtc/rtc0/wakealarm" ]; then iyi "Saatle uyanma var (gerçekten uyandığını ayrıca deneyin: README, 2. adım)" "RTC wake exists (test it for real: README, step 2)"; else kotu "Saatle uyanma (RTC alarmı) yok" "No RTC wake alarm"; fi

bas "5) Yazılım" "5) Software"
for k in virsh:libvirt qemu-system-x86_64:qemu rtcwake:util-linux fuser:psmisc python3:python systemd-run:systemd modprobe:kmod; do
    if command -v "${k%%:*}" >/dev/null; then iyi "${k%%:*} var" "${k%%:*} found"; else kotu "${k%%:*} yok (paket: ${k#*:})" "${k%%:*} is missing (package: ${k#*:})"; fi; done
if command -v kdialog >/dev/null || command -v zenity >/dev/null; then iyi "Pencere aracı (kdialog/zenity) var" "Dialog tool (kdialog/zenity) found"; else uy "kdialog ya da zenity yok; menü kısayolu pencere açamaz" "kdialog/zenity missing; the menu shortcut cannot show dialogs"; fi
for k in vfio-pci vfio_iommu_type1; do
    if modinfo $k >/dev/null 2>&1; then iyi "$k modülü var" "$k module found"; else kotu "$k modülü yok (çekirdek güncellendiyse yeniden başlatın)" "$k module missing (reboot if the kernel was just updated)"; fi; done
if systemctl cat display-manager.service >/dev/null 2>&1; then iyi "Giriş ekranı hizmeti var" "Display manager service found"; else kotu "display-manager.service yok" "display-manager.service missing"; fi
mb=$(awk '/^MemTotal/{print int($2/1024)}' "$PROC/meminfo")
if [ "$mb" -ge 15000 ]; then iyi "Bellek: $mb MB" "Memory: $mb MB"; else uy "Bellek $mb MB; denenen makinede 16 GB vardı" "Memory: $mb MB; the tested machine had 16 GB"; fi

if [ $MOD = ayar ]; then
    # Kartlı makine zaten tanımlıysa onun belleği geçerlidir / an existing GPU VM may have more memory
    for d in "$AD-gpu" "$AD"; do
        ram=$(LC_ALL=C virsh -c qemu:///system dominfo "$d" 2>/dev/null | awk '/^Max memory/{print int($3/1024)}')
        [ -z "$ram" ] || break
    done
    cat <<A
# denetle.sh taslağı: her satırı okuyup denetleyin / draft: review every line
MAKINE=${AD:-ornek}-gpu
PENCERELI=${AD:-ornek}
GPU=$GPU
GPU_SES=$GPU_SES
KOK=$KOK
DAL=$DAL
CIP=$CIP
KIMLIK=$KIMLIK
YAZMAC=$YAZMAC
BAR0_TAM=$BAR0
EK_AYGITLAR="$EK"
USB_TEKTEK=$TEK
GEREKEN_MB=$((${ram:-8192} + 700))
DOSYALAR=""
NVRAM=""
SERVISLER=""
DONUS_KOMUTU=""
A
    exit $((KOTU > 0))
fi
echo
if [ $KOTU -gt 0 ]; then m "SONUÇ: $KOTU engel, $UYARI uyarı. [X] satırları çözülmeden kurmayın." "RESULT: $KOTU blockers, $UYARI warnings. Do not install until the [X] lines are solved."; exit 1; fi
m "SONUÇ: engel yok, $UYARI uyarı. Bu, çalışacağının garantisi değildir." "RESULT: no blockers, $UYARI warnings. This is not a guarantee that it will work."
