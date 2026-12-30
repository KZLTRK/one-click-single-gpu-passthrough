#!/bin/bash
# kur.sh ve kaldir.sh sınaması: her şey geçici bir sahte kökte olur, sisteme dokunmaz.
set -u
B=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf -- "$T"' EXIT
cp -r "$B/dosyalar" "$B/kur.sh" "$B/kaldir.sh" "$T"; K=$T/kok; H=0; export LANG=tr_TR.UTF-8 LC_ALL=tr_TR.UTF-8 HEDEF=$K
sina() { if eval "$2"; then echo "GEÇTİ $1"; else echo "KALDI $1"; H=1; fi; }
ayar() { sed "s/^MAKINE=[^ ]*/MAKINE=$1/" "$B/ayar.conf.ornek"; }
kur() { bash "$T/kur.sh" "$@" >"$T/cikti" 2>&1; }
ozet() { (cd "$K" && find . -type f -not -path '*windows*' -print0 | sort -z | xargs -0 sha256sum); }

mkdir -p "$K/etc/libvirt/hooks"
sina "ayar yokken durur" '! kur'
ayar ornek-gpu >"$T/ayar.conf"; ayar win-gpu >"$T/ayar-windows.conf"
sina "plan hiçbir şey yazmaz" 'kur && [ -z "$(find "$K" -type f)" ]'
sina "ilk makine kurulur" 'kur --uygula && [ -x "$K/usr/local/lib/tek-gpu/gecis.sh" ]'
sina "betikler depodakiyle aynı" 'cmp "$T/dosyalar/gecis.sh" "$K/usr/local/lib/tek-gpu/gecis.sh" && cmp "$T/dosyalar/tek-gpu.desktop" "$K/usr/local/share/applications/tek-gpu.desktop"'
once=$(ozet)
sina "aynı makine ikinci adla kurulamaz" 'cp "$T/ayar.conf" "$T/ayar-kopya.conf"; ! kur --ad kopya --uygula && grep -q ÇAKIŞMA "$T/cikti" && [ ! -e "$K/etc/tek-gpu-kopya" ]'
sina "ayrılmış ad reddedilir" '! kur --ad bekci --uygula'
sina "ikinci makine kurulur" 'kur --ad windows --uygula'
sina "ilk kurulum hiç değişmedi" '[ "$once" = "$(ozet)" ]'
sina "ikinci kopyada ilkinin adı kalmadı" '! grep -rnE "tek-gpu($|[^-])|tek-gpu-(bekci|usb|donus|son)" "$K"/usr/local/lib/tek-gpu-windows "$K"/etc/systemd/system/tek-gpu-windows* "$K"/etc/libvirt/hooks/qemu.d/tek-gpu-windows "$K"/etc/polkit-1/rules.d/61-tek-gpu-windows.rules "$K"/usr/local/share/applications/tek-gpu-windows.desktop'
sina "ikinci kopyanın sözdizimi" 'bash -n "$K/usr/local/lib/tek-gpu-windows/gecis.sh" && bash -n "$K/etc/libvirt/hooks/qemu.d/tek-gpu-windows" && python3 -c "import ast,sys; [ast.parse(open(f).read()) for f in sys.argv[1:]]" "$K"/usr/local/lib/tek-gpu-windows/*.py'
sina "kısayolun gösterdiği betik var" '[ -x "$K$(sed -n "s/^Exec=//p" "$K/usr/local/share/applications/tek-gpu-windows.desktop")" ]'
sina "kısayol adları farklı" 'grep -q "^Name=.*: windows$" "$K/usr/local/share/applications/tek-gpu-windows.desktop"'
printf 'case "$1:$2" in win-gpu:started) : ;; win-gpu:stopped) : ;; esac\n' >"$K/etc/libvirt/hooks/qemu"
sina "yalnız started/stopped kullanan kanca çakışma sayılmaz" 'kur --ad windows --uygula'
printf 'case "$1:$2" in win-gpu:prepare) : ;; esac\n' >"$K/etc/libvirt/hooks/qemu"
sina "kartı taşıyan eski kanca çakışma sayılır" '! kur --ad windows --uygula && grep -q ÇAKIŞMA "$T/cikti"'
sina "ikinci kaldırılınca ilki durur" 'bash "$T/kaldir.sh" --ad windows >/dev/null && [ "$once" = "$(ozet | grep -v "hooks/qemu$")" ] && [ -z "$(find "$K" -name "*tek-gpu-windows*" -type f)" ]'
sina "ilki de kaldırılır" 'bash "$T/kaldir.sh" >/dev/null && [ -z "$(find "$K" -path "*tek-gpu*" -type f -not -path "*/var/lib/*")" ]'
exit $H
