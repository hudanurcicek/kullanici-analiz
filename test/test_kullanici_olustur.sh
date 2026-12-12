#!/bin/bash
# ==========================================================
# Test Kullanıcısı Oluşturma Betiği
# Amaç: Analiz sistemini denemek için sahte kullanıcılar
#       ve bu kullanıcıların home dizinlerine dosyalar oluşturur.
# Kullanım: sudo ./test/test_kullanici_olustur.sh
# ==========================================================

# Root kontrolü: kullanıcı açmak için yönetici yetkisi gerekir
if [[ $EUID -ne 0 ]]; then
    echo "[HATA] Bu betik sudo ile çalıştırılmalıdır."
    exit 1
fi

# "kullanici_adi:dosya_sayisi" formatında dizi
KULLANICILAR=("ali:15" "ayse:40" "mehmet:3")
SIFRE="Test1234"

for kayit in "${KULLANICILAR[@]}"; do
    ad="${kayit%%:*}"      # ':' işaretinden öncesi -> kullanıcı adı
    sayi="${kayit##*:}"    # ':' işaretinden sonrası -> dosya sayısı

    # Kullanıcı zaten varsa yeniden oluşturma
    if id "$ad" &>/dev/null; then
        echo "[ATLANDI] $ad zaten mevcut."
    else
        useradd -m -s /bin/bash "$ad"     # -m: home dizini aç, -s: kabuk
        echo "$ad:$SIFRE" | chpasswd      # şifre ata
        echo "[OK] $ad kullanıcısı oluşturuldu."
    fi

    ev="/home/$ad"
    mkdir -p "$ev"/{belgeler,resimler,kodlar}

    # Farklı türlerde dosyalar üret
    for (( i=1; i<=sayi; i++ )); do
        echo "Deneme notu $i" > "$ev/belgeler/not_$i.txt"
        head -c 10240 /dev/urandom > "$ev/resimler/foto_$i.jpg"   # 10 KB rastgele veri
        if (( i % 3 == 0 )); then
            echo 'echo "merhaba"' > "$ev/kodlar/betik_$i.sh"
        fi
    done

    # Bazı dosyaları 30 gün önceye tarihle (son N gün analizini test etmek için)
    find "$ev/belgeler" -name 'not_1*.txt' -exec touch -d "30 days ago" {} +

    # Dosyaların sahibini kullanıcının kendisi yap
    chown -R "$ad:$ad" "$ev"

    echo "     -> $ev içinde $(find "$ev" -type f | wc -l) dosya var."
done

echo ""
echo "Test kullanıcıları hazır. Şifre (hepsi için): $SIFRE"
