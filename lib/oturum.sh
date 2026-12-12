#!/bin/bash
# ==============================================================================
# lib/oturum.sh - Oturum (login) bilgisi analiz modülü
#
# Kaynaklar:
#   who / loginctl      -> şu an bağlı kullanıcılar (26.04'te loginctl)
#   last                -> geçmiş başarılı girişler
#                          (Ubuntu 26.04'te wtmpdb, eski sürümlerde util-linux)
#   lastlog2 / lastlog  -> her kullanıcının son giriş zamanı
#   journalctl          -> başarısız giriş denemeleri (sshd "Failed password")
#
# Not: LC_ALL=C ile komutların çıktısı her zaman İngilizce/standart biçimde
#      gelir (Dec, Sat ...); böylece awk ile güvenle ayrıştırabiliriz.
# ==============================================================================

# Şu an açık olan oturumları listeler.
# Eski Ubuntu'da "who" yeterli. Ubuntu 26.04'te "who" boş döner; oturumlar
# systemd tarafından tutulur ve "loginctl list-sessions" ile görülür.
# ("manager" satırları gerçek oturum değil, arka plan servisidir; atlanır.)
anlik_oturumlar() {
    local sonuc
    sonuc=$(LC_ALL=C who 2>/dev/null)
    if [[ -n "$sonuc" ]]; then
        echo "$sonuc"
    elif komut_var loginctl; then
        LC_ALL=C loginctl list-sessions --no-pager 2>/dev/null |
            grep -v -w -e manager -e listed | grep -v '^$'
    fi
}

# Kullanıcının şu anki açık oturum sayısı
#   who çıktısında kullanıcı adı 1. sütunda,
#   loginctl çıktısında 3. sütunda (SESSION UID USER ...) bulunur.
aktif_oturum_sayisi() {
    if [[ -n "$(LC_ALL=C who 2>/dev/null)" ]]; then
        LC_ALL=C who | awk -v u="$1" '$1 == u {c++} END {print c+0}'
    else
        LC_ALL=C loginctl list-sessions --no-legend --no-pager 2>/dev/null |
            grep -v -w manager | awk -v u="$1" '$3 == u {c++} END {print c+0}'
    fi
}

# Tüm başarılı giriş kayıtlarını listeler.
# -w (uzun kullanıcı adlarını kesme) seçeneği yoksa seçeneksiz çalıştırır.
giris_listesi() {
    { LC_ALL=C last -w "$@" 2>/dev/null || LC_ALL=C last "$@" 2>/dev/null; } |
        grep -v -e '^$' -e 'begins' -e '^reboot'
}

# Toplam başarılı giriş sayısı
toplam_giris_sayisi() {
    giris_listesi | awk -v u="$1" '$1 == u {c++} END {print c+0}'
}

# Başarısız SSH giriş denemelerini sistem günlüğünden okur.
# Çıktı satırı: "2026-12-12T13:50:00+0300 ayse 127.0.0.1"
# Günlükteki örnek satır:
#   ... sshd-session[11841]: Failed password for ayse from 127.0.0.1 port 53548 ssh2
#   ... sshd-session[11841]: Failed password for invalid user bob from 10.0.0.5 ...
basarisiz_kayitlari() {
    journalctl --no-pager -q -o short-iso \
        _COMM=sshd _COMM=sshd-session _COMM=sshd-auth 2>/dev/null |
    awk '/Failed password for/ {
            kullanici = ""; ip = "-"
            for (i = 1; i <= NF; i++) {
                if ($i == "for" && kullanici == "") {
                    kullanici = $(i+1)
                    if (kullanici == "invalid") kullanici = $(i+3)
                }
                if ($i == "from") ip = $(i+1)
            }
            print $1, kullanici, ip
        }'
}

# Kullanıcının başarısız giriş denemesi sayısı
basarisiz_giris_sayisi() {
    basarisiz_kayitlari | awk -v u="$1" '$2 == u {c++} END {print c+0}'
}

# Kullanıcının son giriş zamanını EPOCH (1970'ten beri saniye) olarak yazar.
# Hiç giriş yoksa 0 yazar.
#
# 1. yöntem: lastlog2 (yoksa lastlog). Örnek satır:
#      ali   ssh   127.0.0.1   Sat Dec 12 13:49:24 +0300 2026
#    Son 5 alanı alıp "2026-12-12 13:49:24 +0300" biçimine çeviriyoruz.
# 2. yöntem: last -F (tam tarih). Örnek:
#      hudanur tty2 local Sat Dec 12 13:24:10 2026 - still logged in
# 3. yöntem: last (yıl yazmaz, bu yıl kabul edilir). Örnek:
#      hudanur tty2 local Sat Dec 12 13:24 - still logged in
son_giris_epoch() {
    local kullanici="$1" tarih="" komut

    # Ay adını (Jan, Feb ...) sayıya çeviren awk kodu; aşağıda tekrar kullanılıyor
    local ay_cevir='function ay(a) { return (index("JanFebMarAprMayJunJulAugSepOctNovDec", a) + 2) / 3 }'

    # --- 1. yöntem ---
    for komut in lastlog2 lastlog; do
        komut_var "$komut" || continue
        tarih=$(LC_ALL=C "$komut" 2>/dev/null | awk -v u="$kullanici" "$ay_cevir"'
            $1 == u && $NF ~ /^[0-9][0-9][0-9][0-9]$/ {
                printf "%s-%02d-%02d %s %s\n", $NF, ay($(NF-4)), $(NF-3), $(NF-2), $(NF-1)
                exit
            }')
        [[ -n "$tarih" ]] && break
    done

    # --- 2. yöntem ---
    if [[ -z "$tarih" ]]; then
        tarih=$(giris_listesi -F | awk -v u="$kullanici" "$ay_cevir"'
            $1 == u {
                for (i = 3; i <= NF; i++)
                    if ($i ~ /^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)$/ && $(i+4) ~ /^[0-9][0-9][0-9][0-9]$/) {
                        printf "%s-%02d-%02d %s\n", $(i+4), ay($(i+1)), $(i+2), $(i+3)
                        exit
                    }
            }')
    fi

    # --- 3. yöntem ---
    if [[ -z "$tarih" ]]; then
        tarih=$(giris_listesi | awk -v u="$kullanici" -v yil="$(date +%Y)" "$ay_cevir"'
            $1 == u {
                for (i = 3; i <= NF; i++)
                    if ($i ~ /^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)$/) {
                        printf "%s-%02d-%02d %s\n", yil, ay($(i+1)), $(i+2), $(i+3)
                        exit
                    }
            }')
    fi

    if [[ -n "$tarih" ]] && date -d "$tarih" +%s 2>/dev/null; then
        return
    fi
    echo 0
}

# kullanici_durumu AKTIF_OTURUM SON_GIRIS_EPOCH
#   AKTIF     : şu an bağlı
#   GIRIS_YOK : hiç giriş kaydı yok
#   PASIF     : PASIF_GUN günden uzun süredir giriş yapmamış
#   NORMAL    : diğer durumlar
kullanici_durumu() {
    local aktif="$1" epoch="$2"
    if (( aktif > 0 )); then
        echo "AKTIF"
    elif (( epoch == 0 )); then
        echo "GIRIS_YOK"
    elif (( $(gun_farki "$epoch") > PASIF_GUN )); then
        echo "PASIF"
    else
        echo "NORMAL"
    fi
}

# Menüdeki "Oturum analizi" seçeneğinin çıktısı
oturum_analizi_yazdir() {
    local ad aktif giris basarisiz epoch durum gun_once

    echo "ANLIK OTURUMLAR"
    echo "======================================================================"
    local oturumlar
    oturumlar=$(anlik_oturumlar)
    if [[ -n "$oturumlar" ]]; then
        echo "$oturumlar"
    else
        echo "Su an sisteme bagli kullanici yok."
    fi

    echo ""
    echo "KULLANICI BAZLI OTURUM OZETI  (pasif siniri: $PASIF_GUN gun)"
    echo "======================================================================"
    printf "%-12s %6s %10s  %-17s %8s  %-10s\n" \
        "KULLANICI" "GIRIS" "BASARISIZ" "SON GIRIS" "GUN ONCE" "DURUM"
    echo "----------------------------------------------------------------------"

    while IFS=: read -r ad _ <&3; do
        aktif=$(aktif_oturum_sayisi "$ad")
        giris=$(toplam_giris_sayisi "$ad")
        basarisiz=$(basarisiz_giris_sayisi "$ad")
        epoch=$(son_giris_epoch "$ad")
        durum=$(kullanici_durumu "$aktif" "$epoch")
        if (( epoch > 0 )); then gun_once=$(gun_farki "$epoch"); else gun_once="-"; fi

        printf "%-12s %6s %10s  %-17s %8s  %-10s\n" \
            "$ad" "$giris" "$basarisiz" "$(tarih_yaz "$epoch")" "$gun_once" "$durum"
    done 3< <(kullanicilari_getir)

    echo ""
    echo "SON 10 BASARILI GIRIS (last)"
    echo "======================================================================"
    giris_listesi | head -n 10
    [[ -z "$(giris_listesi | head -n 1)" ]] && echo "Kayit yok."

    echo ""
    echo "SON 10 BASARISIZ GIRIS DENEMESI (journalctl)"
    echo "======================================================================"
    local kayitlar
    kayitlar=$(basarisiz_kayitlari | tail -n 10)
    if [[ -n "$kayitlar" ]]; then
        printf "%-26s %-14s %s\n" "TARIH" "KULLANICI" "IP ADRESI"
        echo "$kayitlar" | awk '{printf "%-26s %-14s %s\n", $1, $2, $3}'
    else
        echo "Kayit yok."
    fi
}
