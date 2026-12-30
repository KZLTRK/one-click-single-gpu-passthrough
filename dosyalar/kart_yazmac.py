#!/usr/bin/python3 -I
"""RX 6600'ün (Navi 23) birkaç yazmacını vfio üzerinden YALNIZCA OKUR: önceki sürücünün izi duruyor mu?

  kart_yazmac.py oku ADRES
Çıkış: 0 kart temiz (amdgpu soğuk açılıştaki gibi yükler), 1 önceki sürücünün izi duruyor, 3 okunamadı.

Ölçüt amdgpu'nunki (nv_need_reset_on_init): PSP'nin "canlı" yazmacı gerçek bir sıfırlamadan sonra 0 olur.
Yazmaç adları ve yerleri Linux çekirdeğinin amdgpu sürücüsünden (MIT, (c) Advanced Micro Devices, Inc.); bkz. KAYNAKLAR.md.
MP1 tabanı kartın kendi ip_discovery tablosundan alındı (0x16000). Başka kartta bu adresler farklı olabilir.
"""
import fcntl
import os
import struct
import sys

MP0 = MP1 = 0x16000
OSS, NBIF1, NBIF2, THM = 0x10A0, 0x14, 0xD20, 0x16600
Y = {  # ad: bayt adresi
    "bellek": (NBIF2 + 0xC3) * 4,      # RCC_CONFIG_MEMSIZE, MB
    "psp_canli": (MP0 + 0x91) * 4,     # C2PMSG_81
    "psp_komut": (MP0 + 0x80) * 4,     # C2PMSG_64
    "psp_acilis": (MP0 + 0x63) * 4,    # C2PMSG_35, bit 31
    "ifwi": (MP0 + 0x61) * 4,          # C2PMSG_33, bit 31: kartın kendi açılış yazılımı bitti
    "smu_yanit": (MP1 + 0x29A) * 4,    # C2PMSG_90
    "smu_deger": (MP1 + 0x292) * 4,    # C2PMSG_82
    "smu_ileti": (MP1 + 0x282) * 4,    # C2PMSG_66
    "kesme": (OSS + 0x80) * 4,         # IH_RB_CNTL
    "kesme1": (OSS + 0x8C) * 4,
    "kesme2": (OSS + 0x98) * 4,
    "baco": (NBIF2 + 0x10B) * 4,       # BACO_CNTL
    "thm_baco": (THM + 0x81) * 4,      # THM_BACO_CNTL
    "not6": (NBIF1 + 0x3E) * 4,        # BIOS_SCRATCH_6, 7: "kart hazırlandı" işareti
    "not7": (NBIF1 + 0x3F) * 4,
}
OLU = 0xFFFFFFFF


def yazdir(*k):
    print(*k, flush=True)
    try:
        os.fsync(1)  # sonraki adım makineyi kilitlerse bu satır diskte kalsın
    except OSError:
        pass


class Vfio:
    def __init__(self, adres):
        grup = os.path.basename(os.readlink(f"/sys/bus/pci/devices/{adres}/iommu_group"))
        self.kap = os.open("/dev/vfio/vfio", os.O_RDWR)
        self.grup = os.open("/dev/vfio/" + grup, os.O_RDWR)
        fcntl.ioctl(self.grup, 0x3B68, struct.pack("i", self.kap))  # GROUP_SET_CONTAINER
        fcntl.ioctl(self.kap, 0x3B66, 3)                            # SET_IOMMU: TYPE1v2
        self.fd = fcntl.ioctl(self.grup, 0x3B6A, bytearray(adres.encode() + b"\0"))  # GROUP_GET_DEVICE_FD
        self.bar, self.boy = self.bolge(5)
        self.ayar, _ = self.bolge(7)
        self.bellek_ac()

    def bolge(self, no):
        b = fcntl.ioctl(self.fd, 0x3B6C, struct.pack("IIIIQQ", 32, 0, no, 0, 0, 0))
        _, _, _, _, boy, yer = struct.unpack("IIIIQQ", b)
        return yer, boy

    def bellek_ac(self):
        """Yazmaçlar okunabilsin diye bellek erişimini açar, kartın kendi başına belleğe yazmasını (DMA) kapatır."""
        k = struct.unpack("<H", os.pread(self.fd, 2, self.ayar + 4))[0]
        os.pwrite(self.fd, struct.pack("<H", (k | 2) & ~4), self.ayar + 4)

    def oku(self, a):
        return struct.unpack("<I", os.pread(self.fd, 4, self.bar + a))[0]



def durum(k, baslik):
    d = {ad: k.oku(a) for ad, a in Y.items()}
    yazdir("yazmaçlar", baslik + ":", " ".join(f"{ad}={v:08x}" for ad, v in d.items()))
    if d["psp_canli"] == OLU or d["bellek"] == OLU:
        return 1  # yazmaçlar yanıtsız: temiz değil
    return 1 if d["psp_canli"] or d["kesme"] & 1 else 0


def main():
    if len(sys.argv) != 3 or sys.argv[1] != "oku":
        print(__doc__)
        return 3
    adres = sys.argv[2]
    try:
        k = Vfio(adres)
        return durum(k, "okundu")
    except (OSError, struct.error) as e:
        yazdir("yazmaçlar okunamadı:", e)
        return 3


if __name__ == "__main__":
    sys.exit(main())
