#!/usr/bin/env python3
"""Pencerede çalışan bir libvirt makinesinin tanımından, ekran kartını alacak ikinci tanımı üretir.
Hiçbir şeyi kaydetmez ya da tanımlamaz; sonucu ekrana yazar. / Prints a GPU variant of an existing VM; defines nothing.

  virsh -c qemu:///system dumpxml --inactive MAKINE > pencereli.xml
  ./makine_uret.py pencereli.xml ayar.conf > gpu.xml

Kartlı makineniz zaten varsa yalnız uygunluğuna bakar / only checks an existing GPU VM:
  ./makine_uret.py --denetle gpu.xml ayar.conf
"""
import re
import shlex
import sys
import xml.etree.ElementTree as ET

QEMU = "http://libvirt.org/schemas/domain/qemu/1.0"


def ayarlar(yol):
    a = {}
    with open(yol, encoding="utf-8") as f:
        for s in f:
            if m := re.match(r"([A-Z0-9_]+)=(.*)", s):
                a[m[1]] = " ".join(shlex.split(m[2], comments=True))
    return a


def ekranla_ilgili(e):
    return (e.tag in ("graphics", "sound", "audio", "redirdev", "video")
            or e.tag == "channel" and e.get("type") == "spicevmc"
            or e.tag == "input" and e.get("bus") == "usb")


def denetle(kok, a):
    """Tanımın ayar.conf ile uyuşmadığı yerler. Uyuşmazsa libvirt kartı yanlış zamanda koparabilir."""
    sorun = []
    if kok.findtext("name") != a.get("MAKINE"):
        sorun.append(f"makinenin adı {kok.findtext('name')}, ayar.conf'ta MAKINE={a.get('MAKINE')}")
    var = set()
    for h in kok.findall("devices/hostdev[@type='pci']"):
        s = h.find("source/address")
        ad = "{:04x}:{:02x}:{:02x}.{:x}".format(*(int(s.get(k, "0"), 16) for k in ("domain", "bus", "slot", "function")))
        var.add(ad)
        if h.get("managed") != "no":
            sorun.append(f"{ad}: managed='no' olmalı")
    olmali = {a["GPU"], *a.get("EK_AYGITLAR", "").split()}
    sorun += [f"{x} ayar.conf'ta var, makinede yok" for x in sorted(olmali - var)]
    sorun += [f"{x} makinede var, ayar.conf'ta yok" for x in sorted(var - olmali)]
    sorun += [f"{ad} 'destroy' olmalı" for ad in ("on_poweroff", "on_crash") if kok.findtext(ad) != "destroy"]
    return sorun


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--denetle":
        sorun = denetle(ET.parse(sys.argv[2]).getroot(), ayarlar(sys.argv[3]))
        sys.exit("UYUŞMUYOR / MISMATCH:\n  " + "\n  ".join(sorun) if sorun else print("TANIM UYGUN / DEFINITION OK"))
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    ET.register_namespace("qemu", QEMU)
    kok, a = ET.parse(sys.argv[1]).getroot(), ayarlar(sys.argv[2])
    if kok.findtext("name") != a.get("PENCERELI"):
        sys.exit(f"Tanımın adı {kok.findtext('name')}, ayar.conf'taki PENCERELI ise {a.get('PENCERELI')}")
    kok.find("name").text = a["MAKINE"]
    # İki makine aynı UUID'yi taşıyamaz; libvirt yenisini üretir.
    for ad in ("uuid", "title"):
        if (e := kok.find(ad)) is not None:
            kok.remove(e)
    d = kok.find("devices")
    for e in [e for e in d if ekranla_ilgili(e)]:
        d.remove(e)
    ET.SubElement(ET.SubElement(d, "video"), "model", type="none")
    for adres in [a["GPU"], *a.get("EK_AYGITLAR", "").split()]:
        alan, yol, kalan = adres.split(":")
        yuva, islev = kalan.split(".")
        # managed='no': sürücü değişimini gecis.sh yapar, libvirt karışmaz
        h = ET.SubElement(d, "hostdev", mode="subsystem", type="pci", managed="no")
        ET.SubElement(h, "driver", name="vfio")
        ET.SubElement(ET.SubElement(h, "source"), "address", domain="0x" + alan, bus="0x" + yol, slot="0x" + yuva, function="0x" + islev)
    for ad in ("on_poweroff", "on_crash"):  # makine kapanınca ya da çökünce kart mutlaka geri dönsün
        if (e := kok.find(ad)) is None:
            e = ET.Element(ad)
            kok.insert(list(kok).index(d), e)
        e.text = "destroy"
    ET.indent(kok)
    print(ET.tostring(kok, encoding="unicode"))


if __name__ == "__main__":
    main()
