#!/bin/bash
# gecis.sh'yi sahte bir /sys ve /proc üzerinde, hata senaryolarıyla sınar. Gerçek sisteme dokunmaz.
B=$(cd "$(dirname "$0")" && pwd)
GECTI=0; KALDI=0
kontrol() { if eval "$2"; then GECTI=$((GECTI+1)); else KALDI=$((KALDI+1)); echo "  KALDI: $1"; fi; }

senaryo() ( # $1 ad, $2 bozulacak adım, $3 beklenen al sonucu
    K=$(mktemp -d "$B/sinama.XXXX"); BOZ=$2
    export SYS=$K/sys PROC=$K/proc DURUM=$K/run YEDEK=$K/yedek GUNLUK=$K/log LIBVIRT_RUN=$K/lv PACMAN_KILIT=$K/db.lck QEMU_GUNLUK=$K/qlog KISA=0 HIZ=1 AYAR=$K/ayar
    mkdir -p $SYS/bus/pci/drivers/{amdgpu,snd_hda_intel,vfio-pci} $SYS/class/vtconsole/vtcon{0,1} $PROC $LIBVIRT_RUN $K/dosya
    P=$SYS/bus/pci; n=0
    for d in 0000:0a:00.0 0000:0a:00.1 0000:0c:00.4 0000:0c:00.3; do
        n=$((n+1)); mkdir -p $P/devices $K/grup/$n/devices/$d
        case $d in *:0a:*) y=$SYS/devices/pci0000:00/0000:00:01.1/0000:08:00.0/0000:09:00.0/$d ;; *) y=$SYS/devices/pci0000:00/$d ;; esac
        mkdir -p $y; ln -s $y $P/devices/$d; ln -s $K/grup/$n $P/devices/$d/iommu_group
        : >$P/devices/$d/driver_override; ln -s $P/drivers/snd_hda_intel $P/devices/$d/driver
    done
    KP=$SYS/devices/pci0000:00/0000:00:01.1; mkdir -p $KP/power; ln -s $KP $P/devices/0000:00:01.1; ln -s $KP/0000:08:00.0 $P/devices/0000:08:00.0; ln -s $KP/0000:08:00.0/0000:09:00.0 $P/devices/0000:09:00.0
    canli() { printf '\x02\x10\xff\x73' >$P/devices/0000:0a:00.0/config; }
    olu() { printf '\xff\xff\xff\xff' >$P/devices/0000:0a:00.0/config; }
    canli; mkdir -p $YEDEK; [ -n "${4:-}" ] && echo $4 >$YEDEK/bar0
    ln -sfn $P/drivers/amdgpu $P/devices/0000:0a:00.0/driver; mkdir -p $P/devices/0000:0a:00.0/drm/card1
    : >$P/devices/0000:0a:00.0/resource0_resize; : >$P/devices/0000:0a:00.0/resource2_resize
    printf '%s\n' '0x0000000600000000 0x00000007ffffffff 0x14220c' '0x0 0x0 0x0' '0x00000005f0000000 0x00000005ffffffff 0x14220c' >$P/devices/0000:0a:00.0/resource
    echo '(S) dummy device' >$SYS/class/vtconsole/vtcon0/name; echo 1 >$SYS/class/vtconsole/vtcon0/bind
    echo '(M) frame buffer device' >$SYS/class/vtconsole/vtcon1/name; echo 1 >$SYS/class/vtconsole/vtcon1/bind
    echo 'amdgpu 1 0 - Live' >$PROC/modules; echo 'MemAvailable: 14900000 kB' >$PROC/meminfo
    [ "$BOZ" = kalan_oturum ] && echo 'MemAvailable: 10100000 kB' >$PROC/meminfo
    [ "$BOZ" = bellek ] && echo 'MemAvailable: 10000000 kB' >$PROC/meminfo
    : >$K/dosya/d; : >$K/dosya/n; : >$K/dosya/o
    cat >$AYAR <<AYARLAR
MAKINE=ornek-gpu PENCERELI=ornek GPU=0000:0a:00.0 GPU_SES=0000:0a:00.1 EK_AYGITLAR="0000:0c:00.4 0000:0c:00.3"
KOK=0000:00:01.1 DAL=0000:08:00.0 CIP=0000:09:00.0 KIMLIK=0210ff73 YAZMAC=evet BAR0_TAM=13 GEREKEN_MB=10940
DOSYALAR="$K/dosya/d $K/dosya/o" NVRAM=$K/dosya/n SERVISLER="lactd waydroid-container"
AYARLAR
    . "$B/../dosyalar/gecis.sh"
    KART_SES=0000:0c:00.4 USB_DEN=0000:0c:00.3
    echo calisiyor >$K/dm
    mkdir -p $SYS/power/suspend_stats; echo 'freeze mem' >$SYS/power/state; echo 's2idle [deep]' >$SYS/power/mem_sleep; echo 0 >$SYS/power/suspend_stats/success
    [ "$BOZ" = pencereli ] && { echo 77 >$LIBVIRT_RUN/ornek.pid; mkdir $PROC/77; }
    [ "$BOZ" = baska ] && { : >$LIBVIRT_RUN/baska.xml; echo 78 >$LIBVIRT_RUN/baska.pid; mkdir $PROC/78; }
    [ "$BOZ" = donus_komutu ] && DONUS_KOMUTU="/bin/ornek komut"
    [ "$BOZ" = usb_disk ] && { mkdir -p $SYS/block $P/devices/0000:0c:00.3/usb/sdx; ln -s $P/devices/0000:0c:00.3/usb/sdx $SYS/block/sdx; echo '/dev/sdx1 /run/media/x ext4 rw 0 0' >$PROC/mounts; }
    [ "$BOZ" = pacman ] && : >$PACMAN_KILIT
    [ "$BOZ" = grup ] && ln -s $K/grup/1 $K/grup/1/devices/0000:99:00.0

    bagla() { # sahte çekirdek: aygıta uygun sürücüyü bağla
        local o; o=$(cat $P/devices/$1/driver_override)
        [ -e $P/devices/$1/driver ] && return
        if [ "$o" = vfio-pci ]; then [ "$BOZ" = vfio ] && return; ln -s $P/drivers/vfio-pci $P/devices/$1/driver
        elif [ "$1" = 0000:0a:00.0 ]; then
            modul_var amdgpu && [ "$BOZ" != surucu_coker ] && { [ "$BOZ" != kart_rescan ] || [ "$(wc -l <$K/uyku)" -ge 2 ]; } && [ ! -e $K/kart_olu ] && { ln -s $P/drivers/amdgpu $P/devices/$1/driver; mkdir -p $P/devices/$1/drm/card1; }
        else ln -s $P/drivers/snd_hda_intel $P/devices/$1/driver; fi; return 0; }
    yaz_ham() { # yaz'ın kendisi (süre sınırı) gerçek; yalnızca çekirdeğe yazma sahte
        case $1 in
            */driver/unbind)
                if [ "$2 $(surucu $2)" = "0000:0a:00.0 vfio-pci" ]; then
                    case $BOZ in unbind_takildi) sleep 20 ;; kart_dustu|kart_hic|reset_takildi) olu; : >$K/kart_olu ;; esac
                fi
                rm $P/devices/$2/driver ;;
            */drivers_probe) bagla $2 ;;
            */resource[02]_resize) # gerçek çekirdek gibi: sürücü bağlıyken reddeder
                [ -e $P/devices/0000:0a:00.0/driver ] && return 1
                [ "$BOZ" = bar_donus ] && [ -e $K/kucuk ] && return 1
                [ "$BOZ" = bar_donus ] && [[ $1 = *resource2* ]] && : >$K/kucuk
                [ "$BOZ" = bar2 ] && [[ $1 = *resource2* ]] && return 1
                local n=1; [[ $1 = *resource2* ]] && n=3
                sed -i "${n}s/.*/$(printf '0x400000000 0x%x 0x14220c' $(( 0x400000000 + (1048576 << $2) - 1 )))/" $P/devices/0000:0a:00.0/resource ;;
            */remove) rm -f $P/devices/0000:0a:00.{0,1}/driver; olu ;;
            */0000:09:00.0/reset_subordinate) echo x >>$K/on_reset
                [ -e $P/devices/0000:0a:00.0/driver ] && return 1
                [ "$BOZ" = on_olu ] && { olu; : >$K/kart_olu; }; return 0 ;;
            */reset_subordinate) : >$K/yuva; [ "$BOZ" = reset_takildi ] && sleep 20
                case $BOZ in on_olu) rm -f $K/kart_olu ;; esac ;;
            */rescan) [ -e $K/kart_olu ] && return 0
                canli # sıfırlanan kart küçük BAR ile gelir
                sed -i '1s/.*/0x400000000 0x40fffffff 0x14220c/' $P/devices/0000:0a:00.0/resource
                bagla 0000:0a:00.0; bagla 0000:0a:00.1 ;;
            *) echo "$2" >$1 ;;
        esac; }
    modprobe() {
        case "$*" in
            "-r amdgpu") [ "$BOZ" = gec_konsol ] && [ ! -e $K/devraldi ] && { : >$K/devraldi; echo 1 >$SYS/class/vtconsole/vtcon1/bind; }
                         [ "$(cat $SYS/class/vtconsole/vtcon1/bind)" = 1 ] && return 1
                         [ "$BOZ" = modul ] && return 1; [ "$BOZ" = takilma ] && { sleep 20; return 1; }
: >$PROC/modules; rm -rf $P/devices/0000:0a:00.0/{driver,drm}
                         ;;
            amdgpu) echo "$(bar_mb 0) $(bar_mb 2)" >$K/yuklenirken; echo 'amdgpu 1 0 - Live' >$PROC/modules; [ -z "$(cat $P/devices/0000:0a:00.0/driver_override)" ] && bagla 0000:0a:00.0 ;;
        esac; return 0; }
    python3() { # sahte kart_yazmac.py: $2 yolu, $3 komut
        [ "$BOZ" = okunamadi ] && return 3
        [ "$BOZ" = temiz ] && return 0
        [ -e $K/kart_olu ] && return 1
        case $BOZ in
            iki_uyku) [ -e $K/uyku ] && [ "$(wc -l <$K/uyku)" -ge 2 ] && return 0; return 1 ;;
            hic_temizlenmez) return 1 ;;
        esac
        [ -e $K/uyudu ]; }
    rtcwake() { echo x >>$K/uyku
        [ "$BOZ" = reset_takildi ] && sleep 20
        [ "$BOZ" = uyumaz ] && return 1
        [ "$BOZ" = ilk_uyku ] && [ "$(wc -l <$K/uyku)" = 1 ] && return 1
        [ -e $P/devices/0000:0a:00.0/driver ] && echo "SÜRÜCÜ BAĞLIYKEN UYUDU" >>$K/kotu
        : >$K/uyudu; wc -l <$K/uyku >$SYS/power/suspend_stats/success; echo "$4" >>$K/sureler
        [ "$BOZ" = kart_hic ] || { rm -f $K/kart_olu; canli; }; return 0; }
    journalctl() { [ "$BOZ" = surucu_coker ] && [ -e $K/yuklenirken ] && echo "kernel BUG at gmc_v10_0.c:460!"; return 0; }
    systemd-run() { case "$*" in *--unit=tek-gpu-donus*"/bin/ornek komut") [ -e $DURUM/alindi ] || echo x >>$K/donus_komutu ;; *) echo x >>$K/soncare ;; esac; }
    modinfo() { [ "$BOZ" != modinfo ]; }
    fuser() { :; }
    loginctl() { [ "$BOZ" = kalan_oturum ] && return 0; case "$*" in list-sessions*) echo "1 1000 k seat0";; *Seat*) echo seat0;; *User*) echo 1000;; esac; }
    timeout() { shift; "$@"; }
    systemctl() {
        case "$*" in
            reboot*) echo x >>$K/yeniden ;;
            "list-units user@"*) [ "$BOZ" = kalan_oturum ] && [ ! -e $K/durduruldu ] && echo "user@1000.service loaded active running x" ;;
            "stop --no-block user@1000.service") : >$K/durduruldu; [ "$BOZ" = kalan_oturum ] && echo 'MemAvailable: 14900000 kB' >$PROC/meminfo ;;
            is-system-running) echo running ;;
            "is-active -q lactd") return 0 ;;
            "is-active -q waydroid-container") return 1 ;;
            is-active*user@*) echo inactive; return 3 ;;
            "stop display-manager.service") [ "$BOZ" = dm ] && return 1; echo durdu >$K/dm ;;
            "start --no-block display-manager.service") echo calisiyor >$K/dm ;;
        esac; return 0; }

    al 2>/dev/null; s=$?
    echo "- $1 (al=$s)"
    kontrol "al sonucu $3 olmalı" "[ $s = $3 ]"
    if [ $s = 0 ]; then
        kontrol "masaüstü durmuş" "grep -q durdu $K/dm"
        kontrol "ekran ve kart sesi vfio'da, HDMI sesi boşta" "[ \"\$(surucu $GPU) \$(surucu $GPU_SES) \$(surucu $KART_SES)\" = 'vfio-pci  vfio-pci' ]"
        kontrol "USB denetleyicisi vfio'da" "[ \"\$(surucu $USB_DEN)\" = vfio-pci ]"
        kontrol "vtcon ayrılmış" "[ \$(cat $SYS/class/vtconsole/vtcon1/bind) = 0 ]"
        kontrol "BAR0 ${5:-256}, BAR2 8 MB" "[ \"\$(bar_mb 0) \$(bar_mb 2)\" = '${5:-256} 8' ]"
        kontrol "açılış öncesi bir sıfırlama" "[ \"\$(wc -l <$K/on_reset)\" = 1 ]"
        : >$DURUM/calisti; echo 'shutting down, reason=shutdown' >$QEMU_GUNLUK
        case $BOZ in dugme) : >$DURUM/dugme ;; coktu) echo 'shutting down, reason=crashed' >$QEMU_GUNLUK ;; sure) : >$DURUM/sure ;; esac
        ver hook 2>/dev/null; vs=$?
        case $BOZ in kart_hic|reset_takildi|unbind_takildi|hic_temizlenmez|surucu_coker|uyumaz)
            ver 2>/dev/null
            kontrol "ver hata bildirmeli" "[ $vs = 1 ]"
            kontrol "bir kez yeniden başlatma istenmeli" "[ \"\$(wc -l <$K/yeniden)\" = 1 ]"
            kontrol "son çare kurulmalı" "[ -e $K/soncare ]"
            case $BOZ in hic_temizlenmez|uyumaz) kontrol "temizlenmemiş kartta sürücü yüklenmemeli" "[ ! -e $K/yuklenirken ]" ;; esac
            kontrol "konuk sonrası veriyolu ya da yuva sıfırlaması yok" "[ ! -e $K/yuva ] && [ \"\$(wc -l <$K/on_reset)\" = 1 ]"
            [ "$BOZ" = surucu_coker ] && kontrol "çökme günlükte" "grep -q 'çekirdekte çöktü' $GUNLUK"
            kontrol "kartsız giriş ekranı açılmamalı" "grep -q durdu $K/dm"
            kontrol "bekçi için işaret kalmalı" "[ -e $DURUM/alindi ]"
            [ "$KALDI" -gt 0 ] && { echo "  günlük: $K/log"; exit 1; }
            rm -rf -- "$K"; exit 0 ;;
        esac
        case $BOZ in
            temiz) kontrol "temiz kartta uyku yok" "[ ! -e $K/uyku ]" ;;
            -|ilk_uyku) kontrol "8 saniyelik uykuyla temizlendi" "grep -q 'temizlendi (uyku' $GUNLUK && [ \"\$(cat $K/sureler)\" = 8 ]" ;;
            iki_uyku) kontrol "kısa uyku yetmeyince uzunu" "grep -q 'temizlendi (uyku' $GUNLUK && [ \"\$(tr '\n' ' ' <$K/sureler)\" = '8 20 ' ]" ;;
            okunamadi) kontrol "okunamayınca uyku yeter" "grep -q 'durumu okunamadı' $GUNLUK && [ -e $K/uyudu ]" ;;
            kart_rescan) kontrol "sürücü açamayınca uykuyla ikinci deneme" "grep -q 'bir kez daha denenecek' $GUNLUK && [ -e $K/uyudu ]" ;;
        esac
        kontrol "konuk sonrası veriyolu ya da yuva sıfırlaması yok" "[ ! -e $K/yuva ] && [ \"\$(wc -l <$K/on_reset)\" = 1 ]"
        kontrol "uyurken karta sürücü bağlı değil" "[ ! -e $K/kotu ]"
        kontrol "ver başarılı" "[ $vs = 0 ]"
        ver 2>/dev/null; kontrol "ikinci ver zararsız" "[ $? = 0 ]"
    fi
    kontrol "masaüstü çalışıyor" "grep -q calisiyor $K/dm"
    kontrol "yeniden başlatma istenmemeli" "[ ! -e $K/yeniden ]"
    [ "$BOZ" = kart_dustu ] && kontrol "düşme günlükte" "grep -q 'veriyolundan düşmüş' $GUNLUK"
    if :; then
        kontrol "kart amdgpu'da" "[ \"\$(surucu $GPU)\" = amdgpu ]"
        kontrol "sesler snd_hda_intel'de" "[ \"\$(surucu $GPU_SES) \$(surucu $KART_SES)\" = 'snd_hda_intel snd_hda_intel' ]"
        kontrol "USB denetleyicisi Linux'ta" "[ \"\$(surucu $USB_DEN)\" = snd_hda_intel ]"
        kontrol "driver_override boş" "[ -z \"\$(cat $P/devices/*/driver_override)\" ]"
        kontrol "vtcon geri" "[ \$(cat $SYS/class/vtconsole/vtcon1/bind) = 1 ]"
    fi
    [ "$BOZ" = donus_komutu ] && kontrol "dönüş komutu bir kez, geçiş bittikten sonra" "[ \"\$(wc -l <$K/donus_komutu)\" = 1 ]"
    if [ "$BOZ" = bar_donus ]; then kontrol "BAR dönmediği günlükte" "grep -q 'BAR0 eski boyutuna dönmedi' $GUNLUK"
    else
        kontrol "BAR'lar tam boyutta" "[ \"\$(bar_mb 0) \$(bar_mb 2)\" = '8192 256' ]"
        kontrol "amdgpu yüklenmeden önce tam boyutta" "[ ! -e $K/yuklenirken ] || [ \"\$(cat $K/yuklenirken)\" = '8192 256' ]"
    fi
    [ -n "${6:-}" ] && kontrol "BAR durumu $6" "[ \"\$(bar_durum)\" = $6 ]"
    [ -n "${7:-}" ] && kontrol "onay $7" "[ \$([ -e $YEDEK/onayli ] && echo var || echo yok) = $7 ]"
    kontrol "durum işareti kalkmış" "[ ! -e $DURUM/alindi ]"
    [ "$KALDI" -gt 0 ] && { echo "  günlük: $K/log"; exit 1; }
    rm -rf -- "$K"; exit 0
)

# Senaryoların her biri kendi klasöründe çalışır; hepsi aynı anda, çıktıları sırayla.
H=0; SONUC=$(mktemp -d); PIDLER=(); trap 'rm -rf -- "$SONUC"' EXIT
kos() { senaryo "$@" >"$SONUC/$(printf %02d ${#PIDLER[@]})" 2>&1 & PIDLER+=($!); }
kos "sorunsuz gidiş dönüş, içeriden kapatma onay sayılır" - 0 "" 256 kucuk var
kos "süre sınırıyla kapandı: onay yok" sure 0 "" 256 kucuk yok
kos "güç düğmesiyle kapandı: onay yok" dugme 0 "" 256 kucuk yok
kos "çöktü: onay yok" coktu 0 "" 256 kucuk yok
kos "IOMMU grubunda yabancı aygıt var" grup 1
kos "bağlı USB diski var" usb_disk 1
kos "pencereli konuk açık" pencereli 1
kos "başka bir sanal makine açık" baska 1
kos "dönüşte isteğe bağlı komut çalışıyor" donus_komutu 0
kos "pacman çalışıyor" pacman 1
kos "çekirdek modülleri yok" modinfo 1
kos "görüntü yöneticisi durmuyor" dm 1
kos "bellek yetersiz" bellek 1
kos "amdgpu bırakılmıyor" modul 1
kos "modül kaldırma çekirdekte takılıyor" takilma 1
kos "metin konsolu kartı sonradan devralıyor" gec_konsol 0
kos "BAR2 küçültülemiyor" bar2 1
kos "dönüşte BAR büyütülemiyor, masaüstü yine açılmalı" bar_donus 0 kucuk 256
kos "vfio bağlanmıyor" vfio 1
kos "sürücü ilk seferde kartı açamıyor, uykudan sonra açıyor" kart_rescan 0
kos "kart vfio bırakılırken düşüyor, uykuyla dönüyor" kart_dustu 0
kos "dönüşte kart hiç gelmiyor: yeniden başlat" kart_hic 0
kos "uyku komutu takılıyor: yeniden başlat" reset_takildi 0
kos "açılış öncesi sıfırlamada kart düşüyor, geri geliyor" on_olu 1 dene "" dene
kos "tam BAR ilk deneme başarılı" - 0 dene 8192 tam
kos "tam BAR: güç düğmesiyle kapatıldı, küçüğe dönülüyor" dugme 0 dene 8192 kucuk
kos "tam BAR: sanal makine çöktü, küçüğe dönülüyor" coktu 0 dene 8192 kucuk
kos "yarıda kalmış deneme: bu kez küçük" - 0 deniyor 256 kucuk
kos "küçük ayar kalıcı" - 0 kucuk 256 kucuk
kos "onaylı tam ayar güç düğmesiyle bozulmaz" dugme 0 tam 8192 tam
kos "geçiş yarıda kalırsa BAR denemesi harcanmaz" bellek 1 dene "" dene
kos "oturum kapandı ama kullanıcı hizmetleri yaşıyor" kalan_oturum 0
kos "vfio'dan ayırma takılıyor: yeniden başlat" unbind_takildi 0
kos "dönüş: kart zaten temiz" temiz 0
kos "dönüş: kısa uyku yetmiyor, uzunu temizliyor" iki_uyku 0
kos "dönüş: ilk uyku bozuluyor, ikincisi oluyor" ilk_uyku 0
kos "dönüş: bilgisayar uyumuyor: sürücü yüklenmez, yeniden başlat" uyumaz 0
kos "dönüş: yazmaçlar okunamıyor" okunamadi 0
kos "dönüş: kart hiç temizlenmiyor: sürücü yüklenmez" hic_temizlenmez 0
kos "dönüş: amdgpu çekirdekte çöküyor: son çare" surucu_coker 0
for p in "${PIDLER[@]}"; do wait "$p" || H=1; done
cat "$SONUC"/*; echo "${#PIDLER[@]} senaryo"
[ $H = 0 ] && echo "HEPSİ GEÇTİ" || echo "HATA VAR"
exit $H
