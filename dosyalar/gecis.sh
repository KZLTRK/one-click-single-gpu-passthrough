#!/bin/bash
# Tek ekran kartını Linux ile bir sanal makine (konuk) arasında taşır.
#   al       masaüstünü kapat, kartı vfio-pci'ye ver (libvirt prepare/begin)
#   ver      kartı geri al, masaüstünü başlat         (libvirt release/end, bekçi)
#   denetle  hiçbir şeyi değiştirmeden ön koşullara bak
#   baslat   tek-gpu.service'in çağırdığı tam geçiş
#   bar      konuğa verilecek BAR0: "bar tam" tam boyu dener, "bar kucuk" 256 MB'a döner, yalın hali durumu yazar
#   sure     15 dakikalık deneme sınırı: "sure ac", "sure kapat", yalın hali durumu yazar
#   masaustu kart Linux'ta ve bir görüntü programı onu kullanıyor mu (bekçi sorar)
set -u

AYAR=${AYAR:-/etc/tek-gpu/ayar.conf}
[ -r "$AYAR" ] || { echo "tek-gpu: ayar dosyası yok: $AYAR" >&2; exit 2; }
# shellcheck disable=SC1090
. "$AYAR"      # MAKINE, GPU, GPU_SES, EK_AYGITLAR, KOK, DAL, CIP, KIMLIK, DOSYALAR, NVRAM ... (ayar.conf.ornek)
for v in MAKINE GPU GPU_SES KOK DAL CIP KIMLIK GEREKEN_MB BAR0_TAM; do
    [ -n "${!v:-}" ] || { echo "tek-gpu: $AYAR içinde $v boş" >&2; exit 2; }
done
PENCERELI=${PENCERELI:-} EK_AYGITLAR=${EK_AYGITLAR:-} DOSYALAR=${DOSYALAR:-} NVRAM=${NVRAM:-} SERVISLER=${SERVISLER:-} DONUS_KOMUTU=${DONUS_KOMUTU:-} YAZMAC=${YAZMAC:-hayir}
BAR0_KUCUK=8       # 2^n MB: 256 MB, çalıştığı bilinen ayar

SYS=${SYS:-/sys}
PROC=${PROC:-/proc}
DURUM=${DURUM:-/run/tek-gpu}
YEDEK=${YEDEK:-/var/lib/tek-gpu}
GUNLUK=${GUNLUK:-/var/log/tek-gpu.log}
LIBVIRT_RUN=${LIBVIRT_RUN:-/run/libvirt/qemu}
QEMU_GUNLUK=${QEMU_GUNLUK:-/var/log/libvirt/qemu/$MAKINE.log}
PACMAN_KILIT=${PACMAN_KILIT:-/var/lib/pacman/db.lck}
ARAC=${ARAC:-/usr/local/lib/tek-gpu}
KISA=${KISA:-1}    # bekleme birimi (sn); sınamada 0
HIZ=${HIZ:-20}     # süre sınırı denetimi, saniyede kaç kez; sınamada 1

PCI=$SYS/bus/pci

gunluk() { printf '%s [%s] %s\n' "$(date '+%F %T')" "$$" "$*" >>"$GUNLUK"; sync "$GUNLUK" 2>/dev/null; }
hata()   { gunluk "HATA: $*"; echo "tek-gpu: $*" >&2; }

sureli() { # $1 sn içinde bitmezse beklemeyi bırakır (124). Çekirdekte takılan süreç öldürülemediğinden
    local sn=$1 p i   # "timeout" yetmez. Çıktı ve kilit devredilmez; yoksa libvirt takılanı bekler.
    shift
    "$@" </dev/null >>"$GUNLUK" 2>&1 9>&- & p=$!
    for ((i = 0; i < sn * HIZ; i++)); do
        kill -0 "$p" 2>/dev/null || { wait "$p"; return; }
        sleep 0.05
    done
    hata "süre doldu ($sn sn): $*"
    kill "$p" 2>/dev/null
    return 124
}
yaz_ham() { printf '%s\n' "$2" >"$1"; }
yaz()     { gunluk "yaz $2 > $1"; sureli "${3:-15}" yaz_ham "$1" "$2"; }
surucu() { local l; l=$(readlink "$PCI/devices/$1/driver") && basename "$l"; }
modul_var() { grep -q "^$1 " "$PROC/modules"; }

calisiyor() {
    local p
    p=$(cat "$LIBVIRT_RUN/$1.pid" 2>/dev/null) || return 1
    [ -n "$p" ] && [ -d "$PROC/$p" ]
}

kart_kullananlar() { # systemd ve logind dışında kartı açık tutanlar
    local p ad
    for p in $(fuser "$SYS"/../dev/dri/card* "$SYS"/../dev/dri/renderD* "$SYS"/../dev/kfd 2>/dev/null); do
        ad=$(cat "$PROC/$p/comm" 2>/dev/null)
        [ "$p" = 1 ] || [ "$ad" = systemd-logind ] || echo "$p"
    done | sort -un
}

denetle() {
    local m d g u
    [ "$(systemctl is-system-running 2>/dev/null)" = stopping ] && { hata "Bilgisayar kapanıyor."; return 1; }
    [ -n "$PENCERELI" ] && calisiyor "$PENCERELI" && { hata "Aynı diski kullanan $PENCERELI açık. Önce onu kapatın."; return 1; }
    calisiyor "$MAKINE" && { hata "$MAKINE zaten çalışıyor."; return 1; }
    for u in "$LIBVIRT_RUN"/*.xml; do # kartı ya da belleği kullanabilir; masaüstü kapanmadan söylenir
        u=${u##*/}; u=${u%.xml}
        [ "$u" != "$MAKINE" ] && calisiyor "$u" && { hata "Başka bir sanal makine ($u) açık. Önce onu kapatın."; return 1; }
    done
    [ -e "$DURUM/alindi" ] && { hata "Önceki geçiş hâlâ geri alınmamış ($DURUM/alindi)."; return 1; }
    [ -e "$PACMAN_KILIT" ] && { hata "Paket güncellemesi sürüyor ya da kilidi kalmış; bitmeden geçilmez."; return 1; }
    # Çekirdek güncellenip yeniden başlatılmadıysa modüller bulunamaz ve kart geri alınamaz.
    for m in amdgpu vfio-pci vfio_iommu_type1; do
        modinfo "$m" >/dev/null 2>&1 || { hata "$m modülü çalışan çekirdek için yok. Bilgisayarı bir kez yeniden başlatın."; return 1; }
    done
    for u in $DOSYALAR; do
        [ -e "$u" ] || { hata "Gerekli dosya yok: $u"; return 1; }
    done
    [ "$(surucu $GPU)" = amdgpu ] || { hata "Ekran kartı $GPU adresinde ya da amdgpu sürücüsünde değil."; return 1; }
    for d in $GPU $GPU_SES $EK_AYGITLAR; do
        [ -d "$PCI/devices/$d/iommu_group" ] || { hata "$d için IOMMU grubu yok."; return 1; }
        for g in "$PCI/devices/$d/iommu_group/devices/"*; do
            case " $GPU $GPU_SES $EK_AYGITLAR " in
                *" ${g##*/} "*) ;;
                *) hata "IOMMU grubu değişmiş: $d ile ${g##*/} aynı grupta."; return 1 ;;
            esac
        done
    done
    for d in "$SYS"/block/*; do # üstünde bağlı disk varken denetleyici koparılmaz: veri kaybı olur
        m=$(readlink -f "$d"); u=""
        for g in $EK_AYGITLAR; do case $m in */"$g"/*) u=1 ;; esac; done
        [ -n "$u" ] || continue
        grep -q "^/dev/${d##*/}" "$PROC/mounts" 2>/dev/null &&
            { hata "${d##*/} diski, konuğa verilecek denetleyicide ve kullanımda. Önce güvenle çıkarın."; return 1; }
    done
    return 0
}

usb_geri() { # konuktan dönen USB aygıtları (zorla kapatmada) sürücüsüz kalabilir; yeniden tanıtılır
    local a
    for a in "$SYS"/bus/usb/devices/*:*; do
        [ -e "$a" ] && [ ! -e "$a/driver" ] && yaz "$SYS/bus/usb/drivers_probe" "${a##*/}" 5
    done
    return 0
}

modprobe_sureli() { # 2: çekirdekte takıldı
    sureli 60 modprobe "$@"; local s=$?
    [ $s = 124 ] && return 2
    return $s
}

modul_kaldir() {
    modprobe_sureli -r amdgpu; [ $? = 2 ] && return 2
    ! modul_var amdgpu
}

oturumlari_kapat() {
    local s u uidler="" i
    for s in $(loginctl list-sessions --no-legend | awk '{print $1}'); do
        [ "$(loginctl show-session "$s" -p Seat --value)" = seat0 ] || continue
        uidler="$uidler $(loginctl show-session "$s" -p User --value)"
        gunluk "oturum kapatılıyor: $s"
        loginctl terminate-session "$s" 2>>"$GUNLUK"
    done
    # Oturum bizden önce kapandıysa listede görünmez, ama kullanıcı hizmetleri 10 sn daha yaşar: kartı
    # açar, 1,5 GB bellek tutar. Çalışan bütün kullanıcı yöneticileri de kapatılır.
    uidler="$uidler $(systemctl list-units 'user@*.service' --plain --no-legend 2>/dev/null | sed -n 's/^user@\([0-9]*\)\.service.*/\1/p')"
    for u in $(printf '%s\n' $uidler | sort -un); do
        [ "$u" -ge 1000 ] || continue
        systemctl stop --no-block "user@$u.service" 2>>"$GUNLUK"
        for i in $(seq 25); do
            systemctl is-active -q "user@$u.service" || [ "$(systemctl is-active "user@$u.service")" = deactivating ] || break
            sleep "$KISA"
        done
        case $(systemctl is-active "user@$u.service") in
            inactive|failed) ;;
            *) gunluk "user@$u süresinde kapanmadı, zorlanıyor"
               systemctl kill -s KILL "user@$u.service" 2>>"$GUNLUK" ;;
        esac
    done
}

bar_mb() { # ekran kartının BAR boyutu, MB
    local a b _
    read -r a b _ < <(tail -n "+$(( $1 + 1 ))" "$PCI/devices/$GPU/resource" 2>/dev/null)
    echo $(( (b - a + 1) / 1048576 ))
}

bar_ayarla() { # $1 BAR, $2 boyut (2^n MB). Karta hiçbir sürücü bağlı değilken çağrılır.
    [ "$(bar_mb "$1")" = $(( 1 << $2 )) ] && return 0
    [ -e "$PCI/devices/$GPU/resource$1_resize" ] && yaz "$PCI/devices/$GPU/resource$1_resize" "$2"
    [ "$(bar_mb "$1")" = $(( 1 << $2 )) ]
}

bar_ust() { # BAR boyutunun 2 tabanında üssü (MB)
    local mb i=0
    mb=$(bar_mb "$1"); while [ $(( 1 << i )) -lt "$mb" ]; do i=$((i + 1)); done
    echo "$i"
}

# Konukta tam BAR denemesinin durumu, $YEDEK/bar0 içinde:
#   dene (dosya yokken de), deniyor, tam (çalıştığı görüldü), kucuk (olmadı)
bar_durum() { cat "$YEDEK/bar0" 2>/dev/null || echo kucuk; }
bar_durum_yaz() { mkdir -p "$YEDEK"; echo "$1" >"$YEDEK/bar0"; sync "$YEDEK/bar0"; gunluk "konuk BAR0 durumu: $1"; }
bar_sec() {
    # "deniyor" kalmışsa bilgisayar deneme sürerken kapanmıştır; başarısız sayılır.
    [ "$(bar_durum)" = deniyor ] && bar_durum_yaz kucuk
    if [ "$(bar_durum)" = kucuk ]; then KONUK_BAR0=$BAR0_KUCUK; else KONUK_BAR0=$BAR0_TAM; fi
}
bar_sonuc() { # konuk kapanınca: kendi menüsünden kapatıldıysa görüntü vardı. Güç düğmesi, çökme: olmadı.
    [ "$(bar_durum)" = deniyor ] || return 0
    if [ -e "$DURUM/calisti" ] && [ ! -e "$DURUM/dugme" ] &&
        tail -n 1 "$QEMU_GUNLUK" 2>/dev/null | grep -q 'reason=shutdown'; then
        bar_durum_yaz tam
    else
        bar_durum_yaz kucuk
    fi
}

onay_sonuc() { # süre dolmadan ve güç düğmesi kullanılmadan, konuğun kendisinden kapatıldıysa görüntü vardı
    if [ -e "$DURUM/calisti" ] && [ ! -e "$DURUM/dugme" ] && [ ! -e "$DURUM/sure" ] &&
        tail -n 1 "$QEMU_GUNLUK" 2>/dev/null | grep -q 'reason=shutdown'; then
        [ -e "$YEDEK/onayli" ] || { : >"$YEDEK/onayli"; gunluk "görüntü onaylandı; süre sınırı kaldırıldı"; }
    fi
    return 0
}

bar_geri() { # Linux'taki boyutları amdgpu yüklenmeden geri getirir. Hatası dönüşü hiçbir zaman durdurmaz.
    local n u
    [ -s "$DURUM/bar" ] || return 0
    [ -z "$(surucu $GPU)" ] || { gunluk "BAR'lara dokunulmadı: karta sürücü bağlı"; return 0; }
    while read -r n u; do
        bar_ayarla "$n" "$u" || gunluk "UYARI: BAR$n eski boyutuna dönmedi ($(bar_mb "$n") MB, beklenen $(( 1 << u )) MB)"
    done <"$DURUM/bar"
    gunluk "amdgpu öncesi: BAR0=$(bar_mb 0) MB, BAR2=$(bar_mb 2) MB"
    return 0
}

rom_bak() { # yalnızca tanı: kartın kendi ROM'u okunuyor ve UEFI bölümü var mı
    local r=$PCI/devices/$GPU/rom h=$YEDEK/kart-rom.bin
    [ -e "$r" ] || { gunluk "UYARI: kartta ROM dosyası yok"; return 0; }
    yaz "$r" 1; timeout 10 cat "$r" >"$h.yeni" 2>>"$GUNLUK"; yaz "$r" 0
    if [ "$(head -c2 "$h.yeni" | od -An -tx1 | tr -d ' \n')" = 55aa ]; then
        mv "$h.yeni" "$h"; gunluk "ROM okundu: $(stat -c %s "$h") bayt -> $h"
    else
        gunluk "UYARI: ROM okunamadı; konuğun sürücüsü yüklenene kadar ekran siyah kalabilir"
    fi
    return 0
}

konsol_ayir() { # metin konsolu kartı sonradan da devralabilir; her denemeden önce çağrılır
    local v
    for v in "$SYS"/class/vtconsole/vtcon*; do
        if grep -q 'frame buffer' "$v/name" && [ "$(cat "$v/bind")" = 1 ]; then
            grep -qxF "$v" "$DURUM/vtcon" || echo "$v" >>"$DURUM/vtcon"
            yaz "$v/bind" 0
        fi
    done
}

al_adimlar() {
    local s d v i p bos m KONUK_BAR0
    for m in vfio vfio_iommu_type1; do modprobe $m 2>>"$GUNLUK" || { hata "$m yüklenemedi"; return 1; }; done
    # disable_idle_d3: kartın derin uykuda kalıp uyanmaması (D3cold) sorununa karşı
    # Ayar yalnızca yüklenirken verilebilir; modül önceden ayarsız yüklendiyse yenilenir.
    [ "$(cat "$SYS/module/vfio_pci/parameters/disable_idle_d3" 2>/dev/null)" = N ] && modprobe -r vfio-pci 2>>"$GUNLUK"
    modprobe vfio-pci disable_idle_d3=1 2>>"$GUNLUK" || { hata "vfio-pci yüklenemedi"; return 1; }
    gunluk "disable_idle_d3=$(cat "$SYS/module/vfio_pci/parameters/disable_idle_d3" 2>/dev/null)"

    for s in $NVRAM; do # Windows 11'de TPM klasörü de burada olabilir
        [ ! -e "$s" ] || { mkdir -p "$YEDEK/son" && cp -a "$s" "$YEDEK/son/" 2>>"$GUNLUK"; } || gunluk "UYARI: yedeklenemedi: $s"
    done

    for s in $SERVISLER; do
        systemctl is-active -q $s && echo $s
    done >"$DURUM/servisler"
    for s in calisti dugme sure; do [ ! -e "$DURUM/$s" ] || mv "$DURUM/$s" "$DURUM/$s.eski"; done
    # Bu işaretten sonra "ver" her aşamadan geri dönebilir.
    : >"$DURUM/alindi"
    systemctl start --no-block tek-gpu-bekci.service

    gunluk "görüntü yöneticisi durduruluyor"
    timeout 40 systemctl stop display-manager.service 2>>"$GUNLUK" || { hata "Görüntü yöneticisi durmadı"; return 1; }
    oturumlari_kapat
    while read -r s; do timeout 30 systemctl stop "$s" 2>>"$GUNLUK"; done <"$DURUM/servisler"

    for i in 1 2 3 4 5 6 7 8; do
        p=$(kart_kullananlar); [ -z "$p" ] && break
        gunluk "kartı kullananlar ($i): $(for v in $p; do printf '%s=%s ' "$v" "$(cat "$PROC/$v/comm" 2>/dev/null)"; done)"
        if [ "$i" -lt 4 ]; then kill -TERM $p 2>/dev/null; else kill -KILL $p 2>/dev/null; fi
        sleep "$KISA"
    done

    for i in $(seq 15); do # kapanan süreçlerin belleği geri gelene kadar
        bos=$(awk '/^MemAvailable/{print int($2/1024)}' "$PROC/meminfo")
        [ "$bos" -ge "$GEREKEN_MB" ] && break
        sleep "$KISA"
    done
    gunluk "boş bellek: $bos MB (gereken $GEREKEN_MB)"
    [ "$bos" -ge "$GEREKEN_MB" ] || { hata "Boş bellek yetersiz ($bos MB)"; return 1; }

    for d in $GPU_SES $EK_AYGITLAR; do
        [ -e "$PCI/devices/$d/driver" ] && yaz "$PCI/devices/$d/driver/unbind" $d
    done
    : >"$DURUM/vtcon"

    # unbind değil modül kaldırma: açık tutamak varsa çekirdek reddeder, çökmez; ayrıca
    # amdgpu'nun gecikmiş temizliğinin vfio verisini silmesi (RX 6600 çökmesi) olanaksızlaşır.
    for i in 1 2 3 4 5; do
        konsol_ayir
        modul_kaldir; v=$?
        [ $v = 0 ] && break
        [ $v = 2 ] && return 1
        gunluk "amdgpu hâlâ kullanımda ($i): $(grep '^amdgpu ' "$PROC/modules" | cut -d' ' -f3)"
        kill -KILL $(kart_kullananlar) 2>/dev/null
        sleep "$(( KISA * 2 ))"
    done
    modul_var amdgpu && { hata "amdgpu sürücüsü bırakılamadı"; return 1; }

    yaz "$PCI/devices/$GPU/d3cold_allowed" 0
    # AMD'nin Windows sürücüsü sanal makinede BAR2 8 MB'tan (2^3) büyükse başlamıyor. BAR0 tam boy
    # kalabilir; olmazsa bar_sonuc sonraki geçişi 256 MB'a indirir. Dönüşte bar_geri ikisini de büyütür.
    bar_sec
    echo "2 $(bar_ust 2)
0 $(bar_ust 0)" >"$DURUM/bar"
    gunluk "bağlantı: $(baglanti)"
    gunluk "Linux'taki boyutlar: BAR0=$(bar_mb 0) MB, BAR2=$(bar_mb 2) MB"
    bar_ayarla 0 "$KONUK_BAR0" || gunluk "UYARI: BAR0 istenen boyuta getirilemedi"
    bar_ayarla 2 3
    gunluk "BAR0=$(bar_mb 0) MB, BAR2=$(bar_mb 2) MB"
    [ "$(bar_mb 2)" -le 8 ] || { hata "BAR2 küçültülemedi; konukta görüntü gelmeyebilir"; return 1; }
    rom_bak

    # Kartın HDMI sesi (GPU_SES) bilerek konuğa VERİLMEZ, sürücüsüz bekler. vfio çıkışta veriyolu
    # sıfırlamasını ancak kartın bütün işlevleri vfio'daysa yapar; AMD'nin Windows sürücüsü çalıştıktan
    # sonra o sıfırlama kartı öldürüyordu. Açılış öncesi sıfırlama zararsızdı ve temiz bir başlangıç
    # için gerekli; onu vfio yerine burada, konuk sürücüsü karta hiç dokunmadan yapıyoruz.
    yaz "$PCI/devices/$CIP/reset_subordinate" 1 30 || gunluk "UYARI: açılış öncesi sıfırlama yapılamadı"
    kart_canli || { hata "Kart açılış öncesi sıfırlamadan dönmedi (kimlik: $(cat "$DURUM/kimlik"))"; return 1; }
    gunluk "sıfırlama sonrası: BAR0=$(bar_mb 0) MB, BAR2=$(bar_mb 2) MB; bağlantı: $(baglanti)"

    for d in $GPU $EK_AYGITLAR; do
        yaz "$PCI/devices/$d/driver_override" vfio-pci
        yaz "$PCI/drivers_probe" $d
        [ "$(surucu $d)" = vfio-pci ] || { hata "$d vfio-pci'ye geçmedi"; return 1; }
    done
    [ "$(surucu $GPU_SES)" != vfio-pci ] || { hata "HDMI sesi vfio-pci'de; dönüşte kart düşerdi"; return 1; }
    [ "$KONUK_BAR0" = "$BAR0_TAM" ] && [ "$(bar_durum)" != tam ] && bar_durum_yaz deniyor
    return 0
}

kilitle() { exec 9>"$DURUM/kilit"; flock -w "$1" 9; }

al() {
    mkdir -p "$DURUM" "$YEDEK"; chmod 700 "$YEDEK"
    gunluk "==== konuğa geçiş başlıyor (çekirdek $(uname -r))"
    kilitle 5 || { hata "Başka bir geçiş işlemi sürüyor"; return 1; }
    denetle || return 1
    if al_adimlar; then
        gunluk "kart konuğa hazır"
        flock -u 9; return 0
    fi
    gunluk "geçiş yarıda kaldı, masaüstü geri getiriliyor"
    ver_adimlar
    flock -u 9; return 1
}

kart_geldi() {
    local i
    for i in $(seq 20); do
        surucu_coktu && return 1
        [ "$(surucu $GPU)" = amdgpu ] && ls "$PCI/devices/$GPU/drm/"card* >/dev/null 2>&1 && return 0
        sleep "$KISA"
    done
    return 1
}

baglanti() { # yuva ile kart ve kart içi köprü ile çip arasındaki hız
    local d
    for d in $DAL $GPU; do
        echo -n "$d $(cat "$PCI/devices/$d/current_link_speed" 2>/dev/null) x$(cat "$PCI/devices/$d/current_link_width" 2>/dev/null); "
    done
}

kimlik_oku() { head -c4 "$PCI/devices/$GPU/config" | od -An -tx1 | tr -d ' \n' >"$DURUM/kimlik"; }
kart_canli() { # "vendor" dosyası önbellekten geldiği için ölü kartta da doğru görünür; config donanımdan okunur
    : >"$DURUM/kimlik"
    [ -e "$PCI/devices/$GPU/config" ] && sureli 10 kimlik_oku
    [ "$(cat "$DURUM/kimlik")" = "$KIMLIK" ]
}

kurtar() { # veriyolundan düşen kartı yuvasından sıfırlayıp yeniden tanıtır. Karta sürücü bağlı olmamalı.
    local tur
    case $(readlink -f "$PCI/devices/$GPU") in
        */$KOK/$DAL/*/$GPU) ;;
        *) gunluk "kart beklenen yolda değil, yuva sıfırlanmadı"; return 1 ;;
    esac
    yaz "$PCI/devices/$KOK/power/control" on
    for tur in 1 2; do
        gunluk "kart kurtarma denemesi $tur"
        # Köprüler de çıkarılır: düşük hıza zorlanmış eski bağlantı ayarları geri yüklenmesin.
        if [ -e "$PCI/devices/$DAL" ]; then
            yaz "$PCI/devices/$DAL/remove" 1 30; [ $? = 124 ] && return 1
        fi
        yaz "$PCI/devices/$KOK/reset_subordinate" 1 30; [ $? = 124 ] && return 1
        sleep "$(( KISA * 3 * tur ))"
        yaz "$PCI/rescan" 1 40; [ $? = 124 ] && return 1
        sleep "$KISA"
        if kart_canli; then gunluk "kart veriyoluna döndü; bağlantı: $(baglanti)"; return 0; fi
        gunluk "kart yanıt vermiyor (kimlik: $(cat "$DURUM/kimlik"))"
    done
    return 1
}

yazmac() { # yalnız Navi 23'te (1002:73ff) denendi; YAZMAC=evet değilse karta sorulmaz, uyku her zaman yapılır
    [ "$YAZMAC" = evet ] || return 3
    # kart vfio'dayken yazmaçlarına bakar: 0 temiz, 1 eski sürücünün izi var, 3 bilinmiyor
    sureli 45 python3 -I "$ARAC/kart_yazmac.py" "$1" $GPU; local s=$?
    case $s in 0|1) return $s ;; *) return 3 ;; esac
}
vfio_bagla() {
    [ "$(surucu $GPU)" = vfio-pci ] && return 0
    yaz "$PCI/devices/$GPU/driver_override" vfio-pci
    yaz "$PCI/drivers_probe" $GPU
    [ "$(surucu $GPU)" = vfio-pci ]
}
vfio_birak() { # 1: çekirdekte takıldı
    if [ "$(surucu $GPU)" = vfio-pci ]; then
        yaz "$PCI/devices/$GPU/driver/unbind" $GPU 30; [ $? = 124 ] && return 1
    fi
    yaz "$PCI/devices/$GPU/driver_override" ""
    return 0
}
yazmac_bak() { local s=3; vfio_bagla && { yazmac oku; s=$?; }; vfio_birak || return 4; return $s; }

uyku_toplam() { python3 -I -c 'import time; print("%.1f" % (time.clock_gettime(7) - time.clock_gettime(1)))'; } # açılıştan beri uyunan sn
uyku_sifirla() { # kartın gücünü gerçekten keser: bilgisayar $1 sn bellekte uyur (S3), RTC alarmıyla kendiliğinden uyanır
    # 8 sn: uykuya giriş 1,4 sn sürüyor (29.12.2026 ölçümü); alarm girişten önce çalarsa uyandırmaz, daha kısaltma.
    local once sonra i sn=${1:-8} u0 u1
    grep -qw mem "$SYS/power/state" && grep -q deep "$SYS/power/mem_sleep" || { gunluk "derin uyku desteklenmiyor"; return 1; }
    vfio_birak || return 1
    [ -z "$(surucu $GPU)" ] || { gunluk "karta sürücü bağlı, uyutulmadı"; return 1; }
    # Düşmüş kartın ayarları ffffffff okunur; uyku onları saklayıp geri yazmasın diye kart önce listeden çıkarılır.
    kart_canli || gunluk "kart veriyolundan düşmüş (kimlik: $(cat "$DURUM/kimlik"))"
    if ! kart_canli && [ -e "$PCI/devices/$DAL" ]; then
        yaz "$PCI/devices/$DAL/remove" 1 30; [ $? = 124 ] && return 1
    fi
    echo deep >"$SYS/power/mem_sleep"; echo 1 >"$SYS/power/pm_debug_messages"
    once=$(cat "$SYS/power/suspend_stats/success")
    gunluk "kartın gücü kesiliyor: $sn saniyelik uyku (son satır buysa bilgisayar uykudan uyanamamıştır)"
    sureli 10 journalctl --sync; sureli 20 sync
    u0=$(uyku_toplam)
    for i in 1 2; do # fare kıpırtısı uykuyu daha başlamadan bozabilir; bir kez yinelenir
        sureli 90 rtcwake -m mem -s "$sn"; [ $? = 124 ] && return 1
        sonra=$(cat "$SYS/power/suspend_stats/success")
        [ "$sonra" != "$once" ] && break
    done
    gunluk "uykudan dönüldü (deneme $i, uyku sayısı $once -> $sonra)"
    u1=$(uyku_toplam)
    gunluk "$(awk -v a="$u0" -v b="$u1" -v s="$sn" 'BEGIN { x = b - a; printf "uyunan %.1f sn, istenen %d sn: %s", x, s, (x < s - 2.5 ? "alarmdan önce, büyük olasılıkla tuşla uyandı" : "alarm saatinde uyandı") }')"
    [ "$sonra" != "$once" ] || { gunluk "bilgisayar uyumadı: $(cat "$SYS/power/suspend_stats/last_failed_dev" "$SYS/power/suspend_stats/last_failed_step" 2>/dev/null | tr '\n' ' ')"; return 1; }
    for i in 1 2 3 4 5; do kart_canli && break; sleep "$KISA"; done
    if ! kart_canli; then
        [ -e "$PCI/devices/$DAL" ] && { yaz "$PCI/devices/$DAL/remove" 1 30; [ $? = 124 ] && return 1; }
        yaz "$PCI/rescan" 1 40; [ $? = 124 ] && return 1
        sleep "$KISA"
    fi
    kart_canli || { gunluk "kart uykudan sonra yanıt vermiyor (kimlik: $(cat "$DURUM/kimlik"))"; return 1; }
    gunluk "kart uykudan sonra yanıt veriyor; bağlantı: $(baglanti)"
}

konuk_izini_sil() { # amdgpu'dan ÖNCE kartı gerçekten sıfırlar. Temizlenmemiş kartta amdgpu çekirdekte çöküyor.
    # Veriyolu/yuva sıfırlaması BİLEREK yok: konuk sürücüsü çalıştıktan sonra üç denemede üçünde de kartı düşürdü.
    # Çip içi yollar da yok: SMU MODE1 (10:52), PSP MODE1 (11:15) ve BACO (11:43) konuktan sonra sonuçsuz kaldı.
    # Kartı temizlediği kanıtlanan tek yol uykuda gücünün kesilmesi (11:44).
    local s sn
    yazmac oku; s=$?
    vfio_birak || return 1
    [ $s = 0 ] && { gunluk "kart zaten temiz, uyku gerekmedi"; return 0; }
    for sn in 8 20; do
        uyku_sifirla $sn || return 1
        yazmac_bak; s=$?
        case $s in
            0) gunluk "kart temizlendi (uyku)"; return 0 ;;
            3) gunluk "kartın durumu okunamadı; gücü kesilmiş kart denenecek"; return 0 ;;
            4) return 1 ;;
        esac
        gunluk "$sn saniyelik uyku kartı temizlemedi"
    done
    hata "Uyku kartı temizlemedi; çökmesin diye sürücü yüklenmiyor"
    return 1
}

cekirdek_kaydi() { journalctl -k -b --no-pager -o short-precise --since "@$DONUS_AN" 2>/dev/null; }
surucu_coktu() { cekirdek_kaydi | grep -qE 'kernel BUG at|Oops: |BUG: unable to handle|general protection fault'; }
kayit_ekle() { # sonraki inceleme için dönüşün çekirdek kaydı betiğin günlüğüne de yazılır
    { echo "---- çekirdek kaydı; sayfa hatası: $(cekirdek_kaydi | grep -c IO_PAGE_FAULT)"
      cekirdek_kaydi | grep -E 'amdgpu|vfio|BUG|Oops|RIP:|pcieport|PM: |ACPI: ' | grep -vE 'IO_PAGE_FAULT|bridge window|uses VM inv|releasing|assigned' | head -n 160
      echo "----"; } >>"$GUNLUK" 2>&1
    sync "$GUNLUK" 2>/dev/null; return 0
}
son_care() { # olağan yeniden başlatma çökmüş sürücüye takılırsa makineyi yine de yeniden başlatır
    : >"$DURUM/yeniden"
    sureli 10 systemd-run --no-block --collect --unit=tek-gpu-son-care -p DefaultDependencies=no \
        -p SurviveFinalKillSignal=yes /bin/bash "$ARAC/son-care.sh" 45
    return 0
}

donus_komutu() { # isteğe bağlı (ayar.conf): ayrı hizmette, masaüstünü bekletmeden; hatası dönüşü etkilemez
    [ -n "$DONUS_KOMUTU" ] || return 0
    # shellcheck disable=SC2086
    sureli 10 systemd-run --no-block --collect --unit=tek-gpu-donus -p RuntimeMaxSec=300 $DONUS_KOMUTU || gunluk "UYARI: DONUS_KOMUTU başlatılamadı"
    return 0
}

surucu_yukle() {
    yaz "$PCI/devices/$GPU/d3cold_allowed" 1
    bar_geri
    modprobe_sureli amdgpu; [ $? = 2 ] && return 1
    surucu_coktu && return 1
    [ -n "$(surucu $GPU)" ] || yaz "$PCI/drivers_probe" $GPU 40
    kart_geldi
}

karti_geri_al() {
    local d
    DONUS_AN=$(date +%s)
    if [ -e "$DURUM/calisti" ] && [ "$(surucu $GPU)" = vfio-pci ] && kart_canli; then
        # GPU en sona: aşağıdaki döngü sesi ve USB'yi zaten bırakıyor, burada yalnız kart temizlenir.
        konuk_izini_sil || return 1
    fi
    for d in $GPU $GPU_SES $EK_AYGITLAR; do
        if [ "$(surucu $d)" = vfio-pci ]; then
            yaz "$PCI/devices/$d/driver/unbind" $d 30; [ $? = 124 ] && return 1
        fi
        yaz "$PCI/devices/$d/driver_override" ""
    done
    if ! kart_canli; then
        gunluk "kart konuktan sonra veriyolundan düşmüş (kimlik: $(cat "$DURUM/kimlik"))"
        if [ -e "$DURUM/calisti" ]; then uyku_sifirla || return 1; else kurtar || uyku_sifirla || return 1; fi
    fi
    gunluk "kart konuktan sonra yanıt veriyor; bağlantı: $(baglanti)"
    surucu_yukle && return 0
    if surucu_coktu; then # çöken sürücü bırakılamaz; beklemek ve yeniden denemek boşuna
        gunluk "amdgpu çekirdekte çöktü"; return 1
    fi
    kayit_ekle
    gunluk "sürücü kartı açamadı; kartın gücü kesilip bir kez daha denenecek"
    modul_kaldir || return 1
    uyku_sifirla 15 && surucu_yukle
}

yeniden_baslat() { # son çare: hizmetleri ve diskleri düzgün kapatan yeniden başlatma
    hata "$1; Linux düzgünce yeniden başlatılıyor"
    kayit_ekle
    son_care
    sureli 20 systemctl reboot --no-block --check-inhibitors=no
}

ver_adimlar() {
    local d v s
    [ -e "$DURUM/alindi" ] || { gunluk "ver: geri alınacak bir şey yok"; return 0; }
    if [ -e "$DURUM/yeniden" ] || [ "$(timeout 10 systemctl is-system-running 2>/dev/null)" = stopping ]; then
        gunluk "bilgisayar kapanıyor, masaüstü başlatılmıyor"; return 0
    fi
    gunluk "==== Linux'a dönüş"
    bar_sonuc
    onay_sonuc
    if ! karti_geri_al; then
        # Kartsız giriş ekranı siyah ekran demektir. "alindi" kalır: bekçi izlemeyi sürdürür.
        yeniden_baslat "Ekran kartı geri gelmedi"
        return 1
    fi
    usb_geri
    for d in $GPU_SES $EK_AYGITLAR; do
        [ -n "$(surucu $d)" ] || yaz "$PCI/drivers_probe" $d
    done
    if [ -e "$DURUM/vtcon" ]; then
        while read -r v; do [ -e "$v/bind" ] && yaz "$v/bind" 1; done <"$DURUM/vtcon"
    fi
    if [ -e "$DURUM/servisler" ]; then
        while read -r s; do sureli 15 systemctl start --no-block "$s"; done <"$DURUM/servisler"
    fi
    gunluk "giriş ekranı başlatılıyor"
    sureli 15 systemctl reset-failed display-manager.service
    sureli 15 systemctl start --no-block display-manager.service || hata "Görüntü yöneticisi başlatılamadı; bekçi yeniden deneyecek"
    gunluk "kart sürücüsü: $(surucu $GPU), BAR0=$(bar_mb 0) MB, BAR2=$(bar_mb 2) MB; bağlantı: $(baglanti)"
    [ "$(bar_mb 0)" -ge $(( 1 << BAR0_TAM )) ] || gunluk "UYARI: Resizable BAR Linux'ta tam boyutta değil; bilgisayarı yeniden başlatmak düzeltir"
    kayit_ekle
    gunluk "dönüş bitti"
    rm -f "$DURUM/alindi" "$DURUM/vtcon" "$DURUM/servisler" "$DURUM/bar" "$DURUM/kimlik" "$DURUM/calisti" "$DURUM/dugme" "$DURUM/sure"
    donus_komutu
    return 0
}

masaustu() { # 0: kart amdgpu'da ve onu bir görüntü programı açmış
    local p
    [ "$(surucu $GPU)" = amdgpu ] || return 1
    for p in $(kart_kullananlar); do
        case $(cat "$PROC/$p/comm" 2>/dev/null) in ""|lact*|plymouthd|whisper*) ;; *) return 0 ;; esac
    done
    return 1
}

ver() {
    mkdir -p "$DURUM"
    kilitle 200 || { hata "Kilit alınamadı"; return 1; }
    calisiyor "$MAKINE" && [ "${1:-}" != hook ] && { hata "$MAKINE hâlâ çalışıyor, kart geri alınmadı"; return 1; }
    ver_adimlar; local s=$?
    flock -u 9; return $s
}

baslat() {
    denetle || return 1
    # libvirtd hook klasörünü yalnızca açılırken görür. Çalışan makine yokken yenilemek zararsız.
    if ! ls "$LIBVIRT_RUN"/*.xml >/dev/null 2>&1; then
        systemctl restart libvirtd.service || { hata "libvirtd yenilenemedi"; return 1; }
    fi
    virsh -c qemu:///system net-start default >/dev/null 2>&1
    if ! virsh -c qemu:///system start "$MAKINE" >>"$GUNLUK" 2>&1; then
        hata "$MAKINE başlatılamadı; ayrıntı: $GUNLUK"
        ver; return 1
    fi
    gunluk "$MAKINE çalışıyor"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    case ${1:-} in
        al|denetle|baslat|masaustu) "$1" ;;
        soncare) mkdir -p "$DURUM"; gunluk "bekçi yeniden başlatıyor"; DONUS_AN=$(( $(date +%s) - 300 )); kayit_ekle; son_care ;;
        ver) ver "${2:-}" ;;
        bar) case ${2:-} in
                tam) bar_durum_yaz dene ;;
                kucuk) bar_durum_yaz kucuk ;;
             esac
             echo "konuk BAR0 durumu: $(bar_durum)" ;;
        sure) mkdir -p "$YEDEK"
              case ${2:-} in ac) mv -f "$YEDEK/onayli" "$YEDEK/onayli.eski" 2>/dev/null ;; kapat) : >"$YEDEK/onayli" ;; esac
              [ -e "$YEDEK/onayli" ] && echo "süre sınırı yok" || echo "15 dakikalık deneme sınırı var" ;;
        *) echo "kullanım: $0 al|ver|denetle|baslat|bar|sure|masaustu" >&2; exit 2 ;;
    esac
fi
