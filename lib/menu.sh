#!/bin/bash
# ==============================================================================
# lib/menu.sh - Terminal menü arayüzü
# whiptail kuruluysa pencereli menü, değilse düz yazı menüsü kullanılır.
# ==============================================================================

# Hangi arayüz kullanılacak?
if komut_var whiptail; then ARAYUZ="whiptail"; else ARAYUZ="metin"; fi

# Pencere boyutlarını terminal boyutuna göre ayarlar
ekran_olc() {
    local satir sutun
    satir=$(tput lines 2>/dev/null || echo 24)
    sutun=$(tput cols 2>/dev/null || echo 80)
    YUKSEKLIK=$(( satir - 4 ));  (( YUKSEKLIK < 18 )) && YUKSEKLIK=18
    GENISLIK=$(( sutun - 6 ));   (( GENISLIK < 70 )) && GENISLIK=70
    (( GENISLIK > 130 )) && GENISLIK=130
}

# ------------------------------------------------------------------------------
# Arayüz yardımcıları: her biri whiptail ya da düz metin ile çalışır
# ------------------------------------------------------------------------------

# menu_sec BASLIK MESAJ etiket1 aciklama1 etiket2 aciklama2 ...
# Seçilen etiketi ekrana (stdout) yazar. İptal edilirse 1 döner.
menu_sec() {
    local baslik="$1" mesaj="$2"
    shift 2
    if [[ "$ARAYUZ" == "whiptail" ]]; then
        ekran_olc
        local liste=$(( $# / 2 ))
        (( liste > YUKSEKLIK - 9 )) && liste=$(( YUKSEKLIK - 9 ))
        # 3>&1 1>&2 2>&3 : whiptail seçimi stderr'e yazar, biz onu yakalamak
        # için stdout ile stderr'in yerini değiştiriyoruz.
        whiptail --title "$baslik" --menu "$mesaj" $(( liste + 9 )) 78 "$liste" "$@" 3>&1 1>&2 2>&3
    else
        echo "" >&2
        echo "===== $baslik =====" >&2
        echo "$mesaj" >&2
        while (( $# > 0 )); do
            printf "  %s) %s\n" "$1" "$2" >&2
            shift 2
        done
        local secim
        read -rp "Seçiminiz: " secim
        [[ -z "$secim" ]] && return 1
        echo "$secim"
    fi
}

# metin_goster BASLIK DOSYA  ->  bir dosyanın içeriğini kaydırılabilir pencerede gösterir
metin_goster() {
    if [[ "$ARAYUZ" == "whiptail" ]]; then
        ekran_olc
        whiptail --title "$1" --scrolltext --textbox "$2" "$YUKSEKLIK" "$GENISLIK"
    else
        echo ""
        cat "$2"
        echo ""
        read -rp "Devam etmek için Enter'a basın..." _
    fi
}

# mesaj_goster BASLIK MESAJ
mesaj_goster() {
    if [[ "$ARAYUZ" == "whiptail" ]]; then
        whiptail --title "$1" --msgbox "$2" 16 74
    else
        echo -e "\n[$1]\n$2\n"
        read -rp "Devam etmek için Enter'a basın..." _
    fi
}

# onay_al BASLIK SORU  ->  Evet ise 0, Hayır ise 1 döner
onay_al() {
    if [[ "$ARAYUZ" == "whiptail" ]]; then
        whiptail --title "$1" --yes-button "Evet" --no-button "Hayır" --yesno "$2" 14 74
    else
        local cevap
        read -rp "$2 (e/h): " cevap
        [[ "$cevap" =~ ^[eE]$ ]]
    fi
}

# giris_al BASLIK SORU VARSAYILAN  ->  girilen değeri yazar
giris_al() {
    if [[ "$ARAYUZ" == "whiptail" ]]; then
        whiptail --title "$1" --inputbox "$2" 10 70 "$3" 3>&1 1>&2 2>&3
    else
        local deger
        read -rp "$2 [$3]: " deger
        echo "${deger:-$3}"
    fi
}

# Uzun süren işlemlerde "lütfen bekleyin" kutusu
bekleme_goster() {
    if [[ "$ARAYUZ" == "whiptail" ]]; then
        TERM=ansi whiptail --title "Lütfen bekleyin" --infobox "$1" 8 60
    else
        echo "$1"
    fi
}
# ------------------------------------------------------------------------------
# Tek kullanıcı detaylı analiz
# ------------------------------------------------------------------------------
kullanici_detay_yazdir() {
    local ad="$1" home kabuk uid aktif giris basarisiz epoch durum istat
    local dosya dizin gizli son kb okunur

    IFS=: read -r _ _ uid _ _ home kabuk < <(getent passwd "$ad")
    aktif=$(aktif_oturum_sayisi "$ad")
    giris=$(toplam_giris_sayisi "$ad")
    basarisiz=$(basarisiz_giris_sayisi "$ad")
    epoch=$(son_giris_epoch "$ad")
    durum=$(kullanici_durumu "$aktif" "$epoch")
    istat=$(home_istatistik "$home" "$SON_GUN")
    IFS='|' read -r dosya dizin gizli son kb okunur <<< "$istat"

    echo "KULLANICI DETAYI: $ad"
    echo "=============================================================="
    echo "[TEMEL BILGILER]"
    printf "  %-22s : %s\n" "UID"            "$uid"
    printf "  %-22s : %s\n" "Gruplar"        "$(kullanici_gruplari "$ad")"
    printf "  %-22s : %s\n" "Sudo yetkisi"   "$(sudo_yetkili_mi "$ad")"
    printf "  %-22s : %s\n" "Hesap durumu"   "$(hesap_durumu "$ad")"
    printf "  %-22s : %s\n" "Kabuk"          "$kabuk"
    printf "  %-22s : %s\n" "Home dizini"    "$home"
    echo ""
    echo "[OTURUM BILGILERI]"
    printf "  %-22s : %s\n" "Durum"              "$durum"
    printf "  %-22s : %s\n" "Acik oturum"        "$aktif"
    printf "  %-22s : %s\n" "Toplam giris"       "$giris"
    printf "  %-22s : %s\n" "Basarisiz deneme"   "$basarisiz"
    if (( epoch > 0 )); then
        printf "  %-22s : %s (%s gun once)\n" "Son giris" "$(tarih_yaz "$epoch")" "$(gun_farki "$epoch")"
    else
        printf "  %-22s : %s\n" "Son giris" "Hic giris yapmamis"
    fi
    echo ""
    echo "  Son 5 giris:"
    giris_listesi | awk -v u="$ad" '$1 == u' | head -n 5 | sed 's/^/    /'
    echo ""
    echo "[HOME DIZINI]"
    printf "  %-22s : %s\n" "Dosya sayisi"              "$dosya"
    printf "  %-22s : %s\n" "Dizin sayisi"              "$dizin"
    printf "  %-22s : %s\n" "Gizli dosya"               "$gizli"
    printf "  %-22s : %s\n" "Son $SON_GUN gunde degisen" "$son"
    printf "  %-22s : %s\n" "Toplam boyut"              "$okunur"
    echo ""
    echo "  Dosya turleri:"
    dosya_turu_dagilimi "$home" 10 | awk '{printf "    %-14s %5s adet\n", $2, $1}'
    echo ""
    echo "  En buyuk 5 dosya:"
    en_buyuk_dosyalar "$home" 5 | awk -F'\t' '{printf "    %7s  %s\n", $1, $2}'
    echo ""
    echo "  Son degisen 5 dosya:"
    son_degisen_dosyalar "$home" 5 | awk -F'\t' '{printf "    %s  %s\n", $1, $2}'
}

# ------------------------------------------------------------------------------
# Menü seçeneklerinin işlemleri
# ------------------------------------------------------------------------------

# Bir fonksiyonun çıktısını geçici dosyaya alıp pencerede gösterir
ciktiyi_goster() {
    local baslik="$1"
    shift
    local gecici="$GECICI_DIZIN/ekran.txt"
    bekleme_goster "Analiz yapılıyor..."
    "$@" > "$gecici" 2>/dev/null
    metin_goster "$baslik" "$gecici"
}

menu_tek_kullanici() {
    local secenekler=() ad uid secim
    while IFS=: read -r ad uid _ <&3; do
        secenekler+=("$ad" "UID $uid")
    done 3< <(kullanicilari_getir)

    if (( ${#secenekler[@]} == 0 )); then
        mesaj_goster "Uyarı" "Listelenecek kullanıcı bulunamadı."
        return
    fi
    secim=$(menu_sec "Kullanıcı Seç" "Detaylı analiz edilecek kullanıcıyı seçin:" "${secenekler[@]}") || return
    if ! kullanici_var_mi "$secim"; then
        mesaj_goster "Hata" "'$secim' adlı kullanıcı bulunamadı."
        return
    fi
    ciktiyi_goster "Kullanıcı Detayı: $secim" kullanici_detay_yazdir "$secim"
}
# html_ac DOSYA  ->  HTML raporu tarayıcıda açar.
# Program sudo ile (root olarak) çalışıyor. Tarayıcıyı root olarak açmak
# yerine sudo'yu çalıştıran asıl kullanıcı adına (sudo -u) ve onun masaüstü
# bilgileriyle (HOME, DISPLAY, WAYLAND_DISPLAY ...) açıyoruz.
# xdg-open sudo altında dosyayı bazen metin düzenleyicide açtığı için
# önce doğrudan bir tarayıcı (firefox) aranır.
html_ac() {
    local dosya="$1" kullanici="${SUDO_USER:-}" uid ev aday tarayici=""
    [[ -z "$kullanici" || "$kullanici" == "root" ]] && return 1

    for aday in firefox /snap/bin/firefox x-www-browser sensible-browser xdg-open; do
        if komut_var "$aday"; then
            tarayici=$(command -v "$aday")
            break
        fi
    done
    [[ -z "$tarayici" ]] && return 1

    uid=$(id -u "$kullanici")
    ev=$(getent passwd "$kullanici" | cut -d: -f6)
    setsid sudo -u "$kullanici" env \
        HOME="$ev" \
        DISPLAY="${DISPLAY:-:0}" \
        WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}" \
        XDG_CURRENT_DESKTOP="${XDG_CURRENT_DESKTOP:-ubuntu:GNOME}" \
        XDG_RUNTIME_DIR="/run/user/$uid" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        "$tarayici" "$dosya" >/dev/null 2>&1 &
    log_yaz BILGI "HTML rapor tarayıcıda açıldı ($tarayici): $dosya"
}
# HTML raporu açmayı önerir; açılamazsa elle açma komutunu gösterir
html_acmayi_oner() {
    local dosya="$1"
    if onay_al "HTML Rapor" "$(basename "$dosya")\n\nBu rapor tarayıcıda (Firefox) açılsın mı?"; then
        html_ac "$dosya" || mesaj_goster "HTML Rapor" \
            "Tarayıcı otomatik açılamadı.\nTerminalde (sudo olmadan) şunu yazın:\n\nxdg-open raporlar/$(basename "$dosya")"
    fi
}

# csv_tablo DOSYA  ->  CSV dosyasının ilk 9 sütununu hizalı tablo olarak yazar.
# awk iki aşamada çalışır: önce her sütunun en uzun değerini bulur (w),
# sonra her hücreyi o genişlikte yazar. Böylece sütunlar alt alta hizalanır.
csv_tablo() {
    cut -d';' -f1-9 "$1" | awk -F';' '
        {
            for (i = 1; i <= NF; i++) {
                hucre[NR, i] = $i
                if (length($i) > w[i]) w[i] = length($i)
            }
            if (NF > n) n = NF
        }
        END {
            for (r = 1; r <= NR; r++) {
                for (i = 1; i <= n; i++) printf("%-" w[i] "s  ", hucre[r, i])
                print ""
            }
        }'
}

# csv_goster DOSYA  ->  CSV raporun önizlemesini pencerede gösterir
csv_goster() {
    local dosya="$1" gecici="$GECICI_DIZIN/csv_onizleme.txt"
    {
        echo "CSV RAPOR ONIZLEME: $(basename "$dosya")"
        echo "Dosyanin tamami Excel / LibreOffice ile acilabilir (ayrac: ';')."
        echo ""
        csv_tablo "$dosya"
    } > "$gecici"
    metin_goster "CSV Rapor" "$gecici"
}
menu_rapor_olustur() {
    local format liste="" f html=""
    format=$(menu_sec "Rapor Oluştur" "Rapor formatını seçin:" \
        "hepsi" "TXT + CSV + HTML" \
        "txt"   "Düz metin raporu" \
        "csv"   "Tablo (Excel / LibreOffice)" \
        "html"  "Web sayfası (tarayıcıda açılır)") || return

    case "$format" in txt|csv|html|hepsi) ;; *) mesaj_goster "Hata" "Geçersiz format: $format"; return ;; esac

    bekleme_goster "Rapor oluşturuluyor, lütfen bekleyin..."
    if ! rapor_olustur "$format"; then
        mesaj_goster "Hata" "Rapor oluşturulamadı. Ayrıntılar için log dosyasına bakın."
        return
    fi

    # Sadece dosya adlarını listele (tam yol pencereye sığmıyor)
    for f in "${OLUSAN_RAPORLAR[@]}"; do
        liste+="  $(basename "$f")\n"
        [[ "$f" == *.html ]] && html="$f"
    done
    mesaj_goster "Rapor Hazır" "Raporlar 'raporlar' klasörüne kaydedildi:\n\n$liste"

    [[ -n "$html" ]] && html_acmayi_oner "$html"

    if [[ "$format" == "txt" || "$format" == "hepsi" ]]; then
        metin_goster "TXT Rapor" "${OLUSAN_RAPORLAR[0]}"
    elif [[ "$format" == "csv" ]]; then
        csv_goster "${OLUSAN_RAPORLAR[0]}"
    fi
}

menu_raporlari_gor() {
    local secenekler=() dosya secim
    while IFS= read -r dosya; do
        secenekler+=("$(basename "$dosya")" "$(du -h "$dosya" | cut -f1)")
    done < <(ls -1t "$RAPOR_DIZIN"/rapor_* 2>/dev/null | head -n 20)

    if (( ${#secenekler[@]} == 0 )); then
        mesaj_goster "Raporlar" "Henüz kaydedilmiş rapor yok.\nÖnce 'Rapor oluştur' seçeneğini kullanın."
        return
    fi
    secim=$(menu_sec "Kaydedilmiş Raporlar" "Görüntülemek istediğiniz raporu seçin (en yeni üstte):" "${secenekler[@]}") || return
    dosya="$RAPOR_DIZIN/$secim"
    [[ -f "$dosya" ]] || { mesaj_goster "Hata" "Dosya bulunamadı: $secim"; return; }

    if [[ "$dosya" == *.html ]]; then
        html_acmayi_oner "$dosya"
    elif [[ "$dosya" == *.csv ]]; then
        csv_goster "$dosya"
    else
        metin_goster "$secim" "$dosya"
    fi
}

menu_cron() {
    local durum
    durum=$(cron_durumu)
    if [[ -f "$CRON_DOSYA" ]]; then
        if onay_al "Otomatik Rapor" "Durum: $durum\n\nOtomatik günlük rapor kaldırılsın mı?"; then
            cron_kaldir
            mesaj_goster "Otomatik Rapor" "Otomatik rapor kaldırıldı."
        fi
    else
        if onay_al "Otomatik Rapor" "Durum: $durum\n\nHer gün $(printf '%02d:%02d' "$CRON_SAAT" "$CRON_DAKIKA") saatinde otomatik rapor oluşturulsun mu?"; then
            cron_kur
            mesaj_goster "Otomatik Rapor" "Kuruldu. Cron dosyası:\n$CRON_DOSYA"
        fi
    fi
}

menu_ayarlar() {
    local secim deger
    secim=$(menu_sec "Ayarlar" "Değiştirmek istediğiniz ayarı seçin (sadece bu oturum için geçerlidir, kalıcı değişiklik için config.conf dosyasını düzenleyin):" \
        "1" "Son kaç günün dosya aktivitesi sayılsın  (şu an: $SON_GUN)" \
        "2" "Kaç gün giriş yapmayan pasif sayılsın    (şu an: $PASIF_GUN)" \
        "3" "Başarısız giriş uyarı eşiği              (şu an: $BASARISIZ_ESIK)") || return

    case "$secim" in
        1) deger=$(giris_al "Ayar" "Gün sayısı:" "$SON_GUN") || return
           sayi_mi "$deger" && SON_GUN=$deger || mesaj_goster "Hata" "Pozitif bir tam sayı girin." ;;
        2) deger=$(giris_al "Ayar" "Gün sayısı:" "$PASIF_GUN") || return
           sayi_mi "$deger" && PASIF_GUN=$deger || mesaj_goster "Hata" "Pozitif bir tam sayı girin." ;;
        3) deger=$(giris_al "Ayar" "Deneme sayısı:" "$BASARISIZ_ESIK") || return
           sayi_mi "$deger" && BASARISIZ_ESIK=$deger || mesaj_goster "Hata" "Pozitif bir tam sayı girin." ;;
    esac
}
# ------------------------------------------------------------------------------
# ANA MENÜ DÖNGÜSÜ
# ------------------------------------------------------------------------------
ana_menu() {
    local secim
    # Menü açıkken bilgi mesajları ekrana basılmasın (pencereyi bozmasın)
    [[ "$ARAYUZ" == "whiptail" ]] && { SESSIZ=1; tput smcup; }
    log_yaz BILGI "Menü açıldı (arayüz: $ARAYUZ)"

    while true; do
        secim=$(menu_sec "Kullanıcı Aktivite Analiz Sistemi" \
            "Makine: $(hostname)   |   Ok tuşları ile seçin, Enter ile onaylayın" \
            "1" "Kullanıcıları listele" \
            "2" "Oturum (giriş) analizi" \
            "3" "Home dizini analizi" \
            "4" "Tek kullanıcı detaylı analiz" \
            "5" "Rapor oluştur (TXT / CSV / HTML)" \
            "6" "Kaydedilmiş raporları görüntüle" \
            "7" "Otomatik günlük rapor (cron)" \
            "8" "Ayarlar" \
            "9" "Log kayıtlarını görüntüle" \
            "0" "Çıkış") || break

        case "$secim" in
            1) ciktiyi_goster "Kullanıcı Listesi"   kullanici_listesi_yazdir ;;
            2) ciktiyi_goster "Oturum Analizi"      oturum_analizi_yazdir ;;
            3) ciktiyi_goster "Home Dizini Analizi" dosya_analizi_yazdir ;;
            4) menu_tek_kullanici ;;
            5) menu_rapor_olustur ;;
            6) menu_raporlari_gor ;;
            7) menu_cron ;;
            8) menu_ayarlar ;;
            9) if [[ -f "$LOG_DOSYA" ]]; then
                   tail -n 200 "$LOG_DOSYA" > "$GECICI_DIZIN/log.txt"
                   metin_goster "Log Kayıtları (son 200 satır)" "$GECICI_DIZIN/log.txt"
               else
                   mesaj_goster "Log" "Henüz log kaydı yok."
               fi ;;
            0) break ;;
            *) mesaj_goster "Hata" "Geçersiz seçim: $secim" ;;
        esac
    done

    [[ "$ARAYUZ" == "whiptail" ]] && tput rmcup
    log_yaz BILGI "Menü kapatıldı"
    sahiplik_ayarla
    echo "Güle güle!"
}
