#!/bin/bash
# /usr/lib/systemd/system-shutdown/tek-gpu.sh : diskler ayrıldıktan sonra, en son adımda çalışır.
# Yalnızca konuk dönüşü başarısız olduysa: çökmüş sürücüye takılmadan doğrudan yeniden başlatır.
[ "${1:-}" = reboot ] && [ -e "${D:-/run/tek-gpu}/yeniden" ] || exit 0
T=${T:-/proc/sysrq-trigger}
sync; echo u >>"$T"; echo b >>"$T"
