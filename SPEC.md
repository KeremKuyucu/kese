# Görev: Kişisel Finans & Abonelik Takip Uygulaması (Flutter — Sadece Frontend + Mock Katmanı)

`docs/references/` klasöründeki ekran görüntülerindeki tasarım dilini referans alarak, bir sonraki aşamada Drift (SQLite) + Supabase offline-first mimarisine tek satır UI değiştirmeden bağlanabilecek şekilde temiz, modüler bir Flutter (Material 3) frontend uygulaması geliştir.

## 1. Kapsam ve Kesin Sınırlar
- **YAPILACAKLAR:** Tam çalışan Material 3 arayüz, navigasyon, tema, veri modelleri, soyut repository arayüzleri, mock repository implementasyonları, form doğrulamaları, Nominal/Reel (TÜFE) dönüşüm mantığı ve widget testleri.
- **YAPILMAYACAKLAR:** Gerçek Supabase bağlantısı, Drift/SQLite kurulumu, gerçek senkronizasyon kodu veya kimlik doğrulama yazma. Bunlar bir sonraki aşamada eklenecek.
- **YASAKLAR:**
  - Widget'ların içine sabit (hardcoded) veri gömmek kesinlikle yasak. Tüm veriler Repository katmanından `Stream` veya `Future` ile okunacak.
  - `flutter analyze` uyarılarını susturmak için `// ignore:` veya `// ignore_for_file:` kullanma.
  - Boş `TODO` veya çalışmayan buton bırakma (tüm ekleme/düzenleme/silme aksiyonları in-memory mock repository üzerinden anlık çalışmalı ve UI'ı güncellemeli).

## 2. Teknoloji ve Mimari Standartları
- **State Management:** `flutter_riverpod` (`StreamProvider`, `Notifier` / `AsyncNotifier`). `setState` sadece izole lokal UI durumlarında kullanılabilir.
- **Navigasyon:** `go_router` (`StatefulShellRoute` ile 4 sekmeli kalıcı alt menü).
- **Klasör Yapısı (Feature-First):**
  - `lib/core/theme/` (Material 3 koyu/AMOLED ve açık tema, dinamik renk desteği)
  - `lib/core/utils/` (`Intl` ile tek standart `tr_TR` para birimi `₺1.250,50` ve tarih formatlayıcıları; TÜFE/CPI bazlı Reel tutar hesaplayıcısı)
  - `lib/domain/models/` (Immutable Dart sınıfları: `Expense`, `Subscription`, `CpiIndex`, `Budget`)
  - `lib/domain/repositories/` (Soyut arayüzler: `ExpenseRepository`, `SubscriptionRepository`, `CpiRepository`, `BudgetRepository`)
  - `lib/data/mock/` (Reaktif `StreamController.broadcast` veya `BehaviorSubject` tabanlı in-memory CRUD mock repository'ler)
  - `lib/features/home/`
  - `lib/features/transactions/`
  - `lib/features/subscriptions/`
  - `lib/features/budgets/`

## 3. Veri Sözleşmesi (Mevcut Supabase Şemasıyla Birebir Uyumlu)
Dart domain modellerini aşağıdaki mevcut PostgreSQL tablolarındaki kolon isimleri ve tipleriyle birebir eşleştir. Ek olarak tüm ana modellere offline-first sync hazırlığı için `DateTime? deletedAt` ve `bool isSynced` (varsayılan `false`) alanlarını ekle (UI yalnızca `deletedAt == null` kayıtları göstermeli):

```sql
-- 1. Harcamalar (expenses)
CREATE TABLE public.expenses (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    date date NOT NULL,
    description text NOT NULL,
    amount numeric(12,2) NOT NULL,
    currency varchar(3) DEFAULT 'TRY',
    category text NOT NULL,
    installment text,                -- Örn: "2/6" veya null
    created_at timestamptz DEFAULT now()
    -- Sync için sonraki aşamada eklenecekler: updated_at timestamptz, deleted_at timestamptz
);

-- 2. Abonelikler (subscriptions)
CREATE TABLE public.subscriptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    name text NOT NULL,
    category text DEFAULT 'other' NOT NULL,
    price numeric(10,2) DEFAULT 0.00 NOT NULL,
    currency text DEFAULT 'TRY' NOT NULL,
    billing_cycle text DEFAULT 'monthly' NOT NULL, -- 'monthly', 'yearly', 'weekly'
    renewal_date date NOT NULL,
    status text DEFAULT 'active' NOT NULL,         -- 'active', 'paused', 'cancelled'
    payment_method text,
    auto_renew boolean DEFAULT true NOT NULL,
    url text,
    notes text,
    created_at timestamptz DEFAULT now() NOT NULL,
    updated_at timestamptz DEFAULT now() NOT NULL
    -- Sync için sonraki aşamada eklenecek: deleted_at timestamptz
);

-- 3. TÜFE Endeksleri (cpi_indices — Nominal / Reel harcama dönüşümü için)
CREATE TABLE public.cpi_indices (
    period varchar(7) NOT NULL PRIMARY KEY, -- 'YYYY-MM' formatında (örn: '2026-12')
    index_value numeric(8,2) NOT NULL
);
```

- `Budget` modeli henüz veritabanında yok; `docs/references/cashew_budget_add.png` referansına uygun şekilde (`id`, `name`, `limitAmount`, `periodMonths`, `startDate`, `colorHex`, `includedCategories`, `excludedCategories`, `isSavings`, `createdAt`, `updatedAt`, `deletedAt`, `isSynced`) tasarla.

## 4. Görsel Referans Eşleştirmesi (`docs/references/`)
Arayüzü geliştirirken aşağıdaki referans dosyalarını incele:
- `docs/references/cashew_home.png`: Ana sayfa düzeni, büyük başlık tipografisi, çizgi grafiği, Masraf/Gelir ikili kartı, Net Değer kartı, alt navigasyon barı ve sağ alt FAB.
- `docs/references/cashew_home_edit.png`: Ana sayfa bloklarını açıp kapatma ve sürükleyerek yeniden sıralama ekranı.
- `docs/references/cashew_transactions.png`: İşlemler ekranı üst yatay ay sekmeleri (`Kasım | Aralık | Ocak 2027`) ve boş durum (empty state) tasarımı.
- `docs/references/cashew_budgets.png`: Bütçeler ana ekranı ve yeni bütçe ekleme kartı.
- `docs/references/cashew_budget_add.png`: Bütçe ekleme formu (`Gider Bütçesi` / `Tasarruf Bütçesi` segmented button, büyük tutar girişi, renk seçici, kategori dahil etme / hariç tutma ızgarası).
- `docs/references/web_subscriptions.png`: Abonelikler ekranındaki 2x2 özet grid (`Aylık Sabit Maliyet`, `7 Gün İçinde`, `30 Gün İçinde`, `Aktif Servisler`), abonelik kartı alanları ve kalan gün rozetleri (`1 gün kaldı!`, `30 gün kaldı`, `İptal Edildi`).
- `docs/references/web_expenses.png`: Harcama özet kartları (`Toplam Harcama`, `En Çok Harcanan Kategori`), kategori filtresi ve `Nominal` / `Reel (TÜFE)` geçiş mantığı. (Not: Ekstre yükleme/AI ayrıştırma web panelinde kalacak; mobil uygulamada yer almayacak.)

## 5. Ekranlar ve İş Kuralları
1. **Alt Navigasyon + FAB:**
   - 4 sekme: `Ana Sayfa`, `İşlemler`, `Abonelikler`, `Bütçeler`.
   - Sağ altta her ekrandan erişilebilen `+` (FloatingActionButton) ile hızlı Harcama veya Abonelik ekleme bottom sheet'i.
2. **Ana Sayfa (Modüler):**
   - Aylık harcama çizgi grafiği (`fl_chart`), toplam harcama ve en çok harcanan kategori özeti.
   - Yaklaşan abonelikler (7 gün içinde yenilenecekler) özet bloğu.
   - Sağ üstteki düzenleme ikonuyla ana sayfa bloklarını açıp kapatma ve sürükleyerek sıralama ekranı.
3. **İşlemler (`expenses`) Ekranı:**
   - Üstte yatay kaydırılabilir ay sekmeleri (`Kasım | Aralık | Ocak 2027`).
   - Arama çubuğu, kategori filtresi, tarih/tutar sıralama ve **`Nominal` / `Reel (TÜFE)`** geçiş çipi (`cpi_indices` üzerinden güncel aya endeksli hesaplama; yatay scroll ile mobilde taşma olmamalı).
   - Günlere göre gruplanmış harcama listesi; varsa taksit (`installment`) rozeti. Boş dönemlerde temiz empty-state.
4. **Abonelikler (`subscriptions`) Ekranı:**
   - Üstte 2x2 özet grid: `Aylık Sabit Maliyet` (yuvarlama hatası olmadan ham değerden hesaplanan yıllık tahminle), `7 Gün İçinde`, `30 Gün İçinde`, `Aktif Servisler`.
   - Durum, kategori ve sıralama filtreleri (yatay scroll, sağdan kesilme olmamalı).
   - Abonelik kartları: servis ikonu, kategori, tutar/periyot, yenileme tarihi, ödeme yöntemi (`payment_method`) ve kalan gün rozeti.
   - **İş kuralı:** `status == 'cancelled'` olan kartlarda "Ödendi" butonu yerine "Yeniden Aktifleştir" aksiyonu göster; "Ödendi" aksiyonu `renewal_date`'i `billing_cycle` kadar ileri atsın.
5. **Bütçeler & Ekleme Formları:**
   - `Gider Bütçesi` / `Tasarruf Bütçesi` segmented button, büyük tutar girişi, renk seçici ve kategori dahil etme/hariç tutma ızgarası.
   - Tüm formlarda klavye açıldığında taşma (`RenderFlex overflow`) olmaması için `SingleChildScrollView` + `viewInsets.bottom` padding kullan.
   - Tüm uygulamada tek tip `tr_TR` sayı ve para formatı (`₺1.250,50`) kullan; yazım hatası veya bozuk çoğul (`0 işlemler` vb.) bırakma.

## 6. Çalışma Sırası ve Doğrulama Kapısı (Zorunlu)
Her aşamayı tek tek tamamla. Bir aşama bitmeden diğerine geçme:
1. Proje iskeleti, bağımlılıklar (`pubspec.yaml`), tema, `tr_TR` formatlayıcılar ve `CpiCalculator`.
2. Domain modelleri (SQL şemasıyla birebir uyumlu), soyut repository'ler ve gerçekçi Türkçe mock veriler.
3. `go_router` navigasyon kabuğu ve alt menü.
4. Ekranların sırayla inşası (Ana Sayfa → İşlemler → Abonelikler → Bütçeler → Ekleme/Düzenleme Sheet'leri).
5. **Her aşama sonunda çalıştırılacak zorunlu komutlar:**
   - `flutter analyze` → **0 hata, 0 uyarı** olmalı.
   - `flutter test` → Her ana ekranın (Ana Sayfa, İşlemler, Abonelikler, Bütçeler) çökmeden ve `RenderFlex overflow` vermeden render edildiğini, mock repository'ye yeni kayıt eklendiğinde listenin güncellendiğini ve Nominal/Reel dönüşümünün doğru çalıştığını doğrulayan testler yaz ve hepsini geçir.

Tüm testler ve `flutter analyze` temiz geçmeden işi bitmiş sayma.
