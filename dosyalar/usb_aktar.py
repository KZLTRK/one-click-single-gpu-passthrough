"""Konuk açıkken USB_TEKTEK denetleyicisindeki aygıtları tek tek konuğa verir.

Yonga setinin USB denetleyicisi çoğu anakartta SATA ile aynı IOMMU grubunda olduğundan bütünüyle verilemez. Yeni takılanlar 2 sn içinde
verilir, çıkarılanlar bırakılır. Linux'ta bağlı (mount) diski olan aygıta dokunulmaz. Makine kapanınca biter.
Ayrı bir hizmettir: takılsa bile bekçiyi ve dönüşü etkilemez."""
import glob
import os
import shlex
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET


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
KOK = ayar("USB_TEKTEK")
SYS = "/sys/bus/usb/devices"
PID = f"/run/libvirt/qemu/{MAKINE}.pid"
VIRSH = ["virsh", "-c", "qemu:///system"]
AZAMI = 12  # iki sanal denetleyicide 14 kapı var


def oku(d, ad):
    try:
        with open(f"{d}/{ad}") as f:
            return f.read().strip()
    except OSError:
        return ""


def calisiyor():
    return os.path.isdir("/proc/" + (oku(os.path.dirname(PID), os.path.basename(PID)) or "yok"))


def bagli_disk(yol):
    with open("/proc/mounts") as f:
        bagli = [s.split()[0] for s in f if s.startswith("/dev/")]
    for b in glob.glob("/sys/block/*"):
        if os.path.realpath(b).startswith(yol + "/") and any(m.startswith("/dev/" + os.path.basename(b)) for m in bagli):
            return True
    return False


def aygitlar():
    """{(bus, aygıt no): (satıcı, ürün)}; göbekler (hub) hariç, göbeğe takılılar dahil"""
    s = {}
    for d in glob.glob(SYS + "/[0-9]*-*"):
        yol = os.path.realpath(d)
        if ":" in os.path.basename(d) or f"/{KOK}/" not in yol or oku(d, "bDeviceClass") == "09":
            continue
        if oku(d, "idVendor") and not bagli_disk(yol):
            s[int(oku(d, "busnum") or 0), int(oku(d, "devnum") or 0)] = (oku(d, "idVendor"), oku(d, "idProduct"))
    return s


def verilenler():
    """makinedeki {(bus, aygıt no): (satıcı, ürün)}; okunamazsa None"""
    r = subprocess.run([*VIRSH, "dumpxml", MAKINE], capture_output=True, text=True, timeout=20)
    if r.returncode:
        return None
    s = {}
    for h in ET.fromstring(r.stdout).iterfind("devices/hostdev[@type='usb']/source"):
        a = h.find("address")
        if a is not None:
            s[int(a.get("bus")), int(a.get("device"))] = (h.find("vendor").get("id")[2:], h.find("product").get("id")[2:])
    return s


def komut(ne, kim, urun):
    x = (f"<hostdev mode='subsystem' type='usb' managed='yes'><source><vendor id='0x{urun[0]}'/><product id='0x{urun[1]}'/>"
         f"<address bus='{kim[0]}' device='{kim[1]}'/></source></hostdev>")
    with tempfile.NamedTemporaryFile("w", suffix=".xml") as f:
        f.write(x)
        f.flush()
        r = subprocess.run([*VIRSH, ne, MAKINE, f.name, "--live"], capture_output=True, text=True, timeout=20)
    print(ne, kim, ":".join(urun), "tamam" if r.returncode == 0 else r.stderr.strip(), flush=True)
    return r.returncode == 0


def tur(hata):
    var, ver = aygitlar(), verilenler()
    if ver is None:
        return
    for kim in ver.keys() - var.keys():
        # Verilen aygıt sysfs'te durur; yoksa gerçekten çıkarılmıştır.
        if not any(int(oku(d, "busnum") or 0) == kim[0] and int(oku(d, "devnum") or 0) == kim[1] for d in glob.glob(SYS + "/[0-9]*-*")):
            komut("detach-device", kim, ver[kim])
    for kim in sorted(var.keys() - ver.keys()):
        if hata.get(kim, 0) < 3 and len(ver) < AZAMI and not komut("attach-device", kim, var[kim]):
            hata[kim] = hata.get(kim, 0) + 1


def main():
    if not KOK:
        print("USB_TEKTEK boş, aktarılacak bir şey yok")
        return
    hata = {}
    for _ in range(30):
        if calisiyor():
            break
        time.sleep(1)
    while calisiyor():
        try:
            tur(hata)
        except (subprocess.TimeoutExpired, OSError, ET.ParseError, AttributeError) as e:
            print("atlandı:", e, flush=True)
        time.sleep(2)
    print("konuk kapandı, aktarım bitti", flush=True)


if __name__ == "__main__":
    main()
