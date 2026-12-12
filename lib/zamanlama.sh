#!/bin/bash
# ==============================================================================
# lib/zamanlama.sh - Otomatik günlük rapor (cron) modülü
# /etc/cron.d/ altına bir dosya yazarak programın her gün belirli saatte
# kendiliğinden çalışmasını sağlar.
# ==============================================================================

CRON_DOSYA="/etc/cron.d/kullanici-analiz"

# Cron görevinin kurulu olup olmadığını yazar
cron_durumu() {
    if [[ -f "$CRON_DOSYA" ]]; then
        echo "KURULU -> $(grep -v -e '^#' -e '=' -e '^$' "$CRON_DOSYA")"
    else
        echo "KURULU DEGIL"
    fi
}

# Her gün CRON_SAAT:CRON_DAKIKA'da tüm formatlarda rapor üretecek görevi kurar
cron_kur() {
    cat > "$CRON_DOSYA" <<EOF
# Kullanici Aktivite Analiz Sistemi - otomatik gunluk rapor
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
$CRON_DAKIKA $CRON_SAAT * * * root "$BETIK_DIZIN/analiz.sh" -a -f hepsi >/dev/null 2>&1
EOF
    chmod 644 "$CRON_DOSYA"
    basari "Otomatik rapor kuruldu: her gün $(printf '%02d:%02d' "$CRON_SAAT" "$CRON_DAKIKA")"
}

# Cron görevini kaldırır
cron_kaldir() {
    if [[ -f "$CRON_DOSYA" ]]; then
        rm -f "$CRON_DOSYA"
        basari "Otomatik rapor kaldırıldı."
    else
        uyari "Zaten kurulu bir otomatik rapor yok."
    fi
}
