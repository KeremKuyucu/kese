import '../constants/popular_brands.dart';
import 'merchant_normalizer.dart';

/// Turns `9919-F059-A101-STADYUM- BILECIK 1517` into `A101`.
///
/// Only the shown name is cleaned; the bank's own text is stored next to it.
String cleanBankName(String raw) {
  final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  var text = _withoutWalletRepeat(collapsed);

  final brand = _brandName(text);
  if (brand != null) return brand;

  text = text
      .replaceFirst(_googleProduct, '')
      .replaceFirst(RegExp(r'\s(\d{4}|TR)$'), '')
      .replaceFirst(RegExp(r'^\d{4,}\S*\s+'), '');
  text = _withoutCity(text);

  // Payment companies write their own name before the shop's.
  while (_gateway.hasMatch(text)) {
    text = text.replaceFirst(_gateway, '');
  }
  final slash = text.indexOf('/');
  if (slash > 0) text = text.substring(0, slash);

  text = _withoutCompanyType(text)
      .replaceFirst(RegExp(r'^(https?://)?www\.', caseSensitive: false), '')
      .replaceFirst(
        RegExp(r'\.(com(\.tr?)?|net|org|co|c)$', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'[*_]+'), ' ')
      .replaceAll(RegExp(r'^[\s\-./,]+|[\s\-./,]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');

  if (!RegExp(r'\p{L}{2}', unicode: true).hasMatch(text)) return collapsed;
  return text
      .splitMapJoin(RegExp(r'[\s.\-]+'), onNonMatch: _titleCase)
      .replaceFirst(RegExp(r'^T\.C\.\s*'), 'T.C. ');
}

/// `Google YouTube 4016`, but not `Google Play` or `Google One`.
final RegExp _googleProduct = RegExp(
  r'^google\s+(?!play\b|one\b|pay\b)',
  caseSensitive: false,
);

/// Papara writes `YouTube-Google YouTube` and
/// `Play Store-Google Clash of Clans`.
String _withoutWalletRepeat(String text) {
  final dash = text.indexOf('-');
  if (dash < 2 || RegExp(r'\s\d{4}$').hasMatch(text)) return text;
  final title = text.substring(0, dash).trim();
  final detail = text.substring(dash + 1).trim();
  if (detail.isEmpty) return title;
  final isShelf = RegExp(
    r'^(play store|app store|dijital [uü]r[uü]nler)$',
    caseSensitive: false,
  ).hasMatch(title);
  if (!isShelf) return RegExp(r'[a-zçğıöşü]').hasMatch(title) ? title : text;
  return detail.replaceFirst(RegExp(r'^google\s+', caseSensitive: false), '');
}

/// Chains are shown by their own name, whatever branch the bank wrote.
String? _brandName(String text) {
  final product = text.replaceFirst(_googleProduct, '');
  final folded = MerchantNormalizer.foldTurkish(product)
      .replaceAll('a101', ' a101 ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  for (final MapEntry(key: name, value: pattern) in _chains.entries) {
    if (pattern.hasMatch(folded)) return name;
  }
  final brand = PopularBrands.match(
    MerchantNormalizer.normalize(product).normalizedKey,
  );
  // These sell many things; the full name says more.
  const broad = {'Google', 'Apple', 'Proton'};
  return broad.contains(brand?.displayName) ? null : brand?.displayName;
}

/// Names a brand dictionary would shorten too much or not find at all.
final Map<String, RegExp> _chains = {
  'Trendyol Yemek': RegExp(r'\btrendyol yemek\b'),
  'Uber Eats': RegExp(r'\buber ?eats\b'),
  'Yemeksepeti': RegExp(r'\byemek ?sepeti\b'),
  'A101': RegExp(r'\ba101\b'),
  'BİM': RegExp(r'^bim (a s|birlesik)\b'),
  'ŞOK': RegExp(r'^sok\b'),
  'Hakmar': RegExp(r'^hakmar\b'),
  'TurkNet': RegExp(r'^turk ?net\b'),
  'Hepsiburada': RegExp(r'^hepsipay hep\b'),
  'Migros': RegExp(r'\bmigros\b|^5m\b|^mjet\b'),
};

final RegExp _gateway = RegExp(
  r'^(iyzico|param|paytr|sipay|moka( u)?|moneypay|yemekpay|hepsipay|elekse|'
  r'lidio odeme|s|p)[\s.]*/\s*',
  caseSensitive: false,
);

/// Drops the city the bank appends, also when it is glued to the name:
/// `SAMLI PETEK GIDA LTD. STIBILECIK`.
String _withoutCity(String text) {
  final space = text.lastIndexOf(' ');
  if (space < 0) return text;
  final last = MerchantNormalizer.foldTurkish(text.substring(space + 1));
  for (final city in _provinces) {
    if (last == city) {
      final name = text.substring(0, space);
      // A long name is cut inside a second copy: `X UNI BILECI BILECIK`.
      final before = name.lastIndexOf(' ');
      final cut = MerchantNormalizer.foldTurkish(name.substring(before + 1));
      return before > 0 && cut.length > 3 && city.startsWith(cut)
          ? name.substring(0, before)
          : name;
    }
    if (city.length > 4 && last.endsWith(city)) {
      return text.substring(0, text.length - city.length);
    }
  }
  return text;
}

/// Drops endings such as `LTD. ŞTİ.` and `Ticaret Anonim Şirketi`.
String _withoutCompanyType(String text) {
  // Folding keeps every letter in place, so the cut fits the original.
  final match = RegExp(
    r'[\s.\-]+(a\.? ?s|ltd|limited|sti|anonim|sirketi|san|sanayi|tic|ticaret)\b'
    r'([\s.\-]+(ve|ltd|limited|sti|anonim|sirketi|san|sanayi|tic|ticaret|'
    r'a\.? ?s)\b)*[\s.\-]*$',
  ).firstMatch(MerchantNormalizer.foldTurkish(text));
  return match == null ? text : text.substring(0, match.start);
}

String _titleCase(String word) {
  if (word.isEmpty) return word;
  final known = _turkishWords[MerchantNormalizer.foldTurkish(word)];
  if (known != null) return known;
  // Mixed case was chosen by someone; short capitals are mostly initials.
  final isShouting = word == word.toUpperCase();
  if (!isShouting || word.length < 3 || RegExp(r'\d').hasMatch(word)) {
    return word;
  }
  final hasTurkish = RegExp('[ÇĞİÖŞÜ]').hasMatch(word);
  // Banks drop Turkish letters, so a plain `I` is nearly always an `i`.
  final lower = word
      .replaceAll('İ', 'i')
      .replaceAll('I', hasTurkish ? 'ı' : 'i')
      .toLowerCase();
  final first = lower[0] == 'i' ? 'İ' : lower[0].toUpperCase();
  return '$first${lower.substring(1)}';
}

/// Everyday words that banks write without Turkish letters.
const Map<String, String> _turkishWords = {
  'adiyamanli': 'Adıyamanlı',
  'bakanligi': 'Bakanlığı',
  'baklavalari': 'Baklavaları',
  'balik': 'Balık',
  'borek': 'Börek',
  'bozuyuk': 'Bozüyük',
  'bufe': 'Büfe',
  'carsi': 'Çarşı',
  'celtik': 'Çeltik',
  'cicek': 'Çiçek',
  'cigkofte': 'Çiğköfte',
  'cigkofteci': 'Çiğköfteci',
  'coban': 'Çoban',
  'dirilis': 'Diriliş',
  'doner': 'Döner',
  'duzgun': 'Düzgün',
  'eczanesi': 'Eczanesi',
  'firin': 'Fırın',
  'gida': 'Gıda',
  'harc': 'Harç',
  'hesabina': 'Hesabına',
  'hunkar': 'Hünkar',
  'iletisim': 'İletişim',
  'isik': 'Işık',
  'kardesler': 'Kardeşler',
  'kayi': 'Kayı',
  'kiraathanesi': 'Kıraathanesi',
  'kirtasiye': 'Kırtasiye',
  'kitir': 'Kıtır',
  'kofte': 'Köfte',
  'kuafor': 'Kuaför',
  'kuruyemis': 'Kuruyemiş',
  'lutfiye': 'Lütfiye',
  'nays': 'Nays',
  'nilufer': 'Nilüfer',
  'odeme': 'Ödeme',
  'ogrenci': 'Öğrenci',
  'oncu': 'Öncü',
  'ozcan': 'Özcan',
  'ozkan': 'Özkan',
  'saglik': 'Sağlık',
  'samli': 'Şamlı',
  'seker': 'Şeker',
  'seyh': 'Şeyh',
  'sinav': 'Sınav',
  'tasima': 'Taşıma',
  'uni': 'Üni',
  'universitesi': 'Üniversitesi',
  'yatirim': 'Yatırım',
  'yesil': 'Yeşil',
  'yorem': 'Yörem',
  'yukleme': 'Yükleme',
};

const List<String> _provinces = [
  'adana', 'adiyaman', 'afyonkarahisar', 'agri', 'aksaray', 'amasya', //
  'ankara', 'antalya', 'ardahan', 'artvin', 'aydin', 'balikesir', 'bartin',
  'batman', 'bayburt', 'bilecik', 'bingol', 'bitlis', 'bolu', 'burdur',
  'bursa', 'canakkale', 'cankiri', 'corum', 'denizli', 'diyarbakir', 'duzce',
  'edirne', 'elazig', 'erzincan', 'erzurum', 'eskisehir', 'gaziantep',
  'giresun', 'gumushane', 'hakkari', 'hatay', 'igdir', 'isparta', 'istanbul',
  'izmir', 'kahramanmaras', 'karabuk', 'karaman', 'kars', 'kastamonu',
  'kayseri', 'kilis', 'kirikkale', 'kirklareli', 'kirsehir', 'kocaeli',
  'konya', 'kutahya', 'magusa', 'malatya', 'manisa', 'mardin', 'mersin',
  'mugla', 'mus', 'nevsehir', 'nigde', 'ordu', 'osmaniye', 'rize', 'sakarya',
  'samsun', 'sanliurfa', 'siirt', 'sinop', 'sirnak', 'sivas', 'tekirdag',
  'tokat', 'trabzon', 'tunceli', 'usak', 'van', 'yalova', 'yozgat',
  'zonguldak',
];
