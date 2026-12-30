#!/bin/bash
# Çökmüş ekran sürücüsü olağan yeniden başlatmanın son adımını kilitler. $1 sn sonra hâlâ buradaysak
# diskler eşitlenip salt okunur yapılır ve makine çekirdekten yeniden başlatılır.
exec 3>"${2:-/proc/sysrq-trigger}" 4<> <(:)
bekle() { read -rt "$1" -u 4; }
bekle "${1:-45}"
for t in s u b; do echo $t >&3; bekle "${3:-3}"; done
