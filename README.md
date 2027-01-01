<p align="center">
  <img src="store/icons/logo.png" alt="Kese logosu" width="112">
</p>

<h1 align="center">Kese</h1>

<p align="center">
  Harcama, gelir, abonelik ve bütçe takibi için çevrimdışı çalışan Android uygulaması.<br>
  Banka ekstreni telefonunda okur, harcamalarını enflasyona (TÜFE) göre karşılaştırır.
</p>

<p align="center">
  <a href="https://github.com/KeremKuyucu/kese/releases/latest">APK indir</a> ·
  <a href="#geliştirme">Geliştirme</a> ·
  <a href="LICENSE">GPL-3.0</a>
</p>

<p align="center">
  <img src="store/images/tr/1.png" alt="Ana sayfa: 30 günlük harcama grafiği ve aylık özet" width="24%">
  <img src="store/images/tr/2.png" alt="Ekstreden okunan harcamaların listesi" width="24%">
  <img src="store/images/tr/3.png" alt="Analiz: farkın ne kadarı fiyat artışından geliyor" width="24%">
  <img src="store/images/tr/5.png" alt="Abonelikler ve yaklaşan ödemeler" width="24%">
</p>

> **In English:** Kese is an offline-first personal finance app for Android, built with Flutter. It tracks expenses, incomes, subscriptions, budgets and accounts, reads Turkish bank statements on the device, and adjusts spending for inflation. The app itself is only in Turkish.

## Özellikler

- **Ekstre okuma:** İş Bankası, Enpara ve Papara hesap hareketlerini PDF ya da Excel'den okur, kategorilere ayırır ve daha önce kaydettiklerini işaretler. Yalnızca onayladıkların kaydedilir.
- **Nominal ve reel (TÜFE) görünüm:** Geçmiş harcamaları bugünün parasıyla gösterir; iki dönem arasındaki farkın ne kadarının fiyat artışından geldiğini ayırır.
- **Abonelikler:** Aylık sabit maliyeti hesaplar, yaklaşan yenilemeleri gösterir ve ödeme gününden önce hatırlatır. Ekstredeki ödemeleri aboneliklerle eşleştirir.
- **Bütçeler:** Haftalık, aylık, yıllık ya da özel dönemli gider limiti veya tasarruf hedefi.
- **Hesaplar ve birikim:** Banka, birikim ve yatırım hesapları, hesaplar arası aktarmalar, TEFAS fiyatlarıyla güncellenen fonlar ve altın fonları.
- **Gelirler ve iadeler:** Her ay tekrarlanan gelirler; iade ve cashback'lerin ait olduğu harcamadan düşülmesi.
- **Çevrimdışı kullanım:** Kayıtlar telefondaki SQLite veritabanında durur, bağlantı gelince hesabınla eşitlenir.
- **Görünüm:** Açık ve koyu tema, Material You renkleri, düzenlenebilir ana sayfa.

## Verilerin nereye gidiyor?

Uygulamayı kullanmak için Google hesabıyla giriş yapmak gerekir.

| Ne | Nereye |
| :-- | :-- |
| Ekstre dosyası | Hiçbir yere. Telefonda okunur. |
| Kayıtların (harcama, gelir, abonelik, bütçe, hesap) | Supabase. Satır düzeyinde güvenlik (RLS) ile her kullanıcı yalnızca kendi kayıtlarına erişir. |
| İşyeri ve servis adları | Logo bulmak için Brandfetch'e, gerekirse site adresi Google'ın favicon servisine. |
| Fon kodları | Fiyat almak için TEFAS'a. |
| Sansürlü ekstre örneği | Yalnızca bankan desteklenmiyorsa ve önizleyip kendin gönderirsen Supabase'e. |
| Uygulamanın açıldığı ve oluşan hatalar (sürüm, platform, hesap kimliği ya da giriş yapmadıysan rastgele bir cihaz kimliği, hatanın türü ve koddaki yeri) | Geliştiricinin sunucusu kuyucu.dev'e. Sunucu IP adresini ve ondan çıkan yaklaşık konumu da kaydeder; kayıtlar en fazla 90 gün saklanır. Finansal bilgi içermez, menüdeki Gizlilik bölümünden kapatabilirsin. |

Hesaplarda IBAN'ın tamamı değil, son dört hanesi saklanır.

## Kurulum

[Son sürümden](https://github.com/KeremKuyucu/kese/releases/latest) telefonuna uygun APK'yı indir. Güncel telefonların çoğu için doğru dosya `app-arm64-v8a-release.apk`.

## Geliştirme

Gerekenler: [Flutter](https://docs.flutter.dev/get-started/install) 3.50.3 (CI'ın kullandığı sürüm), Java 17 ve Android SDK.

```bash
git clone https://github.com/KeremKuyucu/kese.git
cd kese
flutter pub get
flutter run
```

Değişiklik göndermeden önce:

```bash
flutter analyze
flutter test
```

Drift tablolarını değiştirdiysen kodu yeniden üret:

```bash
dart run build_runner build
```

`android/key.properties` yoksa release derlemesi imzasız çıkar; geliştirirken `flutter run` yeterlidir.

### Kendi sunucunla çalıştırma

Depodaki ayarlar Kese'nin kendi Supabase projesine bağlanır. Kendi projeni kullanmak için şu dosyalardaki `defaultValue` değerlerini değiştir:

| Dosya | Değiştirilecek değerler |
| :-- | :-- |
| `lib/config/supabase_config.dart` | `url` ve `publishableKey` |
| `lib/config/brand_logo_config.dart` | `brandfetchClientId` (logolar için) |

`publishableKey` alanına yalnızca herkese açık (`sb_publishable_...`) anahtarı yaz; `sb_secret_...` ya da `service_role` anahtarını uygulamaya asla koyma.

Supabase'de Google ile girişi aç ve `dev.kuyucu.kese://login-callback` adresini yönlendirme adreslerine ekle.

Veritabanını kurmak için yeni bir Supabase projesinde önce `supabase/migrations/` içindeki dosyaları ad sırasıyla, sonra `supabase/seed.sql` dosyasını çalıştır. Bunu SQL Editor'de ya da `psql` ile yapabilirsin:

```bash
for f in supabase/migrations/*.sql supabase/seed.sql; do
  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -1 -f "$f" || break
done
```

`seed.sql` reel görünümün kullandığı aylık TÜFE endeksini ekler. Yeni aylar açıklandıkça `cpi_indices` tablosuna elle eklenmelidir.

### Klasörler

```text
lib/
  core/       tema, yönlendirme, biçimlendirme ve ortak bileşenler
  domain/     modeller ve repository arayüzleri
  data/       yerel veritabanı (Drift), Supabase ve eşitleme
  features/   ekranlar ve iş kuralları (her özellik kendi klasöründe)
supabase/     veritabanı migration'ları ve TÜFE verisi
store/        Play Store metinleri, görselleri ve logolar
tool/store/   mağaza görsellerini üreten araç
```

Durum yönetimi Riverpod, yönlendirme go_router ile yapılır.

### Sürüm ve mağaza

- `v1.2.3` biçiminde bir etiket göndermek **Kese Release** iş akışını başlatır: analiz, test, imzalı APK/AAB, GitHub sürümü ve Play Store. Etiket `pubspec.yaml` içindeki sürümle aynı olmalıdır.
- `python tool/store/build_images.py`, uygulamanın gerçek ekranlarından mağaza görsellerini üretir. Cihaz gerekmez; Flutter, Pillow ve Chrome ya da Edge gerekir. Başlıklar `tool/store/captions.json` içinde, örnek kayıtlar uydurmadır. Tasarım değişince görselleri yeniden üret ve sonucu gözden geçir.
- **Kese – Update Store Listing** iş akışı `store/store_listing.txt` ve `store/images/` içeriğini Google Play'e gönderir. Yalnızca değişenler gider; önce `preview` ile farklara bak.

## Katkı

Hata bildirimleri ve öneriler için [issue aç](https://github.com/KeremKuyucu/kese/issues). Bankanın ekstresi okunmuyorsa uygulamadaki **Örnek Ekstre Gönder** seçeneğini kullan; gerçek ekstreni issue'ya ekleme.

## Lisans

Copyright (C) 2026 Kerem Kuyucu

Kese, [GNU General Public License v3.0](LICENSE) ile lisanslanmıştır. Kullanabilir, değiştirebilir ve dağıtabilirsin; dağıttığın değiştirilmiş sürümler de aynı lisansla ve kaynak koduyla paylaşılmalıdır. Banka ve marka adları sahiplerine aittir.
