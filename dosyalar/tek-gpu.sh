#!/bin/bash
# Menü kısayolu: uyarır, geçişi başlatır; başlamazsa nedenini gösterir.
sor()  { if command -v kdialog >/dev/null; then kdialog --title "$1" --warningcontinuecancel "$2"; else zenity --question --title "$1" --text "$2"; fi; }
hata() { if command -v kdialog >/dev/null; then kdialog --title "$1" --error "$2"; else zenity --error --title "$1" --text "$2"; fi; }
sinir=""
[ -e /var/lib/tek-gpu/onayli ] || sinir="
DENEME GEÇİŞİ: ekran siyah kalırsa bir şey yapmayın; sanal makine 15 dakika sonra kapatılır ve Linux döner.
Görüntü gelirse 15 dakika dolmadan sanal makineyi kendi menüsünden kapatın; sonraki geçişlerde süre sınırı olmaz.
"
sor "Sanal makineye geç" "Linux masaüstü kapanacak ve ekran sanal makineye geçecek.
Açık programlardaki kaydedilmemiş işler kaybolur.
$sinir
Dönmek için sanal makineyi kendi menüsünden kapatın.
Beklemek istemezseniz kasanın güç düğmesine 10 saniye içinde üç kez kısa basın: zorla kapanır, Linux döner." || exit 0
cikti=$(systemctl start tek-gpu.service 2>&1) && exit 0
hata "Geçilemedi" "$(grep HATA /var/log/tek-gpu.log | tail -n 2)
$cikti"
