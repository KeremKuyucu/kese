import 'package:flutter/foundation.dart';

import '../utils/merchant_normalizer.dart';

/// Local curated brand definition mapped to a verified domain and optional
/// suggested expense category.
@immutable
class BrandEntry {
  const BrandEntry({
    required this.id,
    required this.displayName,
    required this.domain,
    required this.aliases,
    this.suggestedCategory,
  });

  final String id;
  final String displayName;
  final String domain;

  /// Pre-folded lowercase aliases (no Turkish diacritics).
  final List<String> aliases;

  /// Optional key matching [ExpenseCategories.all].
  final String? suggestedCategory;
}

/// Instant zero-API dictionary of popular Turkish and global brands.
abstract final class PopularBrands {
  static const List<BrandEntry> all = [
    // --- Market & Supermarket ---
    BrandEntry(
      id: 'migros',
      displayName: 'Migros',
      domain: 'migros.com.tr',
      aliases: ['migros', 'migros sanal market', 'migros hemen', 'mmigros', '5m migros', '3m migros', 'm migros'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'macrocenter',
      displayName: 'Macrocenter',
      domain: 'macrocenter.com.tr',
      aliases: ['macrocenter', 'macro center'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'bim',
      displayName: 'BİM',
      domain: 'bim.com.tr',
      aliases: ['bim', 'bim birlesik', 'bim market'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'a101',
      displayName: 'A101',
      domain: 'a101.com.tr',
      aliases: ['a101', 'a 101', 'yeni magazacilik', 'a101 kapida'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'sok',
      displayName: 'ŞOK Market',
      domain: 'sokmarket.com.tr',
      aliases: ['sok', 'sok market', 'sokmarket', 'cepte sok'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'carrefoursa',
      displayName: 'CarrefourSA',
      domain: 'carrefoursa.com',
      aliases: ['carrefoursa', 'carrefour', 'carrefour sa'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'file',
      displayName: 'File Market',
      domain: 'file.com.tr',
      aliases: ['file market', 'file'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'metro_market',
      displayName: 'Metro Market',
      domain: 'metro-tr.com',
      aliases: ['metro market', 'metro grosmarket', 'metro cash'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'cagri',
      displayName: 'Çağrı Market',
      domain: 'cagri.com',
      aliases: ['cagri market', 'cagri'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'kim',
      displayName: 'Kim Market',
      domain: 'kimmarket.com',
      aliases: ['kim market', 'kimmarket'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'hakmar',
      displayName: 'Hakmar',
      domain: 'hakmar.com.tr',
      aliases: ['hakmar', 'hakmar express'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'happy_center',
      displayName: 'Happy Center',
      domain: 'happycenter.com.tr',
      aliases: ['happy center', 'happycenter'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'onur_market',
      displayName: 'Onur Market',
      domain: 'onurmarket.com',
      aliases: ['onur market', 'onurmarket'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'tarim_kredi',
      displayName: 'Tarım Kredi',
      domain: 'tarimkredi.org.tr',
      aliases: ['tarim kredi', 'koop market', 'tarim kredi kooperatif'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'getir',
      displayName: 'Getir',
      domain: 'getir.com',
      aliases: ['getir', 'getir buyuk', 'getirbuyuk', 'getiryemek', 'getir carsi', 'getirsu'],
      suggestedCategory: 'Pazar / Market',
    ),
    BrandEntry(
      id: 'istegelsin',
      displayName: 'İstegelsin',
      domain: 'istegelsin.com',
      aliases: ['istegelsin', 'iste gelsin'],
      suggestedCategory: 'Pazar / Market',
    ),

    // --- Food Delivery, Coffee & Restaurants ---
    BrandEntry(
      id: 'yemeksepeti',
      displayName: 'Yemeksepeti',
      domain: 'yemeksepeti.com',
      aliases: ['yemeksepeti', 'yemek sepeti', 'ys market'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'starbucks',
      displayName: 'Starbucks',
      domain: 'starbucks.com',
      aliases: ['starbucks', 'starbucks coffee', 'sbux'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'kahve_dunyasi',
      displayName: 'Kahve Dünyası',
      domain: 'kahvedunyasi.com',
      aliases: ['kahve dunyasi', 'kahvedunyasi'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'espressolab',
      displayName: 'EspressoLab',
      domain: 'espressolab.com',
      aliases: ['espressolab', 'espresso lab'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'tchibo',
      displayName: 'Tchibo',
      domain: 'tchibo.com.tr',
      aliases: ['tchibo'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'caffe_nero',
      displayName: 'Caffè Nero',
      domain: 'caffenero.com',
      aliases: ['caffe nero', 'caffenero'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'gloria_jeans',
      displayName: "Gloria Jean's",
      domain: 'gloriajeans.com.tr',
      aliases: ['gloria jeans', 'gloriajeans'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'caribou',
      displayName: 'Caribou Coffee',
      domain: 'cariboucoffee.com.tr',
      aliases: ['caribou coffee', 'caribou'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'arabica',
      displayName: 'Arabica Coffee',
      domain: 'arabicacoffee.com.tr',
      aliases: ['arabica coffee', 'arabica'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'coffy',
      displayName: 'Coffy',
      domain: 'coffy.com.tr',
      aliases: ['coffy'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'mcdonalds',
      displayName: "McDonald's",
      domain: 'mcdonalds.com',
      aliases: ['mcdonalds', 'mcdonald', 'mc donalds'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'burger_king',
      displayName: 'Burger King',
      domain: 'burgerking.com.tr',
      aliases: ['burger king', 'burgerking'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'popeyes',
      displayName: 'Popeyes',
      domain: 'popeyes.com.tr',
      aliases: ['popeyes'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'kfc',
      displayName: 'KFC',
      domain: 'kfc.com',
      aliases: ['kfc'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'dominos',
      displayName: "Domino's",
      domain: 'dominos.com.tr',
      aliases: ['dominos', 'dominos pizza'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'little_caesars',
      displayName: 'Little Caesars',
      domain: 'littlecaesars.com.tr',
      aliases: ['little caesars', 'littlecaesars'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'pizza_hut',
      displayName: 'Pizza Hut',
      domain: 'pizzahut.com.tr',
      aliases: ['pizza hut', 'pizzahut'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'subway',
      displayName: 'Subway',
      domain: 'subway.com',
      aliases: ['subway'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'tavuk_dunyasi',
      displayName: 'Tavuk Dünyası',
      domain: 'tavukdunyasi.com',
      aliases: ['tavuk dunyasi', 'tavukdunyasi'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'kofteci_yusuf',
      displayName: 'Köfteci Yusuf',
      domain: 'kofteciyusuf.com',
      aliases: ['kofteci yusuf', 'kofteciyusuf'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'baydoner',
      displayName: 'Baydöner',
      domain: 'baydoner.com',
      aliases: ['baydoner', 'bay doner'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'simit_sarayi',
      displayName: 'Simit Sarayı',
      domain: 'simitsarayi.com',
      aliases: ['simit sarayi', 'simitsarayi'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'bigchefs',
      displayName: 'BigChefs',
      domain: 'bigchefs.com.tr',
      aliases: ['bigchefs', 'big chefs'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'midpoint',
      displayName: 'Midpoint',
      domain: 'midpoint.com.tr',
      aliases: ['midpoint'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'happy_moons',
      displayName: "Happy Moon's",
      domain: 'happymoons.com.tr',
      aliases: ['happy moons', 'happymoons'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'cookshop',
      displayName: 'Cookshop',
      domain: 'cookshop.com.tr',
      aliases: ['cookshop'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'mado',
      displayName: 'Mado',
      domain: 'mado.com.tr',
      aliases: ['mado'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'ozsut',
      displayName: 'Özsüt',
      domain: 'ozsut.com.tr',
      aliases: ['ozsut'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'komagene',
      displayName: 'Komagene',
      domain: 'komagene.com.tr',
      aliases: ['komagene'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'arbys',
      displayName: "Arby's",
      domain: 'arbys.com.tr',
      aliases: ['arbys'],
      suggestedCategory: 'Yeme-İçme',
    ),
    BrandEntry(
      id: 'hd_iskender',
      displayName: 'HD İskender',
      domain: 'hdiskender.com',
      aliases: ['hd iskender', 'hdiskender'],
      suggestedCategory: 'Yeme-İçme',
    ),

    // --- E-Commerce, Home & Books ---
    BrandEntry(
      id: 'trendyol',
      displayName: 'Trendyol',
      domain: 'trendyol.com',
      aliases: ['trendyol', 'dsm grup', 'trendyol go', 'trendyol yemek'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'hepsiburada',
      displayName: 'Hepsiburada',
      domain: 'hepsiburada.com',
      aliases: ['hepsiburada', 'hepsi burada', 'd market'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'amazon',
      displayName: 'Amazon',
      domain: 'amazon.com.tr',
      aliases: ['amazon', 'amzn', 'amazon prime'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'n11',
      displayName: 'n11',
      domain: 'n11.com',
      aliases: ['n11', 'dogus planet'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'ciceksepeti',
      displayName: 'Çiçeksepeti',
      domain: 'ciceksepeti.com',
      aliases: ['ciceksepeti', 'cicek sepeti'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'pazarama',
      displayName: 'Pazarama',
      domain: 'pazarama.com',
      aliases: ['pazarama'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'sahibinden',
      displayName: 'Sahibinden',
      domain: 'sahibinden.com',
      aliases: ['sahibinden'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'dolap',
      displayName: 'Dolap',
      domain: 'dolap.com',
      aliases: ['dolap'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'temu',
      displayName: 'Temu',
      domain: 'temu.com',
      aliases: ['temu'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'aliexpress',
      displayName: 'AliExpress',
      domain: 'aliexpress.com',
      aliases: ['aliexpress', 'ali express'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'ikea',
      displayName: 'IKEA',
      domain: 'ikea.com.tr',
      aliases: ['ikea', 'mapa mobilya'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'koctas',
      displayName: 'Koçtaş',
      domain: 'koctas.com.tr',
      aliases: ['koctas'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'bauhaus',
      displayName: 'Bauhaus',
      domain: 'bauhaus.com.tr',
      aliases: ['bauhaus'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'karaca',
      displayName: 'Karaca',
      domain: 'karaca.com',
      aliases: ['karaca'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'english_home',
      displayName: 'English Home',
      domain: 'englishhome.com',
      aliases: ['english home', 'englishhome'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'madame_coco',
      displayName: 'Madame Coco',
      domain: 'madamecoco.com',
      aliases: ['madame coco', 'madamecoco'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'pasabahce',
      displayName: 'Paşabahçe',
      domain: 'pasabahce.com',
      aliases: ['pasabahce'],
      suggestedCategory: 'Ev & Kira',
    ),
    BrandEntry(
      id: 'boyner',
      displayName: 'Boyner',
      domain: 'boyner.com.tr',
      aliases: ['boyner'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'beymen',
      displayName: 'Beymen',
      domain: 'beymen.com',
      aliases: ['beymen'],
      suggestedCategory: 'Alışveriş',
    ),
    BrandEntry(
      id: 'dr',
      displayName: 'D&R',
      domain: 'dr.com.tr',
      aliases: ['d r', 'dnr', 'd&r', 'dogan muzik'],
      suggestedCategory: 'Eğitim',
    ),
    BrandEntry(
      id: 'kitapyurdu',
      displayName: 'Kitapyurdu',
      domain: 'kitapyurdu.com',
      aliases: ['kitapyurdu', 'kitap yurdu'],
      suggestedCategory: 'Eğitim',
    ),
    BrandEntry(
      id: 'idefix',
      displayName: 'İdefix',
      domain: 'idefix.com',
      aliases: ['idefix'],
      suggestedCategory: 'Eğitim',
    ),
    BrandEntry(
      id: 'bkm_kitap',
      displayName: 'BKM Kitap',
      domain: 'bkmkitap.com',
      aliases: ['bkm kitap', 'bkmkitap'],
      suggestedCategory: 'Eğitim',
    ),
    BrandEntry(
      id: 'decathlon',
      displayName: 'Decathlon',
      domain: 'decathlon.com.tr',
      aliases: ['decathlon'],
      suggestedCategory: 'Spor',
    ),

    // --- Apparel & Shoes ---
    BrandEntry(
      id: 'lcw',
      displayName: 'LC Waikiki',
      domain: 'lcw.com',
      aliases: ['lc waikiki', 'lcwaikiki', 'lcw'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'defacto',
      displayName: 'DeFacto',
      domain: 'defacto.com.tr',
      aliases: ['defacto', 'de facto'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'koton',
      displayName: 'Koton',
      domain: 'koton.com',
      aliases: ['koton'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'mavi',
      displayName: 'Mavi',
      domain: 'mavi.com',
      aliases: ['mavi', 'mavi jeans', 'mavi giyim'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'zara',
      displayName: 'Zara',
      domain: 'zara.com',
      aliases: ['zara'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'pullandbear',
      displayName: 'Pull&Bear',
      domain: 'pullandbear.com',
      aliases: ['pull bear', 'pullandbear', 'pull&bear'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'bershka',
      displayName: 'Bershka',
      domain: 'bershka.com',
      aliases: ['bershka'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'stradivarius',
      displayName: 'Stradivarius',
      domain: 'stradivarius.com',
      aliases: ['stradivarius'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'massimo_dutti',
      displayName: 'Massimo Dutti',
      domain: 'massimodutti.com',
      aliases: ['massimo dutti', 'massimodutti'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'hm',
      displayName: 'H&M',
      domain: 'hm.com',
      aliases: ['h m', 'h&m', 'hennes mauritz'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'mango',
      displayName: 'Mango',
      domain: 'mango.com',
      aliases: ['mango'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'oysho',
      displayName: 'Oysho',
      domain: 'oysho.com',
      aliases: ['oysho'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'flo',
      displayName: 'FLO',
      domain: 'flo.com.tr',
      aliases: ['flo', 'flo magazacilik'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'nike',
      displayName: 'Nike',
      domain: 'nike.com',
      aliases: ['nike'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'adidas',
      displayName: 'Adidas',
      domain: 'adidas.com.tr',
      aliases: ['adidas'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'puma',
      displayName: 'Puma',
      domain: 'puma.com',
      aliases: ['puma'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'new_balance',
      displayName: 'New Balance',
      domain: 'newbalance.com.tr',
      aliases: ['new balance', 'newbalance'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'skechers',
      displayName: 'Skechers',
      domain: 'skechers.com.tr',
      aliases: ['skechers'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'vakko',
      displayName: 'Vakko',
      domain: 'vakko.com',
      aliases: ['vakko'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'network',
      displayName: 'Network',
      domain: 'network.com.tr',
      aliases: ['network'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'ipekyol',
      displayName: 'İpekyol',
      domain: 'ipekyol.com.tr',
      aliases: ['ipekyol'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'colins',
      displayName: "Colin's",
      domain: 'colins.com.tr',
      aliases: ['colins'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'kigili',
      displayName: 'Kiğılı',
      domain: 'kigili.com',
      aliases: ['kigili'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'altinyildiz',
      displayName: 'Altınyıldız',
      domain: 'altinyildizclassics.com',
      aliases: ['altinyildiz', 'altinyildiz classics'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'lacoste',
      displayName: 'Lacoste',
      domain: 'lacoste.com.tr',
      aliases: ['lacoste'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'penti',
      displayName: 'Penti',
      domain: 'penti.com',
      aliases: ['penti'],
      suggestedCategory: 'Giyim',
    ),
    BrandEntry(
      id: 'deichmann',
      displayName: 'Deichmann',
      domain: 'deichmann.com',
      aliases: ['deichmann'],
      suggestedCategory: 'Giyim',
    ),

    // --- Tech & Electronics ---
    BrandEntry(
      id: 'mediamarkt',
      displayName: 'MediaMarkt',
      domain: 'mediamarkt.com.tr',
      aliases: ['mediamarkt', 'media markt'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'teknosa',
      displayName: 'Teknosa',
      domain: 'teknosa.com',
      aliases: ['teknosa'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'vatan',
      displayName: 'Vatan Bilgisayar',
      domain: 'vatanbilgisayar.com',
      aliases: ['vatan bilgisayar', 'vatanbilgisayar'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'apple',
      displayName: 'Apple',
      domain: 'apple.com',
      aliases: ['apple', 'itunes', 'app store', 'icloud'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'samsung',
      displayName: 'Samsung',
      domain: 'samsung.com',
      aliases: ['samsung'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'xiaomi',
      displayName: 'Xiaomi',
      domain: 'mi.com',
      aliases: ['xiaomi', 'mi store'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'itopya',
      displayName: 'İtopya',
      domain: 'itopya.com',
      aliases: ['itopya'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'monster',
      displayName: 'Monster Notebook',
      domain: 'monsternotebook.com.tr',
      aliases: ['monster notebook', 'monsternotebook'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'dyson',
      displayName: 'Dyson',
      domain: 'dyson.com.tr',
      aliases: ['dyson'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'arcelik',
      displayName: 'Arçelik',
      domain: 'arcelik.com.tr',
      aliases: ['arcelik'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'beko',
      displayName: 'Beko',
      domain: 'beko.com.tr',
      aliases: ['beko'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'bosch',
      displayName: 'Bosch',
      domain: 'bosch-home.com.tr',
      aliases: ['bosch'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'vestel',
      displayName: 'Vestel',
      domain: 'vestel.com.tr',
      aliases: ['vestel'],
      suggestedCategory: 'Teknoloji',
    ),

    // --- Fuel, Transport & Travel ---
    BrandEntry(
      id: 'shell',
      displayName: 'Shell',
      domain: 'shell.com',
      aliases: ['shell'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'opet',
      displayName: 'Opet',
      domain: 'opet.com.tr',
      aliases: ['opet'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'petrol_ofisi',
      displayName: 'Petrol Ofisi',
      domain: 'petrolofisi.com.tr',
      aliases: ['petrol ofisi', 'petrolofisi'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'bp',
      displayName: 'BP',
      domain: 'bp.com',
      aliases: ['bp'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'totalenergies',
      displayName: 'TotalEnergies',
      domain: 'totalenergies.com.tr',
      aliases: ['totalenergies', 'total energies', 'total'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'aytemiz',
      displayName: 'Aytemiz',
      domain: 'aytemiz.com.tr',
      aliases: ['aytemiz'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'tppd',
      displayName: 'Türkiye Petrolleri',
      domain: 'tppd.com.tr',
      aliases: ['turkiye petrolleri', 'tppd'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'uber',
      displayName: 'Uber',
      domain: 'uber.com',
      aliases: ['uber'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'bitaksi',
      displayName: 'BiTaksi',
      domain: 'bitaksi.com',
      aliases: ['bitaksi', 'bi taksi'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'marti',
      displayName: 'Martı',
      domain: 'marti.tech',
      aliases: ['marti', 'marti tag'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'binbin',
      displayName: 'BinBin',
      domain: 'binbin.tech',
      aliases: ['binbin'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'istanbulkart',
      displayName: 'İstanbulkart',
      domain: 'istanbulkart.istanbul',
      aliases: ['istanbulkart', 'istanbul kart', 'belbim'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'tcdd',
      displayName: 'TCDD',
      domain: 'tcddtasimacilik.gov.tr',
      aliases: ['tcdd', 'yht'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'ido',
      displayName: 'İDO',
      domain: 'ido.com.tr',
      aliases: ['ido'],
      suggestedCategory: 'Ulaşım',
    ),
    BrandEntry(
      id: 'thy',
      displayName: 'Türk Hava Yolları',
      domain: 'turkishairlines.com',
      aliases: ['turk hava yollari', 'turkish airlines', 'thy'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'pegasus',
      displayName: 'Pegasus',
      domain: 'flypgs.com',
      aliases: ['pegasus', 'flypgs', 'pgs'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'ajet',
      displayName: 'AJet',
      domain: 'ajet.com',
      aliases: ['ajet', 'anadolujet'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'sunexpress',
      displayName: 'SunExpress',
      domain: 'sunexpress.com',
      aliases: ['sunexpress', 'sun express'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'obilet',
      displayName: 'Obilet',
      domain: 'obilet.com',
      aliases: ['obilet'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'enuygun',
      displayName: 'Enuygun',
      domain: 'enuygun.com',
      aliases: ['enuygun'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'kamil_koc',
      displayName: 'Kamil Koç',
      domain: 'kamilkoc.com.tr',
      aliases: ['kamil koc', 'kamilkoc'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'airbnb',
      displayName: 'Airbnb',
      domain: 'airbnb.com',
      aliases: ['airbnb'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'booking',
      displayName: 'Booking.com',
      domain: 'booking.com',
      aliases: ['booking'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'etstur',
      displayName: 'ETS Tur',
      domain: 'etstur.com',
      aliases: ['etstur', 'ets tur'],
      suggestedCategory: 'Seyahat',
    ),
    BrandEntry(
      id: 'jollytur',
      displayName: 'Jolly Tur',
      domain: 'jollytur.com',
      aliases: ['jollytur', 'jolly tur'],
      suggestedCategory: 'Seyahat',
    ),

    // --- Telecom, Utilities & Finance ---
    BrandEntry(
      id: 'turkcell',
      displayName: 'Turkcell',
      domain: 'turkcell.com.tr',
      aliases: ['turkcell', 'paycell'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'vodafone',
      displayName: 'Vodafone',
      domain: 'vodafone.com.tr',
      aliases: ['vodafone'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'turk_telekom',
      displayName: 'Türk Telekom',
      domain: 'turktelekom.com.tr',
      aliases: ['turk telekom', 'turktelekom', 'ttnet'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'turknet',
      displayName: 'TurkNet',
      domain: 'turk.net',
      aliases: ['turknet', 'turk net'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'superonline',
      displayName: 'Superonline',
      domain: 'superonline.net',
      aliases: ['superonline'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'kablonet',
      displayName: 'Kablonet',
      domain: 'turksatkablo.com.tr',
      aliases: ['kablonet', 'turksat kablo', 'turksat'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'iski',
      displayName: 'İSKİ',
      domain: 'iski.istanbul',
      aliases: ['iski'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'igdas',
      displayName: 'İGDAŞ',
      domain: 'igdas.istanbul',
      aliases: ['igdas'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'enerjisa',
      displayName: 'Enerjisa',
      domain: 'enerjisa.com.tr',
      aliases: ['enerjisa'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'bedas',
      displayName: 'BEDAŞ',
      domain: 'bedas.com.tr',
      aliases: ['bedas', 'ck bogazici', 'ck enerji'],
      suggestedCategory: 'Faturalar',
    ),
    BrandEntry(
      id: 'papara',
      displayName: 'Papara',
      domain: 'papara.com',
      aliases: ['papara'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'enpara',
      displayName: 'Enpara',
      domain: 'qnbfinansbank.enpara.com',
      aliases: ['enpara'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'isbank',
      displayName: 'İş Bankası',
      domain: 'isbank.com.tr',
      aliases: ['is bankasi', 'isbank'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'garanti',
      displayName: 'Garanti BBVA',
      domain: 'garantibbva.com.tr',
      aliases: ['garanti bbva', 'garanti'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'akbank',
      displayName: 'Akbank',
      domain: 'akbank.com',
      aliases: ['akbank'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'yapikredi',
      displayName: 'Yapı Kredi',
      domain: 'yapikredi.com.tr',
      aliases: ['yapi kredi', 'yapikredi'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'ziraat',
      displayName: 'Ziraat Bankası',
      domain: 'ziraatbank.com.tr',
      aliases: ['ziraat bankasi', 'ziraat'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'qnb',
      displayName: 'QNB',
      domain: 'qnb.com.tr',
      aliases: ['qnb', 'qnb finansbank', 'finansbank'],
      suggestedCategory: 'Diğer',
    ),

    // --- Digital, Streaming, Gaming, AI & SaaS ---
    BrandEntry(
      id: 'spotify',
      displayName: 'Spotify',
      domain: 'spotify.com',
      aliases: ['spotify'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'netflix',
      displayName: 'Netflix',
      domain: 'netflix.com',
      aliases: ['netflix'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'youtube',
      displayName: 'YouTube',
      domain: 'youtube.com',
      aliases: ['youtube', 'youtube premium', 'yt premium'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'disney_plus',
      displayName: 'Disney+',
      domain: 'disneyplus.com',
      aliases: ['disneyplus', 'disney plus', 'disney'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'blutv',
      displayName: 'BluTV',
      domain: 'blutv.com',
      aliases: ['blutv', 'blu tv'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'exxen',
      displayName: 'Exxen',
      domain: 'exxen.com',
      aliases: ['exxen'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'gain',
      displayName: 'Gain',
      domain: 'gain.tv',
      aliases: ['gain'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'mubi',
      displayName: 'MUBI',
      domain: 'mubi.com',
      aliases: ['mubi'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'tod',
      displayName: 'TOD',
      domain: 'todtv.com.tr',
      aliases: ['tod', 'todtv', 'bein connect'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'twitch',
      displayName: 'Twitch',
      domain: 'twitch.tv',
      aliases: ['twitch'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'steam',
      displayName: 'Steam',
      domain: 'steampowered.com',
      aliases: ['steam', 'steampowered', 'valve'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'playstation',
      displayName: 'PlayStation',
      domain: 'playstation.com',
      aliases: ['playstation', 'psn', 'ps store', 'ps plus'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'xbox',
      displayName: 'Xbox',
      domain: 'xbox.com',
      aliases: ['xbox', 'game pass'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'nintendo',
      displayName: 'Nintendo',
      domain: 'nintendo.com',
      aliases: ['nintendo'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'epic_games',
      displayName: 'Epic Games',
      domain: 'epicgames.com',
      aliases: ['epic games', 'epicgames'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'riot_games',
      displayName: 'Riot Games',
      domain: 'riotgames.com',
      aliases: ['riot games', 'riotgames', 'valorant'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'paribu_cineverse',
      displayName: 'Paribu Cineverse',
      domain: 'paribucineverse.com',
      aliases: ['paribu cineverse', 'cineverse', 'cinemaximum'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'biletix',
      displayName: 'Biletix',
      domain: 'biletix.com',
      aliases: ['biletix'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'passo',
      displayName: 'Passo',
      domain: 'passo.com.tr',
      aliases: ['passo', 'passolig'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'biletinial',
      displayName: 'Biletinial',
      domain: 'biletinial.com',
      aliases: ['biletinial'],
      suggestedCategory: 'Eğlence',
    ),
    BrandEntry(
      id: 'openai',
      displayName: 'OpenAI / ChatGPT',
      domain: 'openai.com',
      aliases: ['openai', 'chatgpt', 'chat gpt'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'claude',
      displayName: 'Claude',
      domain: 'anthropic.com',
      aliases: ['claude', 'anthropic'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'google',
      displayName: 'Google',
      domain: 'google.com',
      aliases: ['google', 'google one', 'google play', 'google ai', 'gemini'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'microsoft',
      displayName: 'Microsoft',
      domain: 'microsoft.com',
      aliases: ['microsoft', 'office 365', 'microsoft 365'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'adobe',
      displayName: 'Adobe',
      domain: 'adobe.com',
      aliases: ['adobe'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'figma',
      displayName: 'Figma',
      domain: 'figma.com',
      aliases: ['figma'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'notion',
      displayName: 'Notion',
      domain: 'notion.so',
      aliases: ['notion'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'github',
      displayName: 'GitHub',
      domain: 'github.com',
      aliases: ['github'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'cursor',
      displayName: 'Cursor',
      domain: 'cursor.com',
      aliases: ['cursor'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'canva',
      displayName: 'Canva',
      domain: 'canva.com',
      aliases: ['canva'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'proton',
      displayName: 'Proton',
      domain: 'proton.me',
      aliases: ['proton', 'proton pass', 'protonmail', 'proton vpn'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'cloudflare',
      displayName: 'Cloudflare',
      domain: 'cloudflare.com',
      aliases: ['cloudflare'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'vercel',
      displayName: 'Vercel',
      domain: 'vercel.com',
      aliases: ['vercel'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'supabase',
      displayName: 'Supabase',
      domain: 'supabase.com',
      aliases: ['supabase'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'aws',
      displayName: 'AWS',
      domain: 'aws.amazon.com',
      aliases: ['aws', 'amazon web services'],
      suggestedCategory: 'Teknoloji',
    ),
    BrandEntry(
      id: 'duolingo',
      displayName: 'Duolingo',
      domain: 'duolingo.com',
      aliases: ['duolingo'],
      suggestedCategory: 'Eğitim',
    ),
    BrandEntry(
      id: 'udemy',
      displayName: 'Udemy',
      domain: 'udemy.com',
      aliases: ['udemy'],
      suggestedCategory: 'Eğitim',
    ),

    // --- Beauty, Health, Fitness & Shipping ---
    BrandEntry(
      id: 'gratis',
      displayName: 'Gratis',
      domain: 'gratis.com',
      aliases: ['gratis'],
      suggestedCategory: 'Kişisel Bakım',
    ),
    BrandEntry(
      id: 'watsons',
      displayName: 'Watsons',
      domain: 'watsons.com.tr',
      aliases: ['watsons'],
      suggestedCategory: 'Kişisel Bakım',
    ),
    BrandEntry(
      id: 'rossmann',
      displayName: 'Rossmann',
      domain: 'rossmann.com.tr',
      aliases: ['rossmann'],
      suggestedCategory: 'Kişisel Bakım',
    ),
    BrandEntry(
      id: 'eveshop',
      displayName: 'Eve Shop',
      domain: 'eveshop.com.tr',
      aliases: ['eve shop', 'eveshop'],
      suggestedCategory: 'Kişisel Bakım',
    ),
    BrandEntry(
      id: 'sephora',
      displayName: 'Sephora',
      domain: 'sephora.com.tr',
      aliases: ['sephora'],
      suggestedCategory: 'Kişisel Bakım',
    ),
    BrandEntry(
      id: 'yves_rocher',
      displayName: 'Yves Rocher',
      domain: 'yvesrocher.com.tr',
      aliases: ['yves rocher', 'yvesrocher'],
      suggestedCategory: 'Kişisel Bakım',
    ),
    BrandEntry(
      id: 'macfit',
      displayName: 'MACFit',
      domain: 'macfit.com.tr',
      aliases: ['macfit', 'mac fit'],
      suggestedCategory: 'Spor',
    ),
    BrandEntry(
      id: 'acibadem',
      displayName: 'Acıbadem',
      domain: 'acibadem.com.tr',
      aliases: ['acibadem'],
      suggestedCategory: 'Sağlık',
    ),
    BrandEntry(
      id: 'memorial',
      displayName: 'Memorial',
      domain: 'memorial.com.tr',
      aliases: ['memorial'],
      suggestedCategory: 'Sağlık',
    ),
    BrandEntry(
      id: 'medical_park',
      displayName: 'Medical Park',
      domain: 'medicalpark.com.tr',
      aliases: ['medical park', 'medicalpark'],
      suggestedCategory: 'Sağlık',
    ),
    BrandEntry(
      id: 'yurtici_kargo',
      displayName: 'Yurtiçi Kargo',
      domain: 'yurticikargo.com',
      aliases: ['yurtici kargo', 'yurticikargo'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'aras_kargo',
      displayName: 'Aras Kargo',
      domain: 'araskargo.com.tr',
      aliases: ['aras kargo', 'araskargo'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'mng_kargo',
      displayName: 'MNG Kargo',
      domain: 'mngkargo.com.tr',
      aliases: ['mng kargo', 'mngkargo'],
      suggestedCategory: 'Diğer',
    ),
    BrandEntry(
      id: 'surat_kargo',
      displayName: 'Sürat Kargo',
      domain: 'suratkargo.com.tr',
      aliases: ['surat kargo', 'suratkargo'],
      suggestedCategory: 'Diğer',
    ),
  ];

  static final Map<String, BrandEntry> _exactAliasMap = _buildExactAliasMap();
  static final List<(String, BrandEntry, RegExp)> _wordBoundaryAliases =
      _buildWordBoundaryAliases();

  static Map<String, BrandEntry> _buildExactAliasMap() {
    final map = <String, BrandEntry>{};
    for (final entry in all) {
      map[MerchantNormalizer.foldTurkish(entry.displayName)] = entry;
      for (final alias in entry.aliases) {
        map[alias] = entry;
      }
    }
    return map;
  }

  static List<(String, BrandEntry, RegExp)> _buildWordBoundaryAliases() {
    final pairs = <(String, BrandEntry)>[];
    for (final entry in all) {
      for (final alias in entry.aliases) {
        pairs.add((alias, entry));
      }
    }
    // Longest aliases first so e.g. `migros sanal market` beats `migros`.
    pairs.sort((a, b) => b.$1.length.compareTo(a.$1.length));
    return [
      for (final pair in pairs)
        (
          pair.$1,
          pair.$2,
          RegExp('(^|[^a-z0-9])${RegExp.escape(pair.$1)}(\$|[^a-z0-9])'),
        ),
    ];
  }

  /// Matches [normalizedKey] (and optionally [rawFolded]) against popular brands
  /// using exact lookup first, then longest whole-word boundary matching.
  static BrandEntry? match(String normalizedKey, {String? rawFolded}) {
    final key = normalizedKey.trim();
    if (key.isNotEmpty) {
      final exact = _exactAliasMap[key];
      if (exact != null) return exact;
    }

    if (key.isNotEmpty) {
      for (final item in _wordBoundaryAliases) {
        if (item.$3.hasMatch(key)) {
          return item.$2;
        }
      }
    }

    final folded = rawFolded?.trim() ?? '';
    if (folded.isNotEmpty && folded != key) {
      for (final item in _wordBoundaryAliases) {
        if (item.$3.hasMatch(folded)) {
          return item.$2;
        }
      }
    }

    return null;
  }

  /// Searches the local dictionary for autocomplete suggestions ranked by
  /// prefix match, word-start match, and substring match.
  static List<BrandEntry> search(String query, {int limit = 6}) {
    final folded = MerchantNormalizer.foldTurkish(query).trim();
    if (folded.length < 2) return const [];

    final wordStartPattern = RegExp('(^|\\s)${RegExp.escape(folded)}');
    final scored = <(int, BrandEntry)>[];

    for (final entry in all) {
      final foldedName = MerchantNormalizer.foldTurkish(entry.displayName);
      int? bestScore;

      if (foldedName.startsWith(folded)) {
        bestScore = 0;
      } else if (entry.aliases.any((a) => a.startsWith(folded))) {
        bestScore = 1;
      } else if (wordStartPattern.hasMatch(foldedName) ||
          entry.aliases.any(wordStartPattern.hasMatch)) {
        bestScore = 2;
      } else if (foldedName.contains(folded) ||
          entry.aliases.any((a) => a.contains(folded))) {
        bestScore = 3;
      }

      if (bestScore != null) {
        scored.add((bestScore, entry));
      }
    }

    scored.sort((a, b) {
      final byScore = a.$1.compareTo(b.$1);
      if (byScore != 0) return byScore;
      return a.$2.displayName.length.compareTo(b.$2.displayName.length);
    });

    return [for (final item in scored.take(limit)) item.$2];
  }
}
