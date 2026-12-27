#!/bin/bash
# ==============================================================================
# lib/ortak.sh - Ortak yardımcı fonksiyonlar
# Renkli mesajlar, log kaydı, yetki kontrolü ve küçük yardımcılar.
# ==============================================================================

# --- Terminal renkleri (ANSI kaçış kodları) ---
KIRMIZI='\033[0;31m'
YESIL='\033[0;32m'
SARI='\033[1;33m'
MAVI='\033[0;36m'
RENKSIZ='\033[0m'

# SESSIZ=1 olursa mesajlar ekrana yazılmaz, sadece log dosyasına gider.
# (Menü açıkken ekranı bozmamak için kullanılır.)
SESSIZ=${SESSIZ:-0}

# log_yaz SEVIYE "mesaj"  ->  loglar/analiz.log dosyasına tarihli satır ekler
log_yaz() {
    local seviye="$1"
    shift
    mkdir -p "$(dirname "$LOG_DOSYA")"
    echo "$(date '+%Y-%m-%d %H:%M:%S') [$seviye] $*" >> "$LOG_DOSYA"
}

# Ekrana renkli mesaj yazan fonksiyonlar (hepsi stderr'e yazar, rapor çıktısına karışmaz)
bilgi() {
    [[ $SESSIZ -eq 0 ]] && echo -e "${MAVI}[BILGI]${RENKSIZ} $*" >&2
    log_yaz BILGI "$*"
}
basari() {
    [[ $SESSIZ -eq 0 ]] && echo -e "${YESIL}[TAMAM]${RENKSIZ} $*" >&2
    log_yaz TAMAM "$*"
}
uyari() {
    [[ $SESSIZ -eq 0 ]] && echo -e "${SARI}[UYARI]${RENKSIZ} $*" >&2
    log_yaz UYARI "$*"
}
hata() {
    echo -e "${KIRMIZI}[HATA]${RENKSIZ} $*" >&2
    log_yaz HATA "$*"
}

# Root (yönetici) yetkisi kontrolü
# Diğer kullanıcıların home dizinlerini ve giriş kayıtlarını
# okumak için root gerekir.
root_kontrol() {
    if [[ $EUID -ne 0 ]]; then
        hata "Bu program root yetkisi ister."
        echo "       Şu şekilde çalıştırın:  sudo $0 $*" >&2
        exit 1
    fi
}

# komut_var KOMUT  ->  komut sistemde kuruluysa 0 (başarılı) döner
komut_var() {
    command -v "$1" &>/dev/null
}

# tarih_yaz EPOCH  ->  "12.12.2026 09:15" biçiminde tarih yazar (0 ise "-")
tarih_yaz() {
    if [[ "$1" -eq 0 ]]; then
        echo "-"
    else
        date -d "@$1" '+%d.%m.%Y %H:%M'
    fi
}

# gun_farki EPOCH  ->  verilen zamandan bugüne kaç gün geçtiğini yazar
gun_farki() {
    local simdi
    simdi=$(date +%s)
    echo $(( (simdi - $1) / 86400 ))
}

# sayi_mi DEGER  ->  pozitif tam sayıysa 0 döner
sayi_mi() {
    [[ "$1" =~ ^[0-9]+$ ]] && [[ "$1" -gt 0 ]]
}

# Program root olarak çalıştığı için oluşan dosyalar root'a ait olur.
# Bu fonksiyon dosyaların sahibini asıl kullanıcıya verir:
#   - sudo ile çalıştırıldıysa sudo'yu çalıştıran kullanıcı ($SUDO_USER),
#   - cron ile çalıştıysa ($SUDO_USER yok) proje klasörünün sahibi.
# Güvenlik: sadece programın kendi oluşturduğu dosyalara (raporlar, log) ve
# proje klasörünün içindeki klasörlere dokunur. "-o /etc" gibi bir klasör
# verilse bile o klasörün kendisi ve içindeki diğer dosyalar değişmez.
sahiplik_ayarla() {
    local kullanici="${SUDO_USER:-}" grup klasor
    if [[ -z "$kullanici" || "$kullanici" == "root" ]]; then
        kullanici=$(stat -c %U "$BETIK_DIZIN")
    fi
    [[ "$kullanici" == "root" ]] && return
    grup=$(id -gn "$kullanici" 2>/dev/null) || return

    # Grup adı açıkça yazılır ("kullanici:grup"). Sadece "kullanici:" yazınca
    # Ubuntu 26.04'teki chown grubu değiştirmiyor, dosya grubu root kalıyordu.
    chown "$kullanici:$grup" "$LOG_DOSYA" \
        ${OLUSAN_RAPORLAR[@]+"${OLUSAN_RAPORLAR[@]}"} 2>/dev/null

    for klasor in "$RAPOR_DIZIN" "$(dirname "$LOG_DOSYA")"; do
        klasor=$(realpath -m "$klasor")
        if [[ "$klasor" == "$BETIK_DIZIN"/* ]]; then
            chown -R "$kullanici:$grup" "$klasor" 2>/dev/null
        fi
    done
}
