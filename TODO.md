# Yapılacaklar

27.12.2026 taramasında bulunan ve henüz düzeltilmeyen hatalar, önem sırasıyla.
İlk beşi v1.8.1'de düzeltildi.

Her maddenin sonunda nasıl doğrulandığı yazıyor:
**test** = testle görüldü, **kod** = yalnızca kod okunarak görüldü,
**doğrulanmadı** = Gemini'nin iddiası, önce sınanmalı.

## Önemli

### Hesap bakiyesi (`lib/features/accounts/account_balances.dart`)

- [x] İleri tarihli harcama bugünkü
 bakiyeden hemen düşüyor. Bakiye 10.000 iken
      1 Haziran 2027 tarihli 4.000 TL girilince 6.000 görünüyor.
      `_isNewer` bugünün tarihine bakmıyor. (test)
- [x] Aynı ekstre yeniden
 yüklenince o gün elle girilen harcama bakiyeden
      siliniyor (540 yerine 640). `planAccountUpdates` `balanceSetAt` değerini
      her seferinde şimdiye çekiyor. (test)
- [x] Aynı bankadaki ikinci
 hesabın ekstresi yatırım bakiyesini bozuyor (6.800
      yerine 6.000). Yatırım hesabı tek bir tarih tuttuğu için ikinci ekstrenin
      eski hareketleri atlanıyor. (test)
- [x] Ekstredeki yatırım giriş ve çıkışları birbirini götürürse elle girilen
      aktarma fazladan kalıyor (5.000 yerine 6.000). `added.abs() < 0.005`
      kontrolü "hareket yok" sanıyor. (test)
- [x] Bakiye gününde sayılmış
 bir hareket, aynı gün elle girilen eş tutarlı
      aktarmayı yutuyor (7.000 yerine 6.000). (test)

### Ana ekrandaki aylık yük (`lib/features/home/home_providers.dart`)

- [x] Yıllık abonelik ödendiği ay tam, diğer 11 ay 1/12 olarak sayılıyor:
      1.200 TL'lik abonelik yılda 2.300 TL ediyor. Önce karar: ayda 1/12 mi,
      yalnızca ödendiği ay mı gösterilecek? (test)
- [x] Haftalık abonelikte
 ilk ödemeden sonra ayın kalan haftaları sıfırlanıyor. (test)

### Eşitleme ve tarih

- [x] Başka cihazda silinen
 kayıt, çevrimdışı yapılmış eski bir düzenlemeyle geri
      geliyor. `SyncChannel.push` sunucudaki kaydın daha yeni olup olmadığına
      bakmıyor. (test)
- [x] Durdurulan aylık gelir
, çevrimdışı kalmış ikinci cihazdan yeniden
      başlayabiliyor (`recurring_incomes.dart`). (kod)
- [x] Telefon batıdaki
 bir saat dilimine geçince bütün tarihler bir gün geri
      kayıyor. Tarihler yerel gece yarısı olarak saklanıyor; drift
      repository'lerindeki `_toDomain`. (test)

### Ekstre okuma (`lib/features/transactions/statement_reader/`)

- [x] `pdf_sheet.dart`: sayfa altındaki ya da ikinci sayfanın üstündeki bir tarih
      yüzünden PDF'in tamamı reddediliyor. (yapay örnekle test)
- [x] `pdf_sheet.dart`: tutar `−` (U+2212) ile yazılmışsa gider, gelir olarak
      okunuyor. (yapay örnekle test)
- [x] `statement_sample.dart`:
 sansürlü örnekte tireli numaralar tarih sanılıyor.
      "48-92-25-0012" → "48-92-25-0000", ilk altı hane açık gidiyor. Gün ve ay
      aralığı da kontrol edilmeli. (test)

### Formlar

- [ ] `subscription_link_sheet.dart`: eşleştirme sürerken pencere kapatılırsa
      abonelikler ekranı da kapanıyor. `navigator.pop()` öncesinde `mounted`
      kontrolü yok. (test)
- [ ] Harcama, abonelik, bütçe ve hesap formlarında kayıt hatası yakalanmıyor,
      form "kaydediliyor" hâlinde kilitleniyor. Gelir ve aktarma formları doğru
      yapıyor, örnek alınabilir. (kod)
- [ ] Harcama ve abonelik formunda her harfte logo aranıyor: yarım yazılan metin
      Brandfetch'e gidiyor ve veritabanına yazılıyor. Yazma bitince aranmalı. (kod)

## Küçük

- [ ] `AppFormatters.parseAmount`: "15.5,0" → 155, "12.50,00" → 1.250 oluyor.
      Geçersiz sayılmalı. (test)
- [ ] `duplicate_finder.dart`: "FIRIN" ile "Fırın" aynı sayılmıyor, yanlış satır
      "Mevcut olabilir" görünüyor. `MerchantNormalizer.foldTurkish` kullanılmalı. (test)
- [ ] `duplicate_finder.dart`: aynı gün aynı tutarlı aktarma, gerçek bir harcamayı
      "Mevcut olabilir" yapıyor. (test)
- [ ] `duplicate_finder.dart`: başka bankadan aynı gün yapılmış aynı tutarlı harcama
      da "Mevcut olabilir" oluyor; hesaba bakılmıyor. (kod)
- [ ] "Ödendi"ye çift dokunmak, kart yerinde kalıyorsa (ör. tek abonelik) iki ay
      ilerletiyor. (test)
- [ ] `refund_matcher.dart`: eşit puanlı iki aday varsa iade ilkine bağlanıyor;
      belgesinde yazdığı gibi boşta kalmalı. (test)
- [ ] `statement_parser.dart`: Borç/Alacak sütununda okunamayan tutar 0 sayılıp satır
      atlanıyor. (test)
- [ ] `statement_parser.dart`: yalnızca tek günün işlemlerini içeren, yeniden eskiye
      sıralı ekstrede kapanış bakiyesi yanlış satırdan alınabiliyor. (test)
- [ ] Reel (TÜFE) modunda başka aya düşen iade, listede "iade edildi", kategori
      dökümünde "cashback ile ₺25" görünüyor (`transactions_providers.dart`). (test)
- [ ] `AppFormatters.wholeCurrency(-0.4)` "-₺0" yazıyor. (test)
- [ ] Abonelik eşleştirmesi yavaş: 1.000 harcama × 12 abonelik bu bilgisayarda
      yaklaşık 2 sn (debug). Harcama her değiştiğinde baştan hesaplanıyor;
      telefonda ölçülmeli, normalize sonuçları saklanabilir. (test)
- [ ] Uygulama haftalarca bellekte kalırsa bildirimler tükenebiliyor:
      `notificationCoordinatorProvider` `nowProvider` değişimini dinlemiyor. (kod)
- [ ] Bütçe düzenlerken "Mevcut dönem" önizlemesi ilk dönemi gösteriyor
      (`budget_form_sheet.dart`). (kod)
- [ ] Yaz/kış saati uygulanan ülkelerde "Son 30 Gün" grafiği saat değişiminden önceki
      günleri 0 sayabiliyor (`home_providers.dart`, `today.subtract`). (kod)

## Önce sınanacak

- [ ] Bozuk `.xls`/`.xlsx` dosyası uygulamayı dondurabiliyor ya da belleği
      doldurabiliyor (`xls_workbook.dart`, `xlsx_workbook.dart`). (doğrulanmadı)
- [ ] Analizde bir alt grubun neti eksiyse diğerinin yüzdesi %100'ü aşıyor
      (`analysis_screen.dart`). (doğrulanmadı)
