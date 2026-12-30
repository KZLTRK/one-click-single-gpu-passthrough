"""Kart konuktayken çalışan bekçi.

- Konuk hiç başlamazsa ya da kapanıp libvirt kartı geri vermezse masaüstünü geri getirir.
- Dönüş süresinde bitmezse ya da masaüstü açılmazsa Linux'u düzgünce yeniden başlatır.
- Kasanın güç düğmesi: kısa basış konuğa "kapan" der; 10 sn içinde 3 basış zorla kapatır.
"""
import glob
import os
import select
import shlex
import struct
import subprocess
import time


def ayar(ad, yoksa=""):
    """/etc/tek-gpu/ayar.conf içindeki AD=değer satırı (kabuk çalıştırılmaz)."""
    try:
        with open("/etc/tek-gpu/ayar.conf") as f:
            for s in f:
                if s.startswith(ad + "="):
                    return " ".join(shlex.split(s.split("=", 1)[1], comments=True)) or yoksa
    except OSError:
        pass
    return yoksa


MAKINE = ayar("MAKINE", "yok")

ALINDI = "/run/tek-gpu/alindi"
SURE = "/run/tek-gpu/sure"  # deneme süresi doldu
ONAYLI = "/var/lib/tek-gpu/onayli"
DENEME_SN = 15 * 60  # görüntü onaylanana kadar konuk en çok bu kadar açık kalır
ZORLA_SN = 90  # süre dolunca düzgün kapanış için tanınan ek süre
DUGME = "/run/tek-gpu/dugme"  # konuk güç düğmesiyle kapatıldı: tam BAR denemesi başarısız sayılır
PID = f"/run/libvirt/qemu/{MAKINE}.pid"
GECIS = "/usr/local/lib/tek-gpu/gecis.sh"
VIRSH = ["virsh", "-c", "qemu:///system"]
OLAY = struct.Struct("llHHi")
KEY_POWER = 116
VER_BEKLE = 45     # konuk kapandıktan sonra libvirt'in kartı geri vermesi için tanınan süre (sn)
DONUS_SINIR = 200  # dönüş bu sürede bitmezse yeniden başlat
MASAUSTU_SINIR = 60  # kart dönünce masaüstüne tanınan süre; bir kez yinelenir


def calisiyor():
    try:
        with open(PID) as f:
            return os.path.isdir("/proc/" + f.read().strip() + "/fd")
    except OSError:
        return False


def dugmeler():
    fds = []
    for ad in glob.glob("/sys/class/input/event*/device/name"):
        try:
            with open(ad) as f:
                if f.read().strip() != "Power Button":
                    continue
            fds.append(os.open("/dev/input/" + ad.split("/")[4], os.O_RDONLY | os.O_NONBLOCK))
        except OSError:
            pass
    return fds


def basildi(fds, sure):
    """sure sn bekle; güç düğmesine basıldıysa True. İki sanal düğme aynı basışı bildirebilir."""
    hazir = select.select(fds, [], [], sure)[0]
    sonuc = False
    for fd in hazir:
        try:
            veri = os.read(fd, OLAY.size * 64)
        except BlockingIOError:
            continue
        except OSError:
            fds.remove(fd)
            continue
        for i in range(0, len(veri) - OLAY.size + 1, OLAY.size):
            _, _, tur, kod, deger = OLAY.unpack_from(veri, i)
            sonuc |= tur == 1 and kod == KEY_POWER and deger == 1
    return sonuc


def calistir(*k):
    print("çalıştırılıyor:", " ".join(k), flush=True)
    try:
        subprocess.run(k, timeout=260)
    except subprocess.TimeoutExpired:
        print("süre doldu", flush=True)


def ver_baslat():
    print("çalıştırılıyor: gecis.sh ver", flush=True)
    return subprocess.Popen([GECIS, "ver"], stdin=subprocess.DEVNULL)


def masaustu():
    try:
        return subprocess.run([GECIS, "masaustu"], timeout=15).returncode == 0
    except subprocess.TimeoutExpired:
        return False


def son_care():
    """Olağan yeniden başlatma çökmüş ekran sürücüsüne takılırsa diye 45 sn sonrasına kurulur."""
    try:
        subprocess.run([GECIS, "soncare"], timeout=30)
    except (OSError, subprocess.SubprocessError) as e:
        print("son çare kurulamadı:", e, flush=True)


def yeniden_baslat(neden, zorla=False):
    print(neden, "- Linux yeniden başlatılıyor", flush=True)
    son_care()
    # --force hizmetleri beklemez ama diskleri yine eşitleyip ayırır.
    calistir("systemctl", "reboot", *(["--force"] if zorla else ["--no-block", "--check-inhibitors=no"]))


def yeniden_baslat_ve_bekle(fds, neden):
    """Düzgün yeniden başlatma bu bekçiyi de durdurur; 150 sn sonra hâlâ buradaysak ilerlemiyordur."""
    yeniden_baslat(neden)
    son = time.monotonic() + 150
    while time.monotonic() < son:
        basildi(fds, 1.0)
    yeniden_baslat("düzgün kapanış ilerlemedi", zorla=True)


def donusu_bekle(fds):
    """Kart Linux'a dönene kadar izler. False: yeniden başlatma istendi."""
    basla = time.monotonic()
    goruldu, yok_oldu, basislar, ver, ver_an = False, None, [], None, None
    acildi, kapat_an = None, None
    while os.path.exists(ALINDI):
        bas = basildi(fds, 1.0)
        simdi = time.monotonic()
        if calisiyor():
            goruldu, yok_oldu, ver, ver_an = True, None, None, None
            acildi = acildi or simdi
            if not os.path.exists(ONAYLI) and simdi - acildi > DENEME_SN:
                if kapat_an is None:
                    print("deneme süresi doldu, konuk kapatılıyor", flush=True)
                    open(SURE, "w").close()
                    kapat_an = simdi
                    calistir(*VIRSH, "shutdown", MAKINE, "--mode", "agent,acpi")
                elif simdi - kapat_an > ZORLA_SN:
                    calistir(*VIRSH, "destroy", MAKINE)
                    kapat_an = simdi
            if bas and (not basislar or simdi - basislar[-1] > 0.4):
                open(DUGME, "w").close()
                basislar = [t for t in basislar if simdi - t < 10] + [simdi]
                if len(basislar) >= 3:
                    calistir(*VIRSH, "destroy", MAKINE)
                    basislar = []
                else:
                    calistir(*VIRSH, "shutdown", MAKINE, "--mode", "agent,acpi")
            continue
        yok_oldu = yok_oldu or simdi
        if ver_an is None:
            # Normalde libvirt'in release adımı bizden önce davranır.
            if (goruldu and simdi - yok_oldu > VER_BEKLE) or (not goruldu and simdi - basla > 240) or (
                bas and simdi - basla > 90
            ):
                ver, ver_an = ver_baslat(), simdi
        elif bas and simdi - ver_an > 10:
            yeniden_baslat_ve_bekle(fds, "güç düğmesine yeniden basıldı")
            return False
        dayanak = yok_oldu if goruldu else ver_an
        if dayanak is not None and simdi - dayanak > DONUS_SINIR:
            yeniden_baslat_ve_bekle(fds, "dönüş süresinde bitmedi")
            return False
    if ver:
        try:
            ver.wait(timeout=30)
        except subprocess.TimeoutExpired:
            pass
    print("kart Linux'ta", flush=True)
    return True


def masaustunu_bekle(fds):
    for deneme in (1, 2):
        son = time.monotonic() + MASAUSTU_SINIR
        while time.monotonic() < son:
            if masaustu():
                print("masaüstü açıldı, bekçi bitti", flush=True)
                return
            if basildi(fds, 2.0):
                yeniden_baslat_ve_bekle(fds, "masaüstü yokken güç düğmesine basıldı")
                return
        if deneme == 1:
            calistir("systemctl", "restart", "--no-block", "display-manager.service")
    yeniden_baslat_ve_bekle(fds, "masaüstü açılmadı")


def main():
    fds = dugmeler()
    print("bekçi başladı, güç düğmesi sayısı:", len(fds), flush=True)
    if donusu_bekle(fds):
        masaustunu_bekle(fds)


if __name__ == "__main__":
    main()
