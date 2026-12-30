# Tek Ekran Kartını Windows veya macOS Sanal Makinesine Verin, Yeniden Başlatmadan Linux'a Dönün

**Türkçe** · [English](README.en.md)

Bilgisayarınızda **tek** ekran kartı var ve onu hem Linux hem de bir sanal makine istiyor. Bu depo, ikisini kavga ettirmeden kartı sırayla kullandırır: menüden bir tık, kart sanal makinede. Sanal makineyi kapatın, kart yine Linux'ta. Bilgisayarı yeniden başlatmak yok, tornavida hiç yok.

![Gidiş ve dönüş şeması: Linux masaüstü kapanır, kart sanal makineye geçer; sanal makine kapanınca bilgisayar 8 saniye uyur, kart temizlenir ve Linux masaüstü geri gelir](gorsel/sema.svg)

> [!WARNING]
> Bu düzenek **yalnızca bir bilgisayarda** denendi (Ryzen 3 3300X, RX 6600, A520M-A PRO, CachyOS). Depodaki betikler, o bilgisayarda çalışan düzeneğin genelleştirilmiş kopyasıdır. Kopyanın kendisiyle aynı bilgisayarda **iki gerçek gidiş dönüş** yapıldı (biri macOS, biri Windows 11) ve ikisi de yeniden başlatmasız bitti; başka donanımda hiç denenmedi. Ayrıntı: [Ne denendi, ne denenmedi](#-ne-denendi-ne-denenmedi)

## 📚 İçindekiler

1. [Bu tam olarak ne yapıyor?](#-bu-tam-olarak-ne-yapıyor)
2. [Ne denendi, ne denenmedi](#-ne-denendi-ne-denenmedi)
3. [Beş dakikalık sözlük](#-beş-dakikalık-sözlük)
4. [Neler gerekiyor?](#-neler-gerekiyor)
5. [Adım adım kurulum](#-adım-adım-kurulum)
6. [Günlük kullanım](#-günlük-kullanım)
7. [Siyah ekrandan kurtarma](#-siyah-ekrandan-kurtarma)
8. [Sık hatalar ve çözümleri](#-sık-hatalar-ve-çözümleri)
9. [Bilinen sorunlar](#-bilinen-sorunlar)
10. [Örnek: macOS](#-örnek-macos)
11. [Örnek: Windows 11 ve ikinci bir makine](#-örnek-windows-11-ve-ikinci-bir-makine)
12. [Geri alma](#-geri-alma)
13. [Hangi dosya ne işe yarıyor?](#-hangi-dosya-ne-işe-yarıyor)
14. [Lisans ve sorumluluk](#-lisans-ve-sorumluluk)

## 🎯 Bu tam olarak ne yapıyor?

Ekran kartını evdeki tek uzaktan kumanda gibi düşünün. Aynı anda iki kişide olamaz ve asıl iş, onu olaysız geri alabilmektir.

**Gidiş**

1. Menüdeki kısayola tıklarsınız; sizi uyarır.
2. Linux masaüstü kapanır, kart Linux sürücüsünden ayrılır.
3. Sanal makine gerçek ekran kartıyla açılır. Monitörünüzde artık o vardır.

**Dönüş**

1. Sanal makineyi kendi menüsünden kapatırsınız.
2. Bilgisayar yaklaşık 8 saniye uyur ve kendi kendine uyanır. Bozulmadı, şekerleme yapıyor: bu sırada kartın elektriği kesilir ve önceki sistemden kalan izler silinir.
3. Linux giriş ekranı gelir.

Dönüşteki uyku bu deponun püf noktasıdır. Bazı AMD kartlar, sanal makineden sonra temizlenmeden Linux'a verilince sürücüyü çökertir. Denediğimiz kartta öteki sıfırlama yolları işe yaramadı, uyku yaradı.

## 🔬 Ne denendi, ne denenmedi

| Konu | Durum |
|---|---|
| Özgün düzenek, macOS Sequoia 15 ile | 10 gerçek geçiş. İlk 2 dönüşte kart geri gelmedi ve Linux kendini düzgünce yeniden başlattı. Uyku adımı eklendikten sonraki 8 dönüşün 8'i yeniden başlatmasız bitti |
| Bu depodaki genelleştirilmiş betikler | Sahte sistemde 40 geçiş ve 15 bekçi senaryosu geçti. Aynı bilgisayarda **2 gerçek gidiş dönüş** yapıldı, ayrıntısı alttaki iki satırda. Bekçinin kurtarma yolları gerçek bir arızada **denenmedi** |
| Bu depoyla macOS Sequoia 15 | **Denendi: 1 gerçek gidiş dönüş.** Yeniden başlatma olmadı, sanal makine kapandıktan yaklaşık 17 saniye sonra masaüstü geldi. O denemeden sonra geçiş betiğinde yalnız NVRAM yedekleme adımı değişti; yeni hâli Windows geçişinde çalıştı |
| Bu depoyla Windows 11 | **Denendi: 1 gerçek gidiş dönüş**, ikinci makine olarak yan yana kurulumla. Yeniden başlatma olmadı, yaklaşık 19 saniyede masaüstü geldi, günlükte ekran kartı hatası yok |
| Windows içinde Resizable BAR | **Özgün düzenekle doğrulandı:** 2026-12-29'da kullanıcı Windows 11 içinde açık olduğunu gördü ve sorunsuz kullandı. Bu depodaki sürümle 2026-12-30'da yapılan geçişte sanal makineye yine 8 GB'lık tam pencere verildi, ama Windows içinden **ayrıca denetlenmedi**. Pencereyi boyutlandıran adımlar iki sürümde aynı; tek fark başlangıç ayarı: özgün düzenek tam boyu kendiliğinden deniyordu, bu depo 256 MB ile başlar ve `bar tam` komutunu bekler |
| `kur.sh` ve `kaldir.sh` | Sahte bir kök klasörde kurma, yedekleme ve geri alma denendi. `kur.sh` bir gerçek sisteme, iki makine için yan yana kuruldu; `kaldir.sh` **gerçek sistemde çalıştırılmadı** |
| `makine_uret.py` | Ürettiği tanım libvirt şemasına uyuyor. **O tanımla makine açılmadı**; gerçek denemeler, önceden var olan kartlı makinelerle yapıldı |
| RX 6600 dışındaki AMD kartlar | **Denenmedi** |
| NVIDIA ve Intel ekran kartları | **Desteklenmiyor, denenmedi**; betikler `amdgpu` sürücüsüne göre yazıldı |
| Intel işlemciler | **Denenmedi** |
| CachyOS dışındaki dağıtımlar | **Denenmedi** |

Denenen bilgisayar:

| Parça | Model |
|---|---|
| İşlemci | AMD Ryzen 3 3300X |
| Ekran kartı | AMD Radeon RX 6600 (Navi 23, `1002:73ff`) |
| Anakart | A520M-A PRO |
| Bellek | 16 GB |
| Sistem | CachyOS (Arch tabanlı), KDE Plasma |

## 📖 Beş dakikalık sözlük

| Terim | Kısaca |
|---|---|
| **Sanal makine** (konuk) | Bilgisayarın içinde çalışan ikinci bilgisayar |
| **GPU passthrough** | Gerçek ekran kartını sanal makineye vermek. "Single GPU" olanı, eldeki tek kartı vermek |
| **libvirt, QEMU, `virsh`** | Sanal makineyi yöneten, çalıştıran ve komutla denetleyen araçlar |
| **PCI adresi** | Kartın anakarttaki kapı numarası, örneğin `0000:0a:00.0` |
| **IOMMU grubu** | Birlikte verilmesi gereken aygıtlar. Kapı komşuları gibidir: birini taşırsanız öbürleri de gelir |
| **vfio-pci** | Aygıtı Linux'tan alıp sanal makineye hazırlayan sürücü |
| **BAR / Resizable BAR** | İşlemcinin kart belleğine baktığı pencere. Resizable BAR bu pencereyi büyütür. Sanal makine bilerek küçük pencereyle başlar; [tam boy sonradan açılır](#-örnek-windows-11-ve-ikinci-bir-makine) |
| **S3 / derin uyku** | Yalnız belleğin elektrik aldığı uyku. Dönüşte kartı temizleyen şey budur |
| **Kanca** (hook) | libvirt'in makine açılırken ve kapanırken çalıştırdığı betik |

## 🧰 Neler gerekiyor?

- Sanallaştırması ve IOMMU'su BIOS'ta açık bir bilgisayar
- `amdgpu` sürücüsüyle çalışan bir AMD ekran kartı
- Çalışan S3 uykusu ve saatle uyanma
- libvirt, QEMU, Python 3, `rtcwake`, `fuser`; pencereler için `kdialog` ya da `zenity`
- **Pencerede sorunsuz açılan** bir sanal makine
- Şiddetle önerilir: başka bir bilgisayar ya da telefondan SSH erişimi. Ekran siyahken en iyi arkadaşınız odur

Arch ve CachyOS'ta paketler:

```bash
sudo pacman -S --needed libvirt qemu-desktop edk2-ovmf virt-manager dnsmasq psmisc
sudo systemctl enable --now libvirtd.service
sudo usermod -aG libvirt "$USER"    # sonra oturumu kapatıp açın
```

## 🪜 Adım adım kurulum

Sıra önemli. Her adımın sonunda bir **Doğru mu?** denetimi var; o tamam olmadan sonrakine geçmeyin.

### Adım 1: Bilgisayar uygun mu?

```bash
git clone https://github.com/KZLTRK/one-click-single-gpu-passthrough.git
cd one-click-single-gpu-passthrough
./denetle.sh
```

Bu betik yalnızca okur, hiçbir şeyi değiştirmez.

**Doğru mu?** Son satır "engel yok" demeli. `[X]` satırı varsa yanında ne yapılacağı yazar.

### Adım 2: Uyuyup kendi uyanıyor mu?

Dönüş buna dayanıyor; o yüzden en başta deneyin. Açık işlerinizi kaydedin, sonra:

```bash
sudo rtcwake -m mem -s 20
```

Tuşlara ve fareye dokunmadan bekleyin.

**Doğru mu?** Bilgisayar uyumalı ve yaklaşık 20 saniye sonra **kendiliğinden** uyanmalı. Uyanmazsa ya da görüntü gelmezse devam etmeyin; önce BIOS'taki S3 ve RTC ile uyanma ayarlarını düzeltin.

### Adım 3: Sanal makineyi pencerede kurun

`virt-manager` ile UEFI (OVMF) ve Q35 kullanan bir makine kurun. Bu örnekte adı `ornek`. İşletim sistemini de içine kurun ve bir kez düzgünce kapatın.

**Doğru mu?** Makine pencerede açılıyor, internete çıkıyor ve kendi menüsünden kapanıyor olmalı. Aşağıdaki komut da `shut off` (kapalı) göstermeli:

```bash
virsh -c qemu:///system domstate ornek
```

### Adım 4: Adresleri bulun

```bash
./denetle.sh --ayar ornek > ayar.conf
```

Betik PCI adreslerini sizin yerinize bulur. Göz ucuyla karşılaştırmak için:

```bash
lspci -nn | grep -Ei 'vga|audio|usb'
```

Sonra `ayar.conf` dosyasını açıp boş kalan satırları doldurun:

| Satır | Ne yazılacak? |
|---|---|
| `DOSYALAR` | Makinenin disk dosyası. Birden çoksa aralarına boşluk |
| `NVRAM` | `virsh -c qemu:///system dumpxml --inactive ornek \| grep nvram` çıktısındaki yol |
| `GEREKEN_MB` | Kartı alacak makinenin belleği (MB) + 700. Taslaktaki sayı şimdiki belleğe göredir; belleği değiştirirseniz bunu da değiştirin |
| `SERVISLER` | Kartı kullanan arka plan hizmetleri, örneğin `lactd`. Yoksa boş bırakın |
| `EK_AYGITLAR` | Bütünüyle verilecek USB ve ses aygıtları. Vermek istemediğinizi silin |
| `DONUS_KOMUTU` | İsteğe bağlı: dönüş bitince yönetici olarak çalışacak kendi komutunuz. Gerekmiyorsa boş bırakın |

**Doğru mu?** `GPU=` satırındaki adres, `lspci` çıktısındaki ekran kartınızın adresi olmalı (başındaki `0000:` ile). Klavye ve fareniz, `EK_AYGITLAR` ya da `USB_TEKTEK` satırındaki bir USB denetleyicisine takılı olmalı; yoksa sanal makinede klavyesiz kalırsınız.

### Adım 5: Kartlı makineyi üretin

Pencereli makinenin tanımından, aynı diski kullanan ikinci bir tanım çıkarıyoruz:

```bash
virsh -c qemu:///system dumpxml --inactive ornek > pencereli.xml
./makine_uret.py pencereli.xml ayar.conf > gpu.xml
virt-xml-validate gpu.xml domain
virsh -c qemu:///system define gpu.xml
```

**Doğru mu?** Üçüncü komut `gpu.xml validates` yazmalı. `virsh -c qemu:///system list --all` çıktısında hem `ornek` hem `ornek-gpu` görünmeli.

**Kartlı makineniz zaten varsa** yenisini üretmeyin; aynı adla ikinci kez tanımlanamaz. `ayar.conf` içinde `MAKINE` satırına onun adını, `DOSYALAR` satırına onun disklerini yazın ve yalnız uygunluğuna bakın:

```bash
virsh -c qemu:///system dumpxml --inactive ornek-gpu > gpu.xml
./makine_uret.py --denetle gpu.xml ayar.conf
```

`TANIM UYGUN` yazmalı. Yazmazsa farkları tek tek söyler. Sık görülen fark: taslaktaki `EK_AYGITLAR`, makinenizde olmayan bir USB denetleyicisi içerir; onu satırdan silin. Makineniz klavye ve fareyi zaten tek tek alıyorsa `USB_TEKTEK` satırını da boş bırakabilirsiniz.

> [!IMPORTANT]
> `ornek-gpu` makinesini 6. adım bitmeden başlatmayın. İki makine aynı diski kullanır ve **aynı anda açılmamalıdır**; kurulumdan sonra kanca bunu engeller.

### Adım 6: Kurun

Önce ne yapacağına bakın. Seçeneksiz çalışınca yalnız planı gösterir:

```bash
./kur.sh
```

Planın üstünde `ÇAKIŞMA` yazıyorsa aynı makine için eskiden kalma bir libvirt kancanız var demektir. İkisi kartı aynı anda taşımaya kalkar; bu yüzden kurulum durur. Eski kancayı `/etc/libvirt/hooks` klasörünün **dışına** taşıyın, eski menü kısayolunuzu da kaldırın. Başka makinelere ait kancalar ve yalnız `started` ile `stopped` anlarında çalışanlar (örneğin klasör paylaşımı açanlar) kalabilir.

Plan içinize sindiyse:

```bash
sudo ./kur.sh --uygula
sudo /usr/local/lib/tek-gpu/gecis.sh denetle && echo HAZIR
```

Kurulum, üzerine yazacağı dosyaları önce `/var/lib/tek-gpu-kurulum/yedek` içine kopyalar.

**Doğru mu?** Son komut `HAZIR` yazmalı. Yazmazsa nedenini söyler.

> [!NOTE]
> Kurulum, sizin kullanıcınıza yalnız `tek-gpu.service` birimini **şifresiz başlatma** izni verir. İstemiyorsanız `/etc/polkit-1/rules.d/61-tek-gpu.rules` dosyasını silin; geçişte şifre sorulur.

### Adım 7: İlk geçiş

> [!WARNING]
> Geçişte bu bilgisayardaki **bütün masaüstü oturumları kapanır**. Kaydedilmemiş işler kaybolur. Önce her şeyi kaydedin ve kapatın.

1. [Siyah ekrandan kurtarma](#-siyah-ekrandan-kurtarma) bölümünü telefonunuzda açın.
2. Uygulama menüsünden **Sanal Makineye Geç (ekran kartıyla)** girişine tıklayıp onaylayın.
3. Ekran bir süre kararır, ardından sanal makine görünür.
4. Görüntü geldiyse **15 dakika dolmadan** sanal makineyi kendi menüsünden kapatın.

Bu 15 dakika deneme sınırıdır. Görüntü hiç gelmezse makine kendiliğinden kapatılır ve Linux geri döner. İlk başarılı kapatmadan sonra sınır kalkar.

**Doğru mu?** Linux giriş ekranı geri gelmeli ve şu komut `dönüş bitti` satırını göstermeli:

```bash
grep 'dönüş bitti' /var/log/tek-gpu.log
```

## 🎮 Günlük kullanım

| İstediğiniz | Yapacağınız |
|---|---|
| Sanal makineye geçmek | Menüde **Sanal Makineye Geç (ekran kartıyla)** |
| Linux'a dönmek | Sanal makineyi kendi menüsünden kapatmak |
| Makine dondu | Kasanın güç düğmesine 10 saniye içinde 3 kısa basış |
| 15 dakikalık sınırı geri açmak | `sudo /usr/local/lib/tek-gpu/gecis.sh sure ac` |
| Ne olduğunu görmek | `less /var/log/tek-gpu.log` |

> [!NOTE]
> Dönüşte ekranın kararması ve bilgisayarın kapanmış gibi görünmesi **normaldir**: bilgisayar birkaç saniye uyur, yeniden başlamaz. Denenen bilgisayarda masaüstü macOS'tan yaklaşık 17, Windows'tan yaklaşık 19 saniyede geldi. Karşınıza yeni bir oturum çıkar; geçişten önce açık olan uygulamalar kapanmıştır. Yeniden başlatma olup olmadığını `uptime -s` ile görebilirsiniz; bilgisayarın açılış saatini yazar.

Dönüşte bilgisayar uyurken klavyeye basmayın. Kahve tazelemek için kısa, meraktan tuşa basmak için uzun bir süre.

## 🆘 Siyah ekrandan kurtarma

Bu bölümü ilk geçişten **önce** okuyun. Adımları sırayla uygulayın; bir adım işe yararsa durun.

1. **Bekleyin.** Süre sınırı açıksa sanal makine 15 dakika sonunda kapatılır. Kapanmazsa 90 saniye sonra zorlanır.
2. **Güç düğmesine bir kez kısa basın.** Sanal makineye kapanma isteği gider. Bazı sistemler bunu yok sayar ya da uyku sayar.
3. **Güç düğmesine 10 saniye içinde 3 kez kısa basın.** Sanal makine zorla kapatılır ve dönüş başlar. Sanal makinedeki kaydedilmemiş işler kaybolur.
4. **6 dakika bekleyin.** Dönüş tamamlanmazsa ya da masaüstü açılmazsa bekçi Linux'u yeniden başlatır.
5. **SSH erişiminiz varsa** başka bir aygıttan bağlanın:

   ```bash
   virsh -c qemu:///system destroy ornek-gpu    # makineyi zorla kapatır
   tail -n 40 /var/log/tek-gpu.log              # ne olduğunu gösterir
   sudo systemctl reboot                        # masaüstü yine de gelmezse
   ```

6. **Son çare:** güç düğmesini bilgisayar kapanana kadar basılı tutun, sonra açın. Bu, elektriği kesmekle aynıdır; o anda yazılan dosyalar zarar görebilir.

Yeniden başlatınca Linux olağan biçimde açılır: kurulum açılışta hiçbir şey başlatmaz ve kart Linux'ta kalır.

Ardından nedeni bulmak için:

```bash
grep HATA /var/log/tek-gpu.log
journalctl -b -1 -u tek-gpu-bekci.service    # yeniden başlatma olduysa bir önceki açılış
```

Günlükteki son satır "saniyelik uyku" diyorsa bilgisayar uykudan uyanamamıştır; 2. adıma dönün.

## 🔧 Sık hatalar ve çözümleri

| Gördüğünüz | Nedeni | Çözüm |
|---|---|---|
| `Donanım sanallaştırması kapalı` ya da `IOMMU kapalı` | BIOS ayarı | SVM ve IOMMU'yu (Intel'de VT-x ve VT-d) açın |
| `IOMMU grubunda başka aygıt var` | Kart grubunu paylaşıyor | Kartı başka yuvaya takmayı ya da BIOS güncellemesini deneyin. Çözülmezse bu düzenek uygun değil |
| `modülü çalışan çekirdek için yok` | Çekirdek güncellendi | Bilgisayarı bir kez yeniden başlatın |
| `Aynı diski kullanan ... açık` | Pencereli makine çalışıyor | Önce onu kapatın |
| `Başka bir sanal makine ... açık` | Kartı ya da belleği o kullanıyor olabilir | Önce onu kapatın |
| `ÇAKIŞMA:` | Aynı makine için başka bir kanca var | 6. adımdaki açıklamaya bakın |
| `Paket güncellemesi sürüyor` | pacman çalışıyor | Bitmesini bekleyin |
| `diski, konuğa verilecek denetleyicide` | USB bellek ya da disk takılı | Güvenle çıkarın |
| `Boş bellek yetersiz` | Makineye çok bellek verilmiş | Makinenin belleğini ve `GEREKEN_MB` değerini birlikte azaltın |
| `BAR2 küçültülemedi` | Kart ya da BIOS izin vermiyor | BIOS'ta Resizable BAR ayarını değiştirip yeniden deneyin |
| Görüntü var, klavye yok | Klavye verilmeyen bir USB kapısında | Başka kapıya takın ya da `ayar.conf` dosyasını düzeltip yeniden kurun |

`ayar.conf` değiştiyse `sudo ./kur.sh --uygula` komutunu yeniden çalıştırın. USB ya da ses aygıtı değiştiyse 5. adımı da yineleyin.

## 🐛 Bilinen sorunlar

Denenen bilgisayarda görülenler:

- **iMessage ve FaceTime oturumu kapanıyor.** macOS'ta giriş yapılıyor, birkaç saniye sonra Apple sunucusu kaydı `6001` yanıtıyla geri çeviriyor. Nedeni kanıtlanmadı, çözümü yok.
- **Dönüşte anakart sesi bazen kayboluyor** ve yalnız HDMI sesi görünüyor. Bu depoda onarım betiği yok, çünkü çözüm ses yongasına göre değişiyor. Kendi betiğiniz varsa `DONUS_KOMUTU` satırına yazın; yoksa bilgisayarı yeniden başlatmayı deneyin.
- **macOS bazen 180 Hz yerine en çok 120 Hz sunuyor.** Nedeni kanıtlanmadı.
- **Kartın HDMI/DisplayPort sesi sanal makineye verilmiyor.** Bilerek: verilince kart dönüşte kayboluyordu. Ses için anakart sesini ya da USB kulaklık kullanın.
- **Uyarı penceresi 15 dakikalık sınırdan söz etmeyi sürdürüyor**, sınır kalktıktan sonra bile. Yalnız yazı yanlış: pencere, yöneticiye ait durum klasörünü okuyamıyor. Gerçek durumu `sudo /usr/local/lib/tek-gpu/gecis.sh sure` gösterir.
- **RX 6600 dışında `YAZMAC=hayir` kalmalı.** Bu ayar kartın içinden Navi 23'e özgü adresleri okur.

Dağıtım farkları (denenmedi): betikler `libvirtd.service`, `display-manager.service` ve systemd bekler. Güncelleme denetimi yalnız pacman'i tanır.

## 🍏 Örnek: macOS

Özgün düzenek macOS Sequoia 15 ile kullanıldı. Bu depo macOS kurmayı anlatmaz; içinde macOS, OpenCore, disk kalıbı, seri numarası ya da Apple'a ait bir anahtar **yoktur**. Kurulum için:

- [Dortania OpenCore Kurulum Rehberi](https://dortania.github.io/OpenCore-Install-Guide/)
- [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) ve [WhateverGreen](https://github.com/acidanthera/WhateverGreen)

Özgün düzenekte işe yarayan ayrıntılar:

- Pencereli ve kartlı makine için **ayrı OpenCore kalıpları** kullanıldı. Bu durumda `gpu.xml` içindeki OpenCore disk yolunu elle değiştirin.
- Kartlı kalıpta WhateverGreen vardı; `ResizeAppleGpuBars` değeri `0` idi.
- macOS kendiliğinden uyumamalı: Sistem Ayarları'nda otomatik uykuyu kapatın.
- macOS'ta güç düğmesine bir kısa basış uyku sayılabilir. Güvenilir yol Apple menüsünden **Sistemi Kapat**, acil durumda üç basıştır.

> [!CAUTION]
> Apple'ın macOS lisansı, macOS'un Apple markalı olmayan bilgisayarlarda kullanılmasına **izin vermez**. Bu örneği uygulamak sizin kararınız ve sizin sorumluluğunuzdur.

## 🪟 Örnek: Windows 11 ve ikinci bir makine

Her makine kendi adıyla, öbürüne dokunmadan **yan yana** kurulur. İlk makineniz çalışıyorsa ikincisi için 4, 5 ve 6. adımları ayrı bir ayar dosyasıyla yineleyin:

```bash
./denetle.sh --ayar win11 > ayar-windows.conf    # sonra boş satırları doldurun
./kur.sh --ad windows                            # planı gösterir
sudo ./kur.sh --ad windows --uygula
sudo /usr/local/lib/tek-gpu-windows/gecis.sh denetle && echo HAZIR
```

Menüye sonunda `windows` yazan ikinci bir kısayol eklenir. Bu makinenin bütün adları `tek-gpu-windows` olur; günlüğü `/var/log/tek-gpu-windows.log`, bekçisi `tek-gpu-windows-bekci.service` içindedir.

**Doğru mu?** Son komut `HAZIR` yazmalı ve menüde iki kısayol görünmeli. Aynı anda yalnız bir makine açılabilir; ikincisi açılmak istenirse geçiş başlamadan durur.

Windows 11 için ayrıca:

- **TPM:** Windows 11 sanal bir TPM kullanır. Klasörünü `NVRAM` satırına ekleyin ki her geçişte o da yedeklensin: `NVRAM="/yol/ornek_VARS.fd /yol/tpm2"`. Yolu `sudo find /var/lib/libvirt/swtpm -name tpm2` gösterir.
- **Resizable BAR:** İşlemcinin, ekran kartı belleğinin küçük bir parçası yerine tamamını tek seferde görmesini sağlar; bazı oyunları hızlandırabilir.

  **Başta kapalı görünmesi hata değildir.** Kurulum bilerek 256 MB'lık küçük pencereyle başlar; böylece ilk geçişte sorun çıkarabilecek bir şey eksilir. BIOS ayarınız değişmez, dönüşte Linux eski boyutuna kavuşur.

  **Tam boyu açmak:** Önce küçük pencereyle bir kez sorunsuz gidip dönün. Sonra Linux'ta, sanal makine kapalıyken:

  ```bash
  sudo /usr/local/lib/tek-gpu-windows/gecis.sh bar tam
  ```

  Ayar bir sonraki geçişte denenir. Görüntü gelirse Windows'u Başlat menüsünden kapatın; tam boy kalıcı olur.

  **Görüntü gelmezse:** Kasanın güç düğmesine 10 saniye içinde 3 kez kısa basın. Sanal makine zorla kapanır, Linux geri gelir. Sonra küçük pencereye dönün:

  ```bash
  sudo /usr/local/lib/tek-gpu-windows/gecis.sh bar kucuk
  ```

  Güç düğmesine basınca betik küçük pencereye zaten kendisi döner; bu komut işi sağlama alır. 15 dakikalık sınıra güvenmeyin: ilk başarılı geçişten sonra kalkar. Hangi ayarın seçili olduğunu aynı komutu `bar` sözünden sonrasını yazmadan çalıştırarak görebilirsiniz (`kucuk`: küçük, `dene`: tam boy sonraki geçişte denenecek, `tam`: tam boy kalıcı).

  **Windows'ta açık mı?** Aygıt Yöneticisi > Görüntü bağdaştırıcıları > ekran kartınız > Özellikler > Kaynaklar yolunu izleyin. Listede "Büyük Bellek Aralığı" (Large Memory Range) varsa açıktır. AMD yazılımında adı Smart Access Memory'dir; Performans > Ayarlama (Tuning) sayfasındadır.

  **Ne denendi?** 2026-12-29'da önceki düzende kullanıcı Windows içinde açık olduğunu gördü. 2026-12-30'da bu depodaki sürüm tam boy pencereyle sorunsuz gidip döndü, ama Windows içinden açık mı diye bakılmadı. O geçişte ayar önceki düzenden taşınmıştı; `bar tam` komutuyla açıp geçiş yapmak **denenmedi**. Başka bilgisayarlarda **hiç denenmedi**.

  Windows ilk ve tek makinenizse komutlardaki `tek-gpu-windows` yerine `tek-gpu` yazın.
- **Kapatma:** Başlat menüsünden **Kapat**'ı seçin, "Yeniden başlat"ı değil. Süre sınırı açıkken Windows güncellemesi başlatmayın; sınır dolunca makine zorla kapatılabilir.

## 🧹 Geri alma

1. Sanal makineyi kapatın ve Linux masaüstüne dönün.
2. Kurulumu kaldırın:

   ```bash
   sudo ./kaldir.sh
   ```

   Kurulan dosyalar silinir. Kurulumdan önce var olanlar yedekten geri konur. Ek makine için: `sudo ./kaldir.sh --ad windows`.
3. Kartlı makinenin tanımını silin. `--keep-nvram` seçeneğini atlamayın; bu dosyayı pencereli makine de kullanır:

   ```bash
   virsh -c qemu:///system undefine ornek-gpu --keep-nvram
   ```

**Doğru mu?** `ls /usr/local/lib/tek-gpu` komutu "böyle bir dosya yok" demeli. Pencereli makineniz ve diski yerinde durur.

Günlük ve yedekler incelenebilsin diye bırakılır: `/var/log/tek-gpu.log`, `/var/lib/tek-gpu`, `/var/lib/tek-gpu-kurulum`.

## 📂 Hangi dosya ne işe yarıyor?

| Dosya | Görevi |
|---|---|
| `denetle.sh` | Bilgisayarın uygunluğuna bakar, `ayar.conf` taslağı üretir. Yalnız okur |
| `ayar.conf.ornek` | Açıklamalı örnek ayar |
| `makine_uret.py` | Pencereli makineden kartlı makinenin tanımını üretir |
| `kur.sh`, `kaldir.sh` | Plan gösterme, yedekli kurulum ve geri alma |
| `dosyalar/gecis.sh` | Asıl iş: kartı götürür ve getirir |
| `dosyalar/bekci.py` | Güç düğmesini, süre sınırını ve dönüşü izler |
| `dosyalar/usb_aktar.py` | Paylaşılan USB denetleyicisindeki aygıtları tek tek aktarır |
| `dosyalar/kart_yazmac.py` | Kart temiz mi diye bakar (yalnız Navi 23, yalnız okur) |
| `dosyalar/kanca.sh` | libvirt kancası; açılış ve kapanışta `gecis.sh` betiğini çağırır |
| `dosyalar/son-care.sh`, `kapanis-sonu.sh` | Sürücü çökerse yeniden başlatmanın takılmasını önler |
| `dosyalar/tek-gpu*` ve `61-tek-gpu.rules` | Menü kısayolu, systemd birimleri ve başlatma izni |
| `sinama/` | Sahte sistemde çalışan sınamalar; gerçek karta dokunmaz |

Betikleri değiştirirseniz:

```bash
bash sinama/sina_gecis.sh && python3 sinama/sina_bekci.py && bash sinama/sina_kur.sh
```

## 📜 Lisans ve sorumluluk

Kod [MIT lisansıyla](LICENSE) paylaşılır. Başkasından alınan bilgiler ve bağlantılar: [KAYNAKLAR.md](KAYNAKLAR.md).

Hiçbir garanti verilmez. Bu düzenek ekran sürücüsünü, oturumları ve uykuyu yönetir; veri kaybı ve siyah ekran olasıdır. **Kullanmadan önce yedek alın; sonuçların sorumluluğu size aittir.** Bu proje Apple, AMD ya da başka bir şirketle bağlantılı değildir; adı geçen markalar sahiplerinindir.
