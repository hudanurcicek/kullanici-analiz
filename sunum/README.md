# Canlı senaryo simülasyonu

Bu klasördeki `index.html`, projenin sunumunda kullanılan adım adım simülasyondur.
Yeni bir kullanıcının (zeynep) terminalde yaptıklarını, ardından programın whiptail
menüsündeki **10 seçeneğin hepsini** ve oluşan TXT, CSV ve HTML raporları sırayla gösterir.
Tek dosyadır; internet ya da kurulum gerektirmez.

## Nasıl açılır?

- Windows: dosyaya çift tıklayın (Chrome, Edge veya Firefox).
- Linux: `xdg-open sunum/index.html`

## Kullanım

| Tuş / düğme | İşlev |
|---|---|
| `→`, `Boşluk` veya **İleri →** | Sonraki adım (animasyon sürüyorsa bitirir) |
| `←` veya **←** | Önceki adım |
| Üstteki numaralar | O sahneye atlar |
| Fare tekerleği | Uzun ekranlarda (rapor, log) aşağı kaydırır |
| `F11` | Tam ekran |

## Sahneler

1. Yeni kullanıcı · 2. Yanlış şifre · 3. Giriş · 4. Dosyalar
5. Menü: 1 kullanıcılar, 2 oturum analizi, 3 home dizini, 4 tek kullanıcı detayı
6. Menü: 5 rapor oluştur (HTML rapor tarayıcıda, ardından TXT rapor)
7. Menü: 6 kaydedilmiş raporlar (CSV), 7 cron, 8 ayarlar, 9 log, 0 çıkış
8. Özet

## Not

Menü ekranları ve raporlar, projenin kendi fonksiyonları çalıştırılarak üretilmiştir;
yalnızca Linux komutlarının çıktıları (last, journalctl, loginctl ...) Ubuntu 26.04 sanal
makinemize benzeyen **örnek verilerdir**.
