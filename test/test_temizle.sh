#!/bin/bash
# ==========================================================
# Test kullanıcılarını ve home dizinlerini siler.
# Kullanım: sudo ./test/test_temizle.sh
# ==========================================================
if [[ $EUID -ne 0 ]]; then
    echo "[HATA] Bu betik sudo ile çalıştırılmalıdır."
    exit 1
fi

for ad in ali ayse mehmet; do
    if id "$ad" &>/dev/null; then
        pkill -u "$ad" 2>/dev/null   # açık oturumu varsa kapat
        userdel -r "$ad" 2>/dev/null # -r: home dizinini de sil
        echo "[SILINDI] $ad"
    else
        echo "[YOK] $ad zaten mevcut değil."
    fi
done
