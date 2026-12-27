#!/bin/bash
# ==============================================================================
# lib/oturum.sh - Oturum (login) bilgisi analiz modülü
#
# Kaynaklar:
#   loginctl / who      -> şu an bağlı kullanıcılar (önce loginctl, yoksa who)
#   last                -> geçmiş başarılı girişler
#                          (Ubuntu 26.04'te wtmpdb, eski sürümlerde util-linux)
#   lastlog2 / lastlog  -> her kullanıcının son giriş zamanı
#   journalctl          -> başarısız giriş denemeleri: SSH ("Failed password"),
#                          konsol (login), su ve grafik giriş ekranı (gdm)
#
# Not: LC_ALL=C ile komutların çıktısı her zaman İngilizce/standart biçimde
#      gelir (Dec, Sat ...); böylece awk ile güvenle ayrıştırabiliriz.
# ==============================================================================

# loginctl_oturumlari -> systemd'nin tuttuğu oturum tablosu (başlık satırıyla).
# Sadece gerçek kullanıcı oturumları alınır: CLASS sütunu "user" ile başlayanlar.
# "manager" (arka plan servisi) ve "greeter" (giriş ekranı) satırları atlanır.
# CLASS sütunu olmayan eski systemd sürümlerinde bütün satırlar alınır.
# systemd çalışmıyorsa (loginctl yoksa ya da hata verirse) hiçbir şey yazmaz.
loginctl_oturumlari() {
    komut_var loginctl || return
    LC_ALL=C loginctl list-sessions --no-pager 2>/dev/null | awk '
        NR == 1 { for (i = 1; i <= NF; i++) if ($i == "CLASS") c = i
                  if ($1 == "SESSION") print; next }
        NF == 0 || / listed\.?$/ { next }
        c == 0 || $c ~ /^user/ { print }'
}

# Şu an açık olan oturumları listeler.
# Önce loginctl kullanılır: Ubuntu 26.04'te "who" her zaman doğru bilgi
# vermiyor (boş dönebiliyor ya da gerçek oturumları göstermiyor).
# loginctl yoksa (systemd olmayan sistemler) "who" kullanılır.
anlik_oturumlar() {
    local tablo
    tablo=$(loginctl_oturumlari)
    if [[ -n "$tablo" ]]; then
        (( $(wc -l <<< "$tablo") > 1 )) && echo "$tablo"
    else
        LC_ALL=C who 2>/dev/null
    fi
}

# Kullanıcının şu anki açık oturum sayısı
#   loginctl tablosunda kullanıcı adı 3. sütunda (SESSION UID USER ...),
#   who çıktısında 1. sütunda bulunur.
aktif_oturum_sayisi() {
    local tablo
    tablo=$(loginctl_oturumlari)
    if [[ -n "$tablo" ]]; then
        awk -v u="$1" 'NR > 1 && $3 == u {c++} END {print c+0}' <<< "$tablo"
    else
        LC_ALL=C who 2>/dev/null | awk -v u="$1" '$1 == u {c++} END {print c+0}'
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

# Başarısız giriş denemelerini sistem günlüğünden (journal) okur.
# Çıktı satırı: "TARIH KULLANICI KAYNAK"  (kaynak: IP adresi ya da terminal)
#   2026-12-12T13:50:00+0300 ayse 127.0.0.1
#   2026-12-27T15:02:11+0300 ali /dev/pts/1
#
# 1) SSH (sshd) her yanlış şifreyi şöyle yazar:
#   ... sshd-session[11841]: Failed password for ayse from 127.0.0.1 port 53548 ssh2
#   ... sshd-session[11841]: Failed password for invalid user bob from 10.0.0.5 ...
# 2) Konsol girişi (login), su ve grafik giriş ekranı (gdm) PAM üzerinden yazar:
#   ... su[2310]: pam_unix(su:auth): authentication failure; logname=hudanur ... user=ali
#   SSH de aynı denemeyi ayrıca "pam_unix(sshd:auth)" olarak yazdığı için
#   o satırlar atlanır; böylece bir deneme iki kez sayılmaz.
# (gdm sürecinin adı günlükte 15 karakterle kısaltılır: gdm-session-wor)
basarisiz_kayitlari() {
    journalctl --no-pager -q -o short-iso \
        _COMM=sshd _COMM=sshd-session _COMM=sshd-auth \
        _COMM=login _COMM=su _COMM=gdm-session-wor 2>/dev/null |
    awk '
        /Failed password for/ {
            kullanici = ""; ip = "-"
            for (i = 1; i <= NF; i++) {
                if ($i == "for" && kullanici == "") {
                    kullanici = $(i+1)
                    if (kullanici == "invalid") kullanici = $(i+3)
                }
                if ($i == "from") ip = $(i+1)
            }
            print $1, kullanici, ip
            next
        }
        /pam_unix\(.*:auth\): authentication failure/ && !/pam_unix\(sshd/ {
            kullanici = ""; kaynak = "-"
            for (i = 1; i <= NF; i++) {
                if ($i ~ /^user=/)  kullanici = substr($i, 6)
                if ($i ~ /^tty=./)  kaynak = substr($i, 5)
                if ($i ~ /^rhost=./) kaynak = substr($i, 7)
            }
            if (kullanici != "") print $1, kullanici, kaynak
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
# 3. yöntem: last (yıl yazmaz). Örnek:
#      hudanur tty2 local Sat Dec 12 13:24 - still logged in
#    Önce bu yıl kabul edilir; çıkan tarih gelecekte kalıyorsa (örneğin
#    ocak ayında aralıktaki bir girişe bakılıyorsa) geçen yıl kabul edilir.
son_giris_epoch() {
    local kullanici="$1" tarih="" komut epoch yil_tahmini=0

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
        yil_tahmini=1
    fi

    if [[ -n "$tarih" ]] && epoch=$(date -d "$tarih" +%s 2>/dev/null); then
        if (( yil_tahmini == 1 && epoch > $(date +%s) )); then
            tarih="$(( ${tarih:0:4} - 1 ))${tarih:4}"
            epoch=$(date -d "$tarih" +%s)
        fi
        echo "$epoch"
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
        printf "%-26s %-14s %s\n" "TARIH" "KULLANICI" "KAYNAK (IP / TERMINAL)"
        echo "$kayitlar" | awk '{printf "%-26s %-14s %s\n", $1, $2, $3}'
    else
        echo "Kayit yok."
    fi
}
