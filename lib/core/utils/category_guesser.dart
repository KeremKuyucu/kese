import 'merchant_normalizer.dart';

/// Finds a category in well known words of a merchant name, else `Diğer`.
String guessCategory(String description) {
  final text = _padded(description);
  for (final MapEntry(key: category, value: pattern) in _keywords.entries) {
    if (pattern.hasMatch(text)) return category;
  }
  return 'Diğer';
}

/// Finds the narrower group of [category] in the words of [description].
String? guessGroup(String category, String description) {
  final groups = _groupKeywords[category];
  if (groups == null) return null;
  final text = _padded(description);
  for (final MapEntry(key: group, value: pattern) in groups.entries) {
    if (pattern.hasMatch(text)) return group;
  }
  return null;
}

String _padded(String text) => ' ${MerchantNormalizer.foldTurkish(text)} ';

/// Checked in order: `yemek sepeti` must win over `market`.
final Map<String, RegExp> _keywords = {
  'Yeme-İçme': RegExp(
    'yemek|ubereats|cafe|kafe|kahve|coffee|starbucks|burger|pizza|doner|'
    'kebap|kebab|lokanta|restoran|restaurant|firin|borek|pastane|patisserie|'
    'cigkofte|tatli|baklava|simit|corba|kiraathane|chicken|mcdonald|kfc|'
    r'dominos|unlu mamul|ekmek|\bpide|durum',
  ),
  // Moves between the user's own accounts and cards.
  'Finans': RegExp(
    r'\bnays\b|yatirim hesab|portfoy|vergisi\b|\bbsmv\b|kart aidat',
  ),
  'Market': RegExp(
    r'\bbim\b|a101|\bsok\b|migros|carrefour|hakmar|bakkal|market|\bfile\b|'
    r'manav|kasap|getir|macrocenter|\bmetro gross|kuruyemis|^ 5m |\bmjet\b',
  ),
  'Ulaşım': RegExp(
    'taksi|tasima|otobus|metro|istanbulkart|akaryakit|petrol|opet|shell|'
    r'otopark|\bmarti\b|bitaksi|\buber\b|tcdd|obilet',
  ),
  'Fatura': RegExp(
    r'turk telekom|tt mobil|turk\.?net\b|turkcell|vodafone|elektrik|dogalgaz|'
    r'fatura|superonline|igdas|\biski\b|\baski\b',
  ),
  'Eğlence': RegExp(
    'spotify|netflix|youtube|steam|sinema|disney|exxen|blutv|apple music|'
    'playstation|xbox|discord|kinguin|clash of',
  ),
  'Teknoloji': RegExp(
    'google one|cloudflare|github|openai|chatgpt|claude|anthropic|microsoft|'
    'yapay zeka|proton|'
    'teknosa|mediamarkt|vatan bilgisayar|domain|hosting|robotik|robolink',
  ),
  'Sağlık': RegExp('eczane|hastane|medikal|optik|klinik|dis hekim|saglik'),
  'Eğitim': RegExp('kirtasiye|kita[pb]|osym|harc tahsil|universite|kurs|sinav'),
  'Giyim': RegExp(
    r'\bzara\b|\blcw\b|lc waikiki|defacto|koton|\bmavi\b|boyner|\bflo\b|'
    'decathlon|ayakkabi',
  ),
  'Kişisel Bakım': RegExp('kuafor|berber|gratis|watsons|rossmann|kozmetik'),
  'Seyahat': RegExp(r'\bthy\b|pegasus|\bh?otel|booking|airbnb'),
  'Alışveriş': RegExp(
    r'trendyol|hepsiburada|amazon|\bn11\b|\btemu\b|aliexpress|\bikea\b|'
    'pttavm',
  ),
};

/// Checked in order inside each category.
final Map<String, Map<String, RegExp>> _groupKeywords = {
  'Yeme-İçme': {
    'Paket Sipariş': RegExp(
      'yemek ?sepeti|yemekpay|ubereats|uber eats|trendyol yemek|go yemek|'
      'getir|moneypay|migros yemek',
    ),
    'Fırın & Pastane': RegExp(
      'firin|borek|pastane|patisserie|unlu mamul|ekmek|simit|tatli|baklava',
    ),
    'Kafe': RegExp('cafe|kafe|kahve|coffee|starbucks|kiraathane|espresso'),
    'Restoran': RegExp(
      'burger|pizza|doner|kebap|kebab|lokanta|restoran|restaurant|cigkofte|'
      r'corba|chicken|mcdonald|kfc|dominos|\bpide|durum|kofte',
    ),
  },
  'Market': {
    'Kuruyemiş': RegExp('kuruyemis'),
    'Bakkal': RegExp('bakkal|bufe'),
    'Manav & Kasap': RegExp('manav|kasap'),
    'Süpermarket': RegExp(
      r'\bbim\b|a101|\bsok\b|migros|carrefour|hakmar|market|\bfile\b|getir|'
      r'macrocenter|metro gross|^ 5m |\bmjet\b',
    ),
  },
  'Ulaşım': {
    'Toplu Taşıma': RegExp('tasima|otobus|metro|istanbulkart|tcdd|tramvay'),
    'Taksi': RegExp(r'taksi|\buber\b|\bmarti\b'),
    'Akaryakıt': RegExp('akaryakit|petrol|opet|shell|benzin'),
  },
  'Fatura': {
    'İnternet': RegExp(r'turk\.?net\b|superonline|internet|fiber'),
    'Telefon': RegExp('turk telekom|tt mobil|turkcell|vodafone|telefon'),
    'Elektrik, Su, Gaz': RegExp(
      r'elektrik|dogalgaz|igdas|\biski\b|\baski\b|su fatura',
    ),
  },
  'Sağlık': {
    'Eczane': RegExp('eczane'),
    'Hastane': RegExp('hastane|klinik|dis hekim|saglik bakanligi'),
  },
  'Eğlence': {
    'Müzik': RegExp('spotify|apple music|youtube music|deezer|stats fm'),
    'Oyun': RegExp(
      'steam|playstation|xbox|kinguin|clash of|discord|epic games|oyun',
    ),
    'Film & Video': RegExp(
      'netflix|youtube|sinema|disney|exxen|blutv|movie|prime video',
    ),
  },
  'Teknoloji': {
    'Yapay Zeka': RegExp(
      'openai|chatgpt|claude|anthropic|gemini|google ai|yapay zeka',
    ),
    'Yazılım & Bulut': RegExp(
      'cloudflare|github|google one|microsoft|domain|hosting|proton|warp|'
      'icloud|yazilim',
    ),
    'Elektronik': RegExp(
      'teknosa|mediamarkt|vatan bilgisayar|elektron|robotik|robolink|'
      r'\bmi\.com',
    ),
  },
  'Eğitim': {
    'Sınav & Harç': RegExp(
      'sinav|harc|osym|kpss|yks|yuksekogretim kurum|ortaogretim',
    ),
    'Kırtasiye & Kitap': RegExp('kirtasiye|kita[pb]'),
    'Kurs': RegExp('kurs|udemy|dershane'),
  },
  'Finans': {
    'Yatırım': RegExp('yatirim|portfoy'),
    'Hesaba Yükleme': RegExp(r'\bnays\b|yukleme'),
    'Ücret & Vergi': RegExp('ucret|vergi|bsmv|aidat|komisyon'),
    'Nakit Çekim': RegExp('para cekme|nakit|atm'),
  },
};
