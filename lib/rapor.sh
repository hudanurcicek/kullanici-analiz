#!/bin/bash
# ==============================================================================
# lib/rapor.sh - Veri toplama ve rapor üretme modülü
#
# Çalışma mantığı:
#   1) veri_topla : her kullanıcı için tüm bilgileri toplar ve geçici bir
#                   veri dosyasına "|" ile ayrılmış TEK SATIR olarak yazar.
#   2) rapor_txt / rapor_csv / rapor_html : aynı veri dosyasını okuyup
#                   farklı biçimlerde rapor üretir.
#   Böylece analiz bir kez yapılır, istenen kadar formatta rapor üretilir.
#
# Veri dosyasındaki sütunlar (sırası önemli):
#   1 ad | 2 uid | 3 gruplar | 4 sudo | 5 hesap | 6 aktif_oturum | 7 giris
#   8 son_giris_epoch | 9 basarisiz | 10 durum | 11 dosya | 12 dizin
#   13 gizli | 14 son_N_gun | 15 boyut_kb | 16 boyut_okunur | 17 home | 18 kabuk
# ==============================================================================

# veri_topla CIKTI_DOSYASI
veri_topla() {
    local cikti="$1"
    local ad uid gid home kabuk
    local gruplar sudo hesap aktif giris epoch basarisiz durum istat

    : > "$cikti"     # dosyayı boşalt / oluştur

    while IFS=: read -r ad uid gid home kabuk <&3; do
        bilgi "Analiz ediliyor: $ad"
        gruplar=$(kullanici_gruplari "$ad")
        sudo=$(sudo_yetkili_mi "$ad")
        hesap=$(hesap_durumu "$ad")
        aktif=$(aktif_oturum_sayisi "$ad")
        giris=$(toplam_giris_sayisi "$ad")
        epoch=$(son_giris_epoch "$ad")
        basarisiz=$(basarisiz_giris_sayisi "$ad")
        durum=$(kullanici_durumu "$aktif" "$epoch")
        istat=$(home_istatistik "$home" "$SON_GUN")

        echo "$ad|$uid|$gruplar|$sudo|$hesap|$aktif|$giris|$epoch|$basarisiz|$durum|$istat|$home|$kabuk" >> "$cikti"
    done 3< <(kullanicilari_getir)

    if [[ ! -s "$cikti" ]]; then
        uyari "Analiz edilecek kullanıcı bulunamadı."
        return 1
    fi
}

# ozet_hesapla VERI  ->  genel istatistikleri OZ_ ile başlayan değişkenlere yazar
ozet_hesapla() {
    read -r OZ_TOPLAM OZ_AKTIF OZ_PASIF OZ_GIRISYOK OZ_SUDO OZ_DOSYA OZ_SONN \
            OZ_BOYUT_KB OZ_BASARISIZ OZ_ENCOK OZ_ENCOK_SAYI < <(
        awk -F'|' '
            {
                n++
                if ($10 == "AKTIF")     a++
                if ($10 == "PASIF")     p++
                if ($10 == "GIRIS_YOK") g++
                if ($4  == "EVET")      s++
                d += $11; r += $14; b += $15; f += $9
                if ($11 > m) { m = $11; u = $1 }
            }
            END { print n+0, a+0, p+0, g+0, s+0, d+0, r+0, b+0, f+0, (u == "" ? "-" : u), m+0 }
        ' "$1")
    OZ_BOYUT=$(numfmt --to=iec --from-unit=1024 "$OZ_BOYUT_KB")
}

# uyarilari_uret VERI  ->  dikkat edilmesi gereken durumları satır satır yazar
uyarilari_uret() {
    local ad uid gruplar sudo hesap aktif giris epoch basarisiz durum
    local dosya dizin gizli son kb okunur home kabuk
    while IFS='|' read -r ad uid gruplar sudo hesap aktif giris epoch basarisiz durum \
                          dosya dizin gizli son kb okunur home kabuk; do
        [[ "$durum" == "PASIF" ]] &&
            echo "$ad: $(gun_farki "$epoch") gundur giris yapmamis (pasif hesap)."
        [[ "$durum" == "GIRIS_YOK" ]] &&
            echo "$ad: sisteme hic giris yapmamis."
        (( basarisiz >= BASARISIZ_ESIK )) &&
            echo "$ad: $basarisiz basarisiz giris denemesi var (esik: $BASARISIZ_ESIK)."
        (( kb > BOYUT_ESIK_MB * 1024 )) &&
            echo "$ad: home dizini $okunur, sinir olan ${BOYUT_ESIK_MB}M asilmis."
        [[ "$hesap" == "SIFRESIZ" ]] &&
            echo "$ad: hesabin sifresi yok!"
        [[ "$hesap" == "KILITLI" ]] &&
            echo "$ad: hesap kilitli."
    done < "$1"
}

# Sistem bilgileri (rapor başlıklarında kullanılır)
sistem_bilgisi_al() {
    SB_MAKINE=$(hostname)
    SB_OS=$(awk -F= '/^PRETTY_NAME=/ {gsub(/"/, "", $2); print $2}' /etc/os-release 2>/dev/null)
    SB_KERNEL=$(uname -r)
    SB_TARIH=$(date '+%d.%m.%Y %H:%M:%S')
    SB_CALISMA=$(uptime -p 2>/dev/null | sed 's/^up //')
}
# ------------------------------------------------------------------------------
# TXT RAPOR
# ------------------------------------------------------------------------------
rapor_txt() {
    local veri="$1" cikti="$2"
    local ad uid gruplar sudo hesap aktif giris epoch basarisiz durum
    local dosya dizin gizli son kb okunur home kabuk uyarilar satir
    local cizgi="=================================================================================================================="
    local ince="------------------------------------------------------------------------------------------------------------------"

    sistem_bilgisi_al
    ozet_hesapla "$veri"
    uyarilar=$(uyarilari_uret "$veri")

    {
        echo "$cizgi"
        echo "                              LINUX KULLANICI AKTIVITE ANALIZ RAPORU"
        echo "$cizgi"
        echo "  Makine          : $SB_MAKINE"
        echo "  Isletim Sistemi : $SB_OS (Kernel $SB_KERNEL)"
        echo "  Rapor Tarihi    : $SB_TARIH"
        echo "  Calisma Suresi  : $SB_CALISMA"
        echo "  Ayarlar         : son $SON_GUN gun aktivite, $PASIF_GUN gun pasiflik siniri"
        echo "$cizgi"
        echo ""
        echo "1) KULLANICI TABLOSU"
        echo "$ince"
        printf "%-12s %-6s %-10s %-5s %-8s %6s %5s  %-16s %7s %6s %7s %7s\n" \
            "KULLANICI" "UID" "DURUM" "SUDO" "HESAP" "GIRIS" "HATA" "SON GIRIS" \
            "DOSYA" "DIZIN" "SON_${SON_GUN}G" "BOYUT"
        echo "$ince"
        while IFS='|' read -r ad uid gruplar sudo hesap aktif giris epoch basarisiz durum \
                              dosya dizin gizli son kb okunur home kabuk; do
            printf "%-12s %-6s %-10s %-5s %-8s %6s %5s  %-16s %7s %6s %7s %7s\n" \
                "$ad" "$uid" "$durum" "$sudo" "$hesap" "$giris" "$basarisiz" \
                "$(tarih_yaz "$epoch")" "$dosya" "$dizin" "$son" "$okunur"
        done < "$veri"
        echo "$ince"
        echo "  GIRIS: toplam basarili giris   HATA: basarisiz giris denemesi   SON_${SON_GUN}G: son $SON_GUN gunde degisen dosya"
        echo ""

        echo "2) OZET ISTATISTIKLER"
        echo "$ince"
        printf "  %-38s : %s\n" "Analiz edilen kullanici"            "$OZ_TOPLAM"
        printf "  %-38s : %s\n" "Su an aktif (bagli) kullanici"      "$OZ_AKTIF"
        printf "  %-38s : %s\n" "Pasif kullanici (>$PASIF_GUN gun)"  "$OZ_PASIF"
        printf "  %-38s : %s\n" "Hic giris yapmamis kullanici"       "$OZ_GIRISYOK"
        printf "  %-38s : %s\n" "Sudo yetkili kullanici"             "$OZ_SUDO"
        printf "  %-38s : %s\n" "Toplam basarisiz giris denemesi"    "$OZ_BASARISIZ"
        printf "  %-38s : %s\n" "Home dizinlerindeki toplam dosya"   "$OZ_DOSYA"
        printf "  %-38s : %s\n" "Son $SON_GUN gunde degisen dosya"   "$OZ_SONN"
        printf "  %-38s : %s\n" "Home dizinlerinin toplam boyutu"    "$OZ_BOYUT"
        printf "  %-38s : %s\n" "En cok dosyaya sahip kullanici"     "$OZ_ENCOK ($OZ_ENCOK_SAYI dosya)"
        echo ""

        echo "3) UYARILAR"
        echo "$ince"
        if [[ -n "$uyarilar" ]]; then
            echo "$uyarilar" | sed 's/^/  [!] /'
        else
            echo "  Dikkat gerektiren bir durum bulunamadi."
        fi
        echo ""

        echo "4) KULLANICI DETAYLARI"
        echo "$ince"
        while IFS='|' read -r ad uid gruplar sudo hesap aktif giris epoch basarisiz durum \
                              dosya dizin gizli son kb okunur home kabuk; do
            echo ""
            echo "  >> $ad  (UID $uid, kabuk $kabuk, home $home)"
            echo "     Gruplar        : $gruplar"
            echo "     Gizli dosya    : $gizli"
            echo "     Dosya turleri  : $(dosya_turu_dagilimi "$home" 8 | awk '{printf "%s(%s) ", $2, $1}')"
            echo "     En buyuk 5 dosya:"
            en_buyuk_dosyalar "$home" 5 | awk -F'\t' '{printf "        %7s  %s\n", $1, $2}'
        done < "$veri"
        echo ""

        echo "5) ANLIK OTURUMLAR"
        echo "$ince"
        satir=$(anlik_oturumlar)
        if [[ -n "$satir" ]]; then echo "$satir" | sed 's/^/  /'; else echo "  Su an bagli kullanici yok."; fi
        echo "$cizgi"
    } > "$cikti"
}

# ------------------------------------------------------------------------------
# CSV RAPOR  (Excel / LibreOffice ile açılabilir; ayraç olarak ";" kullanılır,
#             çünkü Türkçe Excel varsayılan olarak ";" bekler)
# ------------------------------------------------------------------------------
rapor_csv() {
    local veri="$1" cikti="$2"
    {
        echo "Kullanici;UID;Durum;Sudo;Hesap;Aktif Oturum;Toplam Giris;Son Giris;Basarisiz Giris;Dosya;Dizin;Gizli Dosya;Son ${SON_GUN} Gun Degisen;Boyut (KB);Home;Kabuk;Gruplar"
        while IFS='|' read -r ad uid gruplar sudo hesap aktif giris epoch basarisiz durum \
                              dosya dizin gizli son kb okunur home kabuk; do
            echo "$ad;$uid;$durum;$sudo;$hesap;$aktif;$giris;$(tarih_yaz "$epoch");$basarisiz;$dosya;$dizin;$gizli;$son;$kb;$home;$kabuk;$gruplar"
        done < "$veri"
    } > "$cikti"
}
# ------------------------------------------------------------------------------
# HTML RAPOR  (tarayıcıda açılır, sunucu gerekmez)
# ------------------------------------------------------------------------------

# HTML'de özel anlamı olan karakterleri güvenli hale getirir (& < > ")
html_kacis() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

# Durum koduna göre renkli etiket (rozet) üretir
durum_rozeti() {
    case "$1" in
        AKTIF)     echo '<span class="rozet aktif">Aktif</span>' ;;
        NORMAL)    echo '<span class="rozet normal">Normal</span>' ;;
        PASIF)     echo '<span class="rozet pasif">Pasif</span>' ;;
        GIRIS_YOK) echo '<span class="rozet yok">Hiç giriş yok</span>' ;;
        *)         echo "$1" ;;
    esac
}

rapor_html() {
    local veri="$1" cikti="$2"
    local ad uid gruplar sudo hesap aktif giris epoch basarisiz durum
    local dosya dizin gizli son kb okunur home kabuk
    local en_fazla genislik uyarilar satir sayi tur

    sistem_bilgisi_al
    ozet_hesapla "$veri"
    uyarilar=$(uyarilari_uret "$veri")
    en_fazla=$OZ_ENCOK_SAYI
    (( en_fazla == 0 )) && en_fazla=1

    {
        cat <<EOF
<!DOCTYPE html>
<html lang="tr">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Kullanıcı Aktivite Raporu - $SB_MAKINE</title>
<style>
  :root { --ana:#1f4e79; --zemin:#f4f6f9; --kart:#fff; --cizgi:#dde3ea; --yazi:#1d2733; --soluk:#5b6878; }
  * { box-sizing:border-box; }
  body { margin:0; font-family:"Segoe UI",Ubuntu,Arial,sans-serif; background:var(--zemin); color:var(--yazi); }
  header { background:var(--ana); color:#fff; padding:28px 40px; }
  header h1 { margin:0 0 6px; font-size:26px; }
  header p { margin:2px 0; opacity:.85; font-size:14px; }
  main { max-width:1200px; margin:0 auto; padding:28px 40px 60px; }
  h2 { font-size:19px; color:var(--ana); border-bottom:2px solid var(--cizgi); padding-bottom:6px; margin-top:36px; }
  .kartlar { display:grid; grid-template-columns:repeat(auto-fit,minmax(170px,1fr)); gap:14px; }
  .kart { background:var(--kart); border:1px solid var(--cizgi); border-radius:10px; padding:16px; }
  .kart .deger { font-size:28px; font-weight:700; color:var(--ana); }
  .kart .etiket { font-size:13px; color:var(--soluk); margin-top:4px; }
  table { width:100%; border-collapse:collapse; background:var(--kart); border:1px solid var(--cizgi); border-radius:10px; overflow:hidden; font-size:14px; }
  th { background:#e9eef4; text-align:left; padding:10px; font-size:13px; color:var(--soluk); }
  td { padding:9px 10px; border-top:1px solid var(--cizgi); }
  td.sayi, th.sayi { text-align:right; font-variant-numeric:tabular-nums; }
  .rozet { padding:3px 10px; border-radius:12px; font-size:12px; font-weight:600; }
  .aktif { background:#d6f5df; color:#17692f; }
  .normal { background:#e3ebf5; color:#1f4e79; }
  .pasif { background:#ffe8c7; color:#8a4b00; }
  .yok { background:#fde0e0; color:#a12121; }
  .cubuk { background:#e9eef4; border-radius:4px; height:10px; min-width:120px; }
  .cubuk div { background:var(--ana); height:10px; border-radius:4px; }
  .uyari { background:#fff8e6; border-left:4px solid #e0a100; padding:10px 14px; margin:6px 0; border-radius:4px; }
  .tamam { background:#eaf7ee; border-left:4px solid #2e8b57; padding:10px 14px; border-radius:4px; }
  details { background:var(--kart); border:1px solid var(--cizgi); border-radius:10px; margin:10px 0; padding:12px 16px; }
  summary { cursor:pointer; font-weight:600; }
  .ikili { display:grid; grid-template-columns:1fr 1fr; gap:20px; margin-top:12px; }
  .ikili h4 { margin:6px 0; font-size:14px; color:var(--soluk); }
  .ikili table { font-size:13px; }
  pre { background:#1d2733; color:#e6edf3; padding:14px; border-radius:8px; overflow-x:auto; }
  footer { text-align:center; color:var(--soluk); font-size:12px; margin-top:40px; }
</style>
</head>
<body>
<header>
  <h1>Kullanıcı Aktivite Analiz Raporu</h1>
  <p><b>Makine:</b> $SB_MAKINE &nbsp;|&nbsp; <b>Sistem:</b> $SB_OS (Kernel $SB_KERNEL)</p>
  <p><b>Rapor tarihi:</b> $SB_TARIH &nbsp;|&nbsp; <b>Çalışma süresi:</b> $SB_CALISMA</p>
  <p><b>Ayarlar:</b> son $SON_GUN gün aktivite, $PASIF_GUN gün pasiflik sınırı</p>
</header>
<main>

<h2>Genel Özet</h2>
<div class="kartlar">
  <div class="kart"><div class="deger">$OZ_TOPLAM</div><div class="etiket">Analiz edilen kullanıcı</div></div>
  <div class="kart"><div class="deger">$OZ_AKTIF</div><div class="etiket">Şu an bağlı</div></div>
  <div class="kart"><div class="deger">$((OZ_PASIF + OZ_GIRISYOK))</div><div class="etiket">Pasif / hiç giriş yok</div></div>
  <div class="kart"><div class="deger">$OZ_BASARISIZ</div><div class="etiket">Başarısız giriş denemesi</div></div>
  <div class="kart"><div class="deger">$OZ_DOSYA</div><div class="etiket">Home dizinlerinde dosya</div></div>
  <div class="kart"><div class="deger">$OZ_BOYUT</div><div class="etiket">Toplam home boyutu</div></div>
</div>

<h2>Kullanıcı Tablosu</h2>
<table>
<tr><th>Kullanıcı</th><th class="sayi">UID</th><th>Durum</th><th>Sudo</th><th>Hesap</th>
<th class="sayi">Giriş</th><th class="sayi">Başarısız</th><th>Son giriş</th>
<th class="sayi">Dosya</th><th>Dosya oranı</th><th class="sayi">Son $SON_GUN gün</th><th class="sayi">Boyut</th></tr>
EOF
        while IFS='|' read -r ad uid gruplar sudo hesap aktif giris epoch basarisiz durum \
                              dosya dizin gizli son kb okunur home kabuk; do
            genislik=$(( dosya * 100 / en_fazla ))
            ad=$(html_kacis <<< "$ad")
            echo "<tr><td><b>$ad</b></td><td class=\"sayi\">$uid</td><td>$(durum_rozeti "$durum")</td>"
            echo "<td>$sudo</td><td>$hesap</td><td class=\"sayi\">$giris</td><td class=\"sayi\">$basarisiz</td>"
            echo "<td>$(tarih_yaz "$epoch")</td><td class=\"sayi\">$dosya</td>"
            echo "<td><div class=\"cubuk\"><div style=\"width:${genislik}%\"></div></div></td>"
            echo "<td class=\"sayi\">$son</td><td class=\"sayi\">$okunur</td></tr>"
        done < "$veri"
        echo "</table>"

        echo "<h2>Uyarılar</h2>"
        if [[ -n "$uyarilar" ]]; then
            echo "$uyarilar" | html_kacis | sed 's|.*|<div class="uyari">\&#9888; &</div>|'
        else
            echo '<div class="tamam">Dikkat gerektiren bir durum bulunamadı.</div>'
        fi

        echo "<h2>Kullanıcı Detayları</h2>"
        while IFS='|' read -r ad uid gruplar sudo hesap aktif giris epoch basarisiz durum \
                              dosya dizin gizli son kb okunur home kabuk; do
            echo "<details><summary>$(html_kacis <<< "$ad") &nbsp; $(durum_rozeti "$durum")</summary>"
            echo "<p><b>Home:</b> $(html_kacis <<< "$home") &nbsp;|&nbsp; <b>Kabuk:</b> $(html_kacis <<< "$kabuk") &nbsp;|&nbsp; <b>Gruplar:</b> $(html_kacis <<< "$gruplar")</p>"
            echo "<p><b>Dosya:</b> $dosya &nbsp;|&nbsp; <b>Dizin:</b> $dizin &nbsp;|&nbsp; <b>Gizli dosya:</b> $gizli &nbsp;|&nbsp; <b>Boyut:</b> $okunur</p>"
            echo '<div class="ikili"><div><h4>Dosya türleri</h4><table><tr><th>Uzantı</th><th class="sayi">Adet</th></tr>'
            while read -r sayi tur; do
                [[ -z "$sayi" ]] && continue
                echo "<tr><td>$(echo "$tur" | html_kacis)</td><td class=\"sayi\">$sayi</td></tr>"
            done < <(dosya_turu_dagilimi "$home" 8)
            echo '</table></div><div><h4>En büyük 5 dosya</h4><table><tr><th class="sayi">Boyut</th><th>Dosya</th></tr>'
            en_buyuk_dosyalar "$home" 5 | html_kacis |
                awk -F'\t' '{printf "<tr><td class=\"sayi\">%s</td><td>%s</td></tr>\n", $1, $2}'
            echo "</table></div></div></details>"
        done < "$veri"

        echo "<h2>Anlık Oturumlar</h2>"
        satir=$(anlik_oturumlar | html_kacis)
        echo "<pre>${satir:-Şu an bağlı kullanıcı yok.}</pre>"

        echo "<footer>Kullanıcı Aktivite Analiz Sistemi &middot; Bash ile oluşturuldu</footer>"
        echo "</main></body></html>"
    } > "$cikti"
}

# ------------------------------------------------------------------------------
# rapor_olustur FORMAT
# Veriyi bir kez toplar, istenen format(lar)da rapor dosyası üretir.
# Oluşan dosyaların yolları OLUSAN_RAPORLAR dizisine yazılır.
# ------------------------------------------------------------------------------
rapor_olustur() {
    local format="${1:-$VARSAYILAN_FORMAT}"
    local veri="$GECICI_DIZIN/veri.txt"
    local temel

    OLUSAN_RAPORLAR=()
    mkdir -p "$RAPOR_DIZIN"
    bilgi "Analiz başlatıldı (format: $format)"

    veri_topla "$veri" || return 1

    temel="$RAPOR_DIZIN/rapor_$(date +%Y-%m-%d_%H-%M-%S)"
    [[ -n "${HEDEF_KULLANICI:-}" ]] && temel="${temel}_${HEDEF_KULLANICI}"

    if [[ "$format" == "txt" || "$format" == "hepsi" ]]; then
        rapor_txt "$veri" "$temel.txt" && OLUSAN_RAPORLAR+=("$temel.txt")
    fi
    if [[ "$format" == "csv" || "$format" == "hepsi" ]]; then
        rapor_csv "$veri" "$temel.csv" && OLUSAN_RAPORLAR+=("$temel.csv")
    fi
    if [[ "$format" == "html" || "$format" == "hepsi" ]]; then
        rapor_html "$veri" "$temel.html" && OLUSAN_RAPORLAR+=("$temel.html")
    fi

    sahiplik_ayarla
    local f
    for f in "${OLUSAN_RAPORLAR[@]}"; do
        basari "Rapor oluşturuldu: $f"
    done
}
