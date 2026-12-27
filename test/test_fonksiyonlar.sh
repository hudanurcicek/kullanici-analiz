#!/bin/bash
# ==========================================================
# Fonksiyon (birim) testleri
# Amaç: lib/ klasöründeki modüllerin küçük fonksiyonlarını,
#       programın tamamını çalıştırmadan tek tek dener.
#       Her test "beklenen" ile "gerçek" sonucu karşılaştırır.
# Kullanım (sudo gerekmez):  bash test/test_fonksiyonlar.sh
# ==========================================================

PROJE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BETIK_DIZIN="$PROJE"
source "$PROJE/config.conf"
for modul in ortak kullanicilar oturum rapor; do
    source "$PROJE/lib/$modul.sh"
done
LOG_DOSYA=/dev/null          # testler log dosyasına yazmasın

GECEN=0
KALAN=0

# esit "AÇIKLAMA" BEKLENEN GERÇEK  ->  iki değer aynıysa testi geçer
esit() {
    if [[ "$2" == "$3" ]]; then
        echo "GECTI  $1"
        GECEN=$((GECEN + 1))
    else
        echo "KALDI  $1  (beklenen: '$2', gelen: '$3')"
        KALAN=$((KALAN + 1))
    fi
}

# kod "AÇIKLAMA" BEKLENEN_KOD komut...  ->  komutun çıkış kodunu kontrol eder
kod() {
    local aciklama="$1" beklenen="$2"; shift 2
    "$@"
    esit "$aciklama" "$beklenen" "$?"
}

SIMDI=$(date +%s)
GUN=86400

echo "--- lib/kullanicilar.sh ---"
esit "root kullanıcısı bulunur"             "var" "$(kullanici_var_mi root && echo var || echo yok)"
esit "olmayan kullanıcı bulunmaz"           "yok" "$(kullanici_var_mi yokkisi_12345 && echo var || echo yok)"
esit "olmayan kullanıcı sudo yetkili değil" "HAYIR" "$(sudo_yetkili_mi yokkisi_12345)"
esit "root'un grubu root"                   "root"  "$(kullanici_gruplari root)"

echo "--- lib/oturum.sh: kullanici_durumu ---"
esit "açık oturum varsa AKTIF"              "AKTIF"     "$(kullanici_durumu 1 0)"
esit "hiç giriş yoksa GIRIS_YOK"            "GIRIS_YOK" "$(kullanici_durumu 0 0)"
esit "2 gün önce giriş: NORMAL"             "NORMAL"    "$(kullanici_durumu 0 $((SIMDI - 2 * GUN)))"
esit "$((PASIF_GUN + 5)) gün önce giriş: PASIF" "PASIF" "$(kullanici_durumu 0 $((SIMDI - (PASIF_GUN + 5) * GUN)))"

echo "--- lib/ortak.sh ---"
kod  "sayi_mi 14 doğru"                     0 sayi_mi 14
kod  "sayi_mi abc yanlış"                   1 sayi_mi abc
kod  "sayi_mi 0 yanlış (pozitif olmalı)"    1 sayi_mi 0
kod  "sayi_mi -3 yanlış"                    1 sayi_mi -3
esit "gun_farki: 3 gün önce"                "3" "$(gun_farki $((SIMDI - 3 * GUN)))"
esit "tarih_yaz 0 ise '-'"                  "-" "$(tarih_yaz 0)"

echo "--- lib/rapor.sh: html_kacis ---"
esit "HTML özel karakterleri kaçışlanır"    "&lt;b&gt; &amp; &quot;x&quot;" "$(echo '<b> & "x"' | html_kacis)"

echo
echo "Sonuç: $GECEN test geçti, $KALAN test kaldı."
[[ $KALAN -eq 0 ]]
