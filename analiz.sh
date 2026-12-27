#!/bin/bash
# ==============================================================================
# Proje     : Kullanıcı Aktivite Analiz Sistemi
# Açıklama  : Linux kullanıcılarını, oturum bilgilerini ve home dizinlerindeki
#             dosya sayılarını analiz ederek TXT / CSV / HTML rapor oluşturur.
# Kullanım  : sudo ./analiz.sh              -> menü arayüzü açılır
#             sudo ./analiz.sh -a [...]     -> menüsüz, doğrudan rapor üretir
#             ./analiz.sh -h                -> yardım
# ==============================================================================

set -u              # tanımlanmamış değişken kullanılırsa hata ver
umask 022           # oluşturulan dosyalar herkes tarafından okunabilsin
export LC_NUMERIC=C # ondalık ayırıcı her zaman nokta olsun (1.2M); Türkçe
                    # dil ayarında numfmt "1,2M" yazar, CSV'de ";" ile karışabilir

# Betiğin bulunduğu klasör (nereden çalıştırılırsa çalıştırılsın doğru yolu bulur)
BETIK_DIZIN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Ayarları ve modülleri yükle ---
if [[ ! -f "$BETIK_DIZIN/config.conf" ]]; then
    echo "[HATA] config.conf bulunamadı: $BETIK_DIZIN/config.conf" >&2
    exit 1
fi
source "$BETIK_DIZIN/config.conf"

for modul in ortak kullanicilar oturum dosya rapor zamanlama menu; do
    if [[ ! -f "$BETIK_DIZIN/lib/$modul.sh" ]]; then
        echo "[HATA] Modül eksik: lib/$modul.sh" >&2
        exit 1
    fi
    source "$BETIK_DIZIN/lib/$modul.sh"
done

# --- Varsayılan değerler ---
HEDEF_KULLANICI=""
FORMAT="$VARSAYILAN_FORMAT"
MENUSUZ=0
CRON_ISLEM=""

yardim() {
    cat <<EOF
Kullanıcı Aktivite Analiz Sistemi

Kullanım: sudo $0 [SEÇENEKLER]

Parametre verilmezse menü arayüzü açılır.

Seçenekler:
  -a              Menüyü açmadan tüm kullanıcılar için rapor oluştur
  -u KULLANICI    Sadece bu kullanıcıyı analiz et (menüsüz rapor üretir)
  -f FORMAT       Rapor formatı: txt | csv | html | hepsi   (varsayılan: $VARSAYILAN_FORMAT)
  -d GUN          Son kaç günde değişen dosyalar sayılsın   (varsayılan: $SON_GUN)
  -p GUN          Kaç gün giriş yapmayan pasif sayılsın      (varsayılan: $PASIF_GUN)
  -o DIZIN        Raporların kaydedileceği klasör
  -z ISLEM        Otomatik günlük rapor: kur | kaldir | durum
  -h              Bu yardımı göster

Örnekler:
  sudo $0                       # menü arayüzü
  sudo $0 -a                    # tüm formatlarda rapor
  sudo $0 -a -f html -d 14      # son 14 günlük aktiviteyle HTML rapor
  sudo $0 -a -u ali -f txt      # sadece 'ali' için TXT rapor
  sudo $0 -z kur                # her gün $(printf '%02d:%02d' "$CRON_SAAT" "$CRON_DAKIKA") otomatik rapor
EOF
}

# --- Komut satırı parametrelerini işle (getopts) ---
parametreleri_isle() {
    local secenek
    while getopts ":au:f:d:p:o:z:h" secenek; do
        case "$secenek" in
            a) MENUSUZ=1 ;;
            u) HEDEF_KULLANICI="$OPTARG" ;;
            f) case "$OPTARG" in
                   txt|csv|html|hepsi) FORMAT="$OPTARG" ;;
                   *) hata "Geçersiz format: $OPTARG (txt, csv, html veya hepsi olmalı)"; exit 1 ;;
               esac ;;
            d) sayi_mi "$OPTARG" || { hata "-d pozitif bir tam sayı olmalı."; exit 1; }
               SON_GUN="$OPTARG" ;;
            p) sayi_mi "$OPTARG" || { hata "-p pozitif bir tam sayı olmalı."; exit 1; }
               PASIF_GUN="$OPTARG" ;;
            o) RAPOR_DIZIN="$OPTARG" ;;
            z) case "$OPTARG" in
                   kur|kaldir|durum) CRON_ISLEM="$OPTARG" ;;
                   *) hata "-z için geçerli değerler: kur, kaldir, durum"; exit 1 ;;
               esac ;;
            h) yardim; exit 0 ;;
            :) hata "-$OPTARG parametresi bir değer istiyor."; exit 1 ;;
            \?) hata "Geçersiz parametre: -$OPTARG"; echo "Yardım için: $0 -h" >&2; exit 1 ;;
        esac
    done

    if [[ -n "$HEDEF_KULLANICI" ]] && ! kullanici_var_mi "$HEDEF_KULLANICI"; then
        hata "'$HEDEF_KULLANICI' adlı kullanıcı sistemde yok."
        exit 1
    fi
    # -u verildiyse menü yerine doğrudan rapor üret
    [[ -n "$HEDEF_KULLANICI" ]] && MENUSUZ=1
}

# --- Ana akış ---
main() {
    parametreleri_isle "$@"
    root_kontrol "$@"

    # Geçici çalışma klasörü; program nasıl biterse bitsin (trap) silinir
    GECICI_DIZIN=$(mktemp -d /tmp/kullanici-analiz.XXXXXX)
    trap 'rm -rf "$GECICI_DIZIN"' EXIT
    # Ctrl+C ile durdurulursa: menü açıksa ekranı geri getir, mesaj yaz, çık
    trap '[[ $SESSIZ -eq 1 ]] && { tput rmcup; SESSIZ=0; }; echo; uyari "İşlem kullanıcı tarafından durduruldu."; exit 130' INT

    if [[ -n "$CRON_ISLEM" ]]; then
        case "$CRON_ISLEM" in
            kur)    cron_kur ;;
            kaldir) cron_kaldir ;;
            durum)  echo "Otomatik rapor: $(cron_durumu)" ;;
        esac
        exit 0
    fi

    if (( MENUSUZ == 1 )); then
        rapor_olustur "$FORMAT" || exit 1
        # TXT rapor üretildiyse ekrana da bas
        local f
        for f in "${OLUSAN_RAPORLAR[@]}"; do
            if [[ "$f" == *.txt ]]; then
                echo ""
                cat "$f"
            elif [[ "$f" == *.csv && "$FORMAT" == "csv" ]]; then
                echo ""
                csv_tablo "$f"
            fi
        done
    else
        ana_menu
    fi
}

main "$@"
