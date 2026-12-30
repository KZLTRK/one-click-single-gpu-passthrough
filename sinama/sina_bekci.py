"""bekci.py'nin ana döngüsünü sahte dosyalar, sahte saat ve sahte güç düğmesiyle sınar."""
import os
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dosyalar"))
import bekci as b

K = tempfile.mkdtemp()
b.ALINDI, b.PID, b.DUGME = K + "/alindi", K + "/pid", K + "/dugme"
b.SURE, b.ONAYLI = K + "/sure", K + "/onayli"


b.son_care = lambda: None


def senaryo(ad, adimlar, ver_calisir, beklenen, masaustu_an=0):
    """adimlar: {saniye: eylem}; eylem: ac, kapan, libvirt_ver, bas. masaustu_an: masaüstünün açıldığı an (None: hiç)"""
    open(b.ALINDI, "w").close()
    if os.path.exists(b.PID):
        os.unlink(b.PID)
    saat, cagri = [0.0], []

    class Kapandi(Exception):
        """düzgün yeniden başlatma bekçiyi durdurdu"""

    def basildi(fds, sure):
        saat[0] += sure
        e = adimlar.get(int(saat[0]))
        if e == "ac":
            with open(b.PID, "w") as f:
                f.write(str(os.getpid()))
        elif e == "kapan":
            os.unlink(b.PID)
        elif e == "libvirt_ver":
            os.unlink(b.ALINDI)
        elif e == "sondur":
            raise Kapandi
        assert saat[0] < 2000, "döngü bitmedi"
        return e == "bas"

    def calistir(*k):
        ad = " ".join(k[1:3]) if k[0] == "systemctl" else k[3]
        cagri.append((int(saat[0]), ad))
        if ad == "destroy":
            os.unlink(b.PID)

    class Ver:
        def wait(self, timeout):
            pass

    def ver_baslat():
        cagri.append((int(saat[0]), "ver"))
        if ver_calisir:
            os.unlink(b.ALINDI)
        return Ver()

    b.basildi, b.calistir, b.ver_baslat, b.dugmeler = basildi, calistir, ver_baslat, lambda: []
    b.masaustu = lambda: masaustu_an is not None and saat[0] >= masaustu_an
    b.time.monotonic = lambda: saat[0]
    try:
        b.main()
    except Kapandi:
        pass
    sure = os.path.exists(b.SURE)
    if sure:
        os.unlink(b.SURE)
    basildi_mi = any(c[1] == "shutdown" for c in cagri) and not sure
    tamam = cagri == beklenen and os.path.exists(b.DUGME) == basildi_mi
    if basildi_mi:
        os.unlink(b.DUGME)
    print("GEÇTİ" if tamam else "KALDI", ad, cagri)
    return tamam


YB, ZORLA, DM = "reboot --no-block", "reboot --force", "restart --no-block"
s = [
    senaryo("olağan kapanış: libvirt geri veriyor", {20: "ac", 500: "kapan", 505: "libvirt_ver"}, True, [], 515),
    senaryo("konuk hiç açılmadı", {}, True, [(241, "ver")]),
    senaryo("libvirt geri vermedi", {20: "ac", 500: "kapan"}, True, [(546, "ver")]),
    senaryo("kısa basış konuğu kapatır", {20: "ac", 100: "bas", 130: "kapan", 135: "libvirt_ver"}, True, [(100, "shutdown")]),
    senaryo("üç basış zorlar, sonra geri alır", {20: "ac", 100: "bas", 102: "bas", 104: "bas"}, True,
            [(100, "shutdown"), (102, "shutdown"), (104, "destroy"), (151, "ver")]),
    senaryo("konuk yokken basış geri alır", {100: "bas"}, True, [(100, "ver")]),
    senaryo("dönüş takılıyor: düzgün yeniden başlat", {20: "ac", 500: "kapan", 720: "sondur"}, False,
            [(546, "ver"), (701, YB)]),
    senaryo("konuk hiç açılmadı ve dönüş takıldı", {460: "sondur"}, False, [(241, "ver"), (442, YB)]),
    senaryo("düzgün kapanış da takılıyor: zorla", {20: "ac", 500: "kapan"}, False,
            [(546, "ver"), (701, YB), (851, ZORLA)]),
    senaryo("dönüş sürerken ikinci basış yeniden başlatır", {20: "ac", 500: "kapan", 510: "bas", 530: "bas", 540: "sondur"}, False,
            [(510, "ver"), (530, YB)]),
    senaryo("masaüstü ikinci denemede açılıyor", {20: "ac", 500: "kapan", 505: "libvirt_ver"}, True, [(565, DM)], 580),
    senaryo("masaüstü hiç açılmıyor", {20: "ac", 500: "kapan", 505: "libvirt_ver", 635: "sondur"}, True,
            [(565, DM), (625, YB)], None),
    senaryo("siyah ekran: deneme süresi dolunca kapatır, olmazsa zorlar", {20: "ac"}, True,
            [(921, "shutdown"), (1012, "destroy"), (1059, "ver")], 1070),
    senaryo("süre dolunca konuk düzgün kapanıyor", {20: "ac", 940: "kapan", 945: "libvirt_ver"}, True, [(921, "shutdown")], 950),
]
open(b.ONAYLI, "w").close()
s.append(senaryo("görüntü onaylı: süre sınırı yok", {20: "ac", 1500: "kapan", 1505: "libvirt_ver"}, True, [], 1510))
sys.exit(not all(s))
