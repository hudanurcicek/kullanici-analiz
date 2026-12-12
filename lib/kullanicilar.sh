#!/bin/bash
# ==============================================================================
# lib/kullanicilar.sh - Kullanıcı bilgisi toplama modülü
# Kaynaklar: /etc/passwd (getent), /etc/login.defs, id, passwd -S
# ==============================================================================

# Sistemdeki "normal kullanıcı" UID başlangıcını /etc/login.defs'ten okur.
# Bulamazsa 1000 kabul eder.
uid_min_bul() {
    local deger
    deger=$(awk '/^UID_MIN/ {print $2; exit}' /etc/login.defs 2>/dev/null)
    echo "${deger:-1000}"
}

# Analiz edilecek kullanıcıları "ad:uid:gid:home:kabuk" biçiminde listeler.
# HEDEF_KULLANICI doluysa sadece o kullanıcıyı verir.
# Sistem hesapları (UID < UID_MIN), nobody (65534) ve giriş yapamayan
# hesaplar (nologin / false kabuğu) listeye alınmaz.
kullanicilari_getir() {
    local uid_min
    uid_min=$(uid_min_bul)

    if [[ -n "${HEDEF_KULLANICI:-}" ]]; then
        getent passwd "$HEDEF_KULLANICI" | awk -F: '{print $1":"$3":"$4":"$6":"$7}'
    else
        getent passwd | awk -F: -v min="$uid_min" '
            $3 >= min && $3 != 65534 && $7 !~ /(nologin|false|sync)$/ {
                print $1":"$3":"$4":"$6":"$7
            }' | sort -t: -k2,2n
    fi
}

# kullanici_var_mi AD  ->  kullanıcı sistemde varsa 0 döner
kullanici_var_mi() {
    getent passwd "$1" &>/dev/null
}

# Kullanıcının üye olduğu grupları virgülle ayırarak yazar
kullanici_gruplari() {
    id -nG "$1" 2>/dev/null | tr ' ' ','
}

# Kullanıcı sudo/admin/wheel grubundaysa EVET, değilse HAYIR yazar
sudo_yetkili_mi() {
    if id -nG "$1" 2>/dev/null | tr ' ' '\n' | grep -qxE 'sudo|admin|wheel'; then
        echo "EVET"
    else
        echo "HAYIR"
    fi
}

# Hesabın şifre durumunu yazar: ACIK, KILITLI, SIFRESIZ
# "passwd -S ali" çıktısı örn: "ali P 12/12/2026 0 99999 7 -1"
#   P = şifre var, L = kilitli, NP = şifre yok
hesap_durumu() {
    local kod
    kod=$(passwd -S "$1" 2>/dev/null | awk '{print $2}')
    case "$kod" in
        P)  echo "ACIK" ;;
        L)  echo "KILITLI" ;;
        NP) echo "SIFRESIZ" ;;
        *)  echo "?" ;;
    esac
}

# Menüdeki "Kullanıcıları listele" seçeneğinin çıktısı
kullanici_listesi_yazdir() {
    local ad uid gid home kabuk toplam=0

    echo "SISTEMDEKI GERCEK KULLANICILAR  (UID >= $(uid_min_bul))"
    echo "======================================================================"
    printf "%-12s %-6s %-6s %-9s %-10s %s\n" "KULLANICI" "UID" "SUDO" "HESAP" "KABUK" "HOME DIZINI"
    echo "----------------------------------------------------------------------"

    # Döngü verisini 3 numaralı dosya tanımlayıcısından okuyoruz; böylece
    # döngü içindeki komutlar yanlışlıkla bu veriyi (stdin) tüketemez.
    while IFS=: read -r ad uid gid home kabuk <&3; do
        printf "%-12s %-6s %-6s %-9s %-10s %s\n" \
            "$ad" "$uid" "$(sudo_yetkili_mi "$ad")" "$(hesap_durumu "$ad")" \
            "$(basename "$kabuk")" "$home"
        toplam=$((toplam + 1))
    done 3< <(kullanicilari_getir)

    echo "----------------------------------------------------------------------"
    echo "Toplam: $toplam kullanici"
    echo ""
    echo "GRUP UYELIKLERI"
    echo "----------------------------------------------------------------------"
    while IFS=: read -r ad _ <&3; do
        printf "%-12s : %s\n" "$ad" "$(kullanici_gruplari "$ad")"
    done 3< <(kullanicilari_getir)
}
