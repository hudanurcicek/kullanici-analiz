#!/bin/bash
# ==============================================================================
# lib/dosya.sh - Home dizini dosya analizi modülü
# Kaynaklar: find, du, sort, uniq, numfmt
# -xdev : find/du başka bir diske/bağlama noktasına geçmesin (takılmayı önler)
# ==============================================================================

# home_istatistik HOME GUN
# Çıktı: "dosya|dizin|gizli|son_N_gun|boyut_kb|boyut_okunur"
home_istatistik() {
    local home="$1" gun="$2"
    local dosya dizin gizli son kb okunur

    if [[ ! -d "$home" ]]; then
        echo "0|0|0|0|0|-"
        return
    fi

    dosya=$(find "$home" -xdev -type f 2>/dev/null | wc -l)
    dizin=$(find "$home" -xdev -mindepth 1 -type d 2>/dev/null | wc -l)
    gizli=$(find "$home" -xdev -type f -name '.*' 2>/dev/null | wc -l)
    son=$(find "$home" -xdev -type f -mtime "-$gun" 2>/dev/null | wc -l)
    kb=$(du -sxk "$home" 2>/dev/null | awk '{print $1}')
    kb=${kb:-0}
    okunur=$(numfmt --to=iec --from-unit=1024 "$kb")   # 2048 KB -> 2.0M

    echo "$dosya|$dizin|$gizli|$son|$kb|$okunur"
}

# dosya_turu_dagilimi HOME [ADET]
# En çok bulunan dosya uzantılarını "sayi uzanti" biçiminde listeler.
# .bashrc gibi noktayla başlayan ve uzantısı olmayan dosyalar "(uzantisiz)" sayılır.
dosya_turu_dagilimi() {
    local home="$1" adet="${2:-10}"
    [[ -d "$home" ]] || return
    find "$home" -xdev -type f -printf '%f\n' 2>/dev/null |
        awk -F. '{ if (NF > 1 && $1 != "") print tolower($NF); else print "(uzantisiz)" }' |
        sort | uniq -c | sort -rn | head -n "$adet" |
        awk '{print $1, $2}'
}

# en_buyuk_dosyalar HOME [ADET]
# Çıktı: "boyut<TAB>yol"  (boyut okunur biçimde: 10K, 2.5M ...)
en_buyuk_dosyalar() {
    local home="$1" adet="${2:-5}"
    [[ -d "$home" ]] || return
    find "$home" -xdev -type f -printf '%s\t%p\n' 2>/dev/null |
        sort -t $'\t' -k1,1rn | head -n "$adet" |
        numfmt --to=iec --field=1 --delimiter=$'\t'
}

# son_degisen_dosyalar HOME [ADET]
# Çıktı: "YYYY-AA-GG SS:DD<TAB>yol"
son_degisen_dosyalar() {
    local home="$1" adet="${2:-5}"
    [[ -d "$home" ]] || return
    find "$home" -xdev -type f -printf '%T@\t%TY-%Tm-%Td %TH:%TM\t%p\n' 2>/dev/null |
        sort -t $'\t' -k1,1rn | head -n "$adet" | cut -f2-
}

# Menüdeki "Home dizini analizi" seçeneğinin çıktısı
dosya_analizi_yazdir() {
    local ad home istat dosya dizin gizli son kb okunur turler

    echo "HOME DIZINI ANALIZI  (son $SON_GUN gun icinde degisen dosyalar sayiliyor)"
    echo "=============================================================================="
    printf "%-12s %7s %6s %6s %8s %7s  %s\n" \
        "KULLANICI" "DOSYA" "DIZIN" "GIZLI" "SON_${SON_GUN}G" "BOYUT" "HOME"
    echo "------------------------------------------------------------------------------"

    while IFS=: read -r ad _ _ home _ <&3; do
        istat=$(home_istatistik "$home" "$SON_GUN")
        IFS='|' read -r dosya dizin gizli son kb okunur <<< "$istat"
        printf "%-12s %7s %6s %6s %8s %7s  %s\n" \
            "$ad" "$dosya" "$dizin" "$gizli" "$son" "$okunur" "$home"
    done 3< <(kullanicilari_getir)

    echo ""
    echo "EN COK BULUNAN DOSYA TURLERI (ilk 5)"
    echo "=============================================================================="
    while IFS=: read -r ad _ _ home _ <&3; do
        turler=$(dosya_turu_dagilimi "$home" 5 | awk '{printf "%s(%s)  ", $2, $1}')
        printf "%-12s : %s\n" "$ad" "${turler:--}"
    done 3< <(kullanicilari_getir)
}
