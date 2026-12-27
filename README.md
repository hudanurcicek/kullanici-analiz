# Kullanıcı Aktivite Analiz Sistemi

Linux kullanıcılarını, oturum (giriş) bilgilerini ve home dizinlerindeki dosya
sayılarını analiz ederek TXT, CSV ve HTML rapor oluşturan Bash projesi.


## Özellikler
- **Kullanıcı analizi:** gerçek kullanıcılar (UID ≥ UID_MIN), gruplar, sudo yetkisi, hesap durumu
- **Oturum analizi:** anlık oturumlar, toplam giriş sayısı, son giriş zamanı,
  başarısız giriş denemeleri, pasif hesap tespiti
- **Home dizini analizi:** dosya / dizin / gizli dosya sayısı, son N günde
  değişen dosyalar, disk kullanımı, dosya türü dağılımı, en büyük dosyalar
- **Raporlama:** TXT, CSV (Excel) ve HTML (tarayıcı) formatları
- **Arayüz:** `whiptail` pencereli menü (yoksa düz yazı menüsü) ve `getopts` parametreleri
- **Otomasyon:** cron ile her gün otomatik rapor
- **Log:** tüm işlemler `loglar/analiz.log` dosyasına yazılır

## Klasör Yapısı
```
kullanici-analiz/
├── analiz.sh              # Ana program (parametreler + menü başlatma)
├── config.conf            # Ayarlar
├── lib/
│   ├── ortak.sh           # Renkler, log, root kontrolü, yardımcılar
│   ├── kullanicilar.sh    # Kullanıcı bilgileri
│   ├── oturum.sh          # Giriş / oturum bilgileri
│   ├── dosya.sh           # Home dizini analizi
│   ├── rapor.sh           # Veri toplama + TXT/CSV/HTML rapor
│   ├── zamanlama.sh       # Cron (otomatik rapor)
│   └── menu.sh            # whiptail menü arayüzü
├── raporlar/              # Üretilen raporlar
├── loglar/                # Log dosyası
└── test/
    ├── test_kullanici_olustur.sh
    └── test_temizle.sh
```

## Kurulum
```bash
sudo apt install -y whiptail tree openssh-server wtmpdb libpam-wtmpdb lastlog2 libpam-lastlog2
chmod +x analiz.sh test/*.sh
sudo ./test/test_kullanici_olustur.sh   # (isteğe bağlı) test kullanıcıları
sudo ./test/test_temizle.sh             # (isteğe bağlı) test kullanıcılarını sil
bash test/test_fonksiyonlar.sh          # (isteğe bağlı) fonksiyon testleri, sudo gerekmez
```

## Kullanım
```bash
sudo ./analiz.sh                     # menü arayüzü
sudo ./analiz.sh -a                  # tüm formatlarda rapor
sudo ./analiz.sh -a -f html -d 14    # son 14 gün aktiviteyle HTML rapor
sudo ./analiz.sh -a -u ali -f txt    # tek kullanıcı raporu
sudo ./analiz.sh -z kur              # otomatik günlük rapor kur
./analiz.sh -h                       # yardım
```

## Kullanılan Veri Kaynakları
| Bilgi | Komut / Dosya |
|---|---|
| Kullanıcılar | `getent passwd`, `/etc/login.defs` |
| Gruplar, sudo | `id -nG` |
| Hesap durumu | `passwd -S` |
| Anlık oturumlar | `loginctl list-sessions` (systemd yoksa `who`) |
| Geçmiş girişler | `last` (wtmpdb), `lastlog2` / `lastlog` |
| Başarısız girişler | `journalctl` (SSH "Failed password"; konsol, `su` ve giriş ekranı için PAM "authentication failure" kayıtları) |
| Dosya istatistikleri | `find`, `du`, `sort`, `uniq`, `numfmt` |

## Ubuntu 26.04 Uyumluluğu
Ubuntu 26.04'te bazı klasik giriş kayıt komutları değişti. Program bu farkları şöyle karşılar:

| Bilgi | Eski yöntem | Ubuntu 26.04'te durum | Programın kullandığı |
|---|---|---|---|
| Anlık oturumlar | `who` | `who` her zaman gerçek oturumları göstermiyor | `loginctl list-sessions` (yalnızca `user` sınıfı), yoksa `who` |
| Geçmiş girişler | `last` (`/var/log/wtmp`) | `last` artık wtmpdb veritabanını okuyor | `last -w`, desteklenmiyorsa `last` |
| Son giriş zamanı | `lastlog` | `lastlog` yok, yerine `lastlog2` | `lastlog2` → `lastlog` → `last -F` → `last` |
| Başarısız girişler | `lastb` (`/var/log/btmp`) | `lastb` ve btmp dosyası yok | `journalctl` (SSH, konsol, `su`, giriş ekranı) |

Komut çıktıları `LC_ALL=C` ile okunur; böylece Türkçe dil ayarında da tarih ve sütun başlıkları doğru ayrıştırılır.

Proje Ekibi: 
Hüda Nur Çiçek,
Fidan Imamaliyeva,
Oğuzhan Dündar
