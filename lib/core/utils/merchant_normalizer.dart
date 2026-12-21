import 'package:flutter/foundation.dart';

/// Cleaned representation of a raw expense description or merchant name.
@immutable
class NormalizedMerchant {
  const NormalizedMerchant({
    required this.raw,
    required this.normalizedKey,
    required this.cleanQuery,
    required this.initials,
    required this.isGenericTerm,
  });

  final String raw;
  final String normalizedKey;
  final String cleanQuery;
  final String initials;
  final bool isGenericTerm;

  bool get isEmpty => normalizedKey.isEmpty;
}

/// Turkish-aware merchant name normalizer for cleaning bank statement noise,
/// POS/payment-gateway prefixes, legal suffixes, store numbers, and cities.
abstract final class MerchantNormalizer {
  static final RegExp _multiSpace = RegExp(r'\s+');
  static final RegExp _installmentToken = RegExp(r'\b\d+/\d+\b');
  static final RegExp _storeHashCode = RegExp(r'#\d+');
  static final RegExp _storeNoCode = RegExp(r'\bno[:.\s]*\d+\b');
  static final RegExp _longDigits = RegExp(r'\b\d{4,}\b');
  static final RegExp _urlScheme = RegExp(r'https?://|www\.');
  static final RegExp _appleBill = RegExp(r'\bapple\.com/bill\b');
  static final RegExp _trailingTld = RegExp(
    r'\.(?:com\.tr|org\.tr|gov\.tr|net\.tr|com|net|org|tr|io|app|co|me|tv|tech|so|dev|istanbul)\b',
  );
  static final RegExp _gatewayPrefix = RegExp(
    r'^(?:sanal\s*pos|epos|pos|iyzico|iyzi|paytr|moka|param|sipay|payu|paratika|craftgate|hepsipay|bkm|troy|visa|mc|sq|sp|paypal|stripe|adyen|wpy|oto\s*odeme|otomatik\s*odeme|fatura\s*odeme|internet\s*satisi)\s*[*:/\-]+\s*',
  );
  static final RegExp _gatewayWordPrefix = RegExp(
    r'^(?:sanal\s+pos|epos|pos|iyzico|paytr|moka|paratika|craftgate|hepsipay|oto\s+odeme|otomatik\s+odeme|fatura\s+odeme|internet\s+satisi)\s+(?=\S)',
  );
  static final RegExp _googleStarPrefix = RegExp(r'^google\s*\*\s*(?=\S)');
  static final RegExp _googleBillSuffix = RegExp(r'^([a-z0-9]+)/bill\b');
  static final RegExp _separators = RegExp(r'''[*\/\-_.,&()"'`:;!?+|\\]+''');
  static final RegExp _domainPattern = RegExp(
    r'^[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?)+$',
  );
  static final RegExp _letterCheck = RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]');
  static final RegExp _onlyDigits = RegExp(r'^\d+$');

  static const Set<String> _noiseTokens = {
    'as',
    'a',
    's',
    'ltd',
    'sti',
    'tic',
    'ticaret',
    'san',
    'sanayi',
    'magazacilik',
    'magazalari',
    'magazalar',
    'mag',
    'hizmetleri',
    'hizmet',
    'hiz',
    'ith',
    'ihr',
    'ithalat',
    'ihracat',
    'paz',
    'pazarlama',
    'dag',
    'dagitim',
    'gida',
    'tur',
    'turizm',
    'ins',
    'insaat',
    'teks',
    'tekstil',
    'petrolculuk',
    'petrol',
    'akaryakit',
    'iletisim',
    'telekomunikasyon',
    'perakende',
    'elektronik',
    'lojistik',
    'enerji',
    'sigorta',
    'holding',
    'inc',
    'llc',
    'gmbh',
    'corp',
    'co',
    'bv',
    'limited',
    'turkey',
    'turkiye',
    'tr',
    'subesi',
    'sube',
    'sb',
    'avm',
    'merkez',
    'mrk',
    'cad',
    'cadde',
    'caddesi',
    'mah',
    'mahalle',
    'mahallesi',
    'sok',
    'sokak',
    'sokagi',
    'blv',
    'bulvar',
    'bulvari',
    'kat',
    'no',
    'odeme',
    'harcama',
    'alisveris',
    'alisverisi',
    'taksit',
    'birlesik',
    'bill',
  };

  static const Set<String> _cityTokens = {
    'istanbul',
    'ankara',
    'izmir',
    'bursa',
    'antalya',
    'adana',
    'konya',
    'gaziantep',
    'kocaeli',
    'mersin',
    'eskisehir',
    'kayseri',
    'samsun',
    'trabzon',
    'mugla',
    'bodrum',
    'cesme',
    'alanya',
    'diyarbakir',
    'sakarya',
    'tekirdag',
    'denizli',
    'manisa',
    'balikesir',
    'aydin',
    'hatay',
    'malatya',
    'erzurum',
    'van',
    'izmit',
    'gebze',
    'pendik',
    'kadikoy',
    'besiktas',
    'sisli',
    'uskudar',
    'bakirkoy',
    'atasehir',
    'umraniye',
    'maltepe',
    'kartal',
    'sariyer',
    'beyoglu',
    'fatih',
    'beylikduzu',
    'basaksehir',
    'cankaya',
    'kecioren',
    'yenimahalle',
    'bornova',
    'karsiyaka',
    'konak',
    'nilufer',
    'osmangazi',
  };

  static const Set<String> _genericTerms = {
    'eczane',
    'market',
    'manav',
    'firin',
    'bakkal',
    'kasap',
    'pazar',
    'kirtasiye',
    'taksi',
    'otopark',
    'otobus',
    'metro',
    'dolmus',
    'kira',
    'aidat',
    'fatura',
    'faturasi',
    'faturalar',
    'elektrik',
    'su',
    'dogalgaz',
    'internet',
    'telefon',
    'sinema',
    'bilet',
    'tiyatro',
    'konser',
    'berber',
    'kuafor',
    'yemek',
    'yemegi',
    'kahve',
    'cay',
    'restoran',
    'lokanta',
    'kafe',
    'cafe',
    'kargo',
    'ecz',
    'hastane',
    'doktor',
    'dis',
    'ilac',
    'vitamin',
    'giyim',
    'ayakkabi',
    'hediye',
    'bagis',
    'vergi',
    'harclik',
    'diger',
    'genel',
    'alisveris',
    'alisverisi',
    'harcama',
    'odeme',
    'abonelik',
    'uyelik',
    'spor',
    'salon',
    'otel',
    'ucak',
    'tatil',
    'kitap',
    'kurs',
    'okul',
    'egitim',
    'yakit',
    'benzin',
    'motorin',
    'otoyol',
    'kopru',
    'aksam',
    'ogle',
    'sabah',
    'kahvalti',
    'haftalik',
    'aylik',
    'siparis',
    'sepet',
  };

  static const Set<String> _genericLeadingTerms = {
    'eczane',
    'ecz',
    'market',
    'manav',
    'firin',
    'bakkal',
    'kasap',
    'pazar',
    'kirtasiye',
    'taksi',
    'otopark',
    'otobus',
    'metro',
    'dolmus',
    'kira',
    'aidat',
    'fatura',
    'faturasi',
    'elektrik',
    'su',
    'dogalgaz',
    'internet',
    'telefon',
    'sinema',
    'bilet',
    'tiyatro',
    'konser',
    'berber',
    'kuafor',
    'kargo',
    'hastane',
    'doktor',
    'vergi',
    'bagis',
    'harclik',
    'hediye',
    'abonelik',
    'diger',
    'genel',
    'yakit',
    'benzin',
    'motorin',
    'otoyol',
    'kopru',
  };

  /// Folds Turkish diacritics to ASCII lowercase for reliable matching.
  static String foldTurkish(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      switch (ch) {
        case 'İ':
        case 'I':
        case 'ı':
          buffer.write('i');
        case 'Ş':
        case 'ş':
          buffer.write('s');
        case 'Ğ':
        case 'ğ':
          buffer.write('g');
        case 'Ü':
        case 'ü':
          buffer.write('u');
        case 'Ö':
        case 'ö':
          buffer.write('o');
        case 'Ç':
        case 'ç':
          buffer.write('c');
        default:
          buffer.write(ch.toLowerCase());
      }
    }
    return buffer.toString();
  }

  /// Uppercases a single Turkish character preserving `İ`, `Ş`, `Ğ`, `Ü`, `Ö`, `Ç`.
  static String _toTurkishUpper(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      switch (ch) {
        case 'i':
          buffer.write('İ');
        case 'ı':
          buffer.write('I');
        case 'ş':
          buffer.write('Ş');
        case 'ğ':
          buffer.write('Ğ');
        case 'ü':
          buffer.write('Ü');
        case 'ö':
          buffer.write('Ö');
        case 'ç':
          buffer.write('Ç');
        default:
          buffer.write(ch.toUpperCase());
      }
    }
    return buffer.toString();
  }

  /// Validates and normalizes a domain string, returning `null` if invalid.
  static String? sanitizeDomain(String? raw) {
    if (raw == null) return null;
    var value = raw.trim().toLowerCase();
    if (value.isEmpty) return null;
    value = value.replaceFirst(RegExp(r'^https?://'), '');
    value = value.replaceFirst(RegExp(r'^www\.'), '');
    final cutIndex = value.indexOf(RegExp(r'[/?#]'));
    if (cutIndex != -1) {
      value = value.substring(0, cutIndex);
    }
    value = value.trim();
    if (value.endsWith('.')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.isEmpty || value.length > 253) return null;
    if (!_domainPattern.hasMatch(value)) return null;
    return value;
  }

  /// Normalizes [rawDescription] into a canonical lookup key, clean API query,
  /// Turkish display initials, and generic-expense classification.
  static NormalizedMerchant normalize(String rawDescription) {
    final collapsed = rawDescription.trim().replaceAll(_multiSpace, ' ');
    if (collapsed.isEmpty) {
      return const NormalizedMerchant(
        raw: '',
        normalizedKey: '',
        cleanQuery: '',
        initials: '',
        isGenericTerm: true,
      );
    }

    final initials = _extractInitials(collapsed);
    var working = foldTurkish(collapsed);

    // Normalize common billing URLs before stripping separators.
    working = working.replaceAll(_appleBill, 'apple');
    working = working.replaceAll(_urlScheme, '');

    // Repeatedly strip POS / payment-aggregator prefixes.
    var previous = '';
    while (previous != working) {
      previous = working;
      working = working.replaceFirst(_gatewayPrefix, '').trim();
      working = working.replaceFirst(_gatewayWordPrefix, '').trim();
      working = working.replaceFirst(_googleStarPrefix, '').trim();
    }

    // Strip trailing /bill on domains like `service.com/bill`.
    working = working.replaceFirstMapped(_googleBillSuffix, (m) => m.group(1)!);

    // Strip TLD suffixes attached to brand domains.
    working = working.replaceAll(_trailingTld, '');

    // Strip installment badges, store codes, and long reference numbers.
    working = working.replaceAll(_installmentToken, ' ');
    working = working.replaceAll(_storeHashCode, ' ');
    working = working.replaceAll(_storeNoCode, ' ');
    working = working.replaceAll(_longDigits, ' ');

    // Split on separators and drop empty / pure-digit tokens.
    final rawTokens = working
        .replaceAll(_separators, ' ')
        .split(_multiSpace)
        .where((t) => t.isNotEmpty && !_onlyDigits.hasMatch(t))
        .toList();

    // Remove legal/corporate noise tokens only when at least one token remains.
    final withoutNoise = <String>[];
    for (final token in rawTokens) {
      if (!_noiseTokens.contains(token)) {
        withoutNoise.add(token);
      }
    }
    final baseTokens = withoutNoise.isNotEmpty ? withoutNoise : rawTokens;

    // Remove Turkish cities/districts only after at least one brand token.
    final tokens = <String>[];
    for (final token in baseTokens) {
      if (tokens.isNotEmpty && _cityTokens.contains(token)) {
        continue;
      }
      tokens.add(token);
    }

    final normalizedKey = tokens.join(' ').trim();
    final cleanQuery = tokens.take(3).join(' ').trim();
    final isGeneric = _isGeneric(tokens, normalizedKey);

    return NormalizedMerchant(
      raw: rawDescription,
      normalizedKey: normalizedKey,
      cleanQuery: cleanQuery,
      initials: initials,
      isGenericTerm: isGeneric,
    );
  }

  static String _extractInitials(String cleanedRaw) {
    var working = cleanedRaw
        .replaceAll(_gatewayPrefix, '')
        .replaceAll(_separators, ' ')
        .replaceAll(_multiSpace, ' ')
        .trim();
    // Handle case-insensitive prefix stripping on original casing too.
    final lowerFold = foldTurkish(cleanedRaw);
    if (_gatewayPrefix.hasMatch(lowerFold)) {
      final match = _gatewayPrefix.firstMatch(lowerFold)!;
      if (match.end < cleanedRaw.length) {
        working = cleanedRaw
            .substring(match.end)
            .replaceAll(_separators, ' ')
            .replaceAll(_multiSpace, ' ')
            .trim();
      }
    } else if (_googleStarPrefix.hasMatch(lowerFold)) {
      final match = _googleStarPrefix.firstMatch(lowerFold)!;
      if (match.end < cleanedRaw.length) {
        working = cleanedRaw
            .substring(match.end)
            .replaceAll(_separators, ' ')
            .replaceAll(_multiSpace, ' ')
            .trim();
      }
    }

    final words = working
        .split(_multiSpace)
        .where((w) => w.isNotEmpty && _letterCheck.hasMatch(w))
        .toList();
    if (words.isEmpty) return '';

    // Filter trailing corporate noise tokens so "Migros Ticaret A.Ş." -> "M" / "MI"
    final meaningful = words
        .where((w) => !_noiseTokens.contains(foldTurkish(w)))
        .toList();
    final source = meaningful.isNotEmpty ? meaningful : words;

    if (source.length == 1) {
      final single = source.first;
      final letters = _onlyLetters(single);
      if (letters.length >= 2) {
        return _toTurkishUpper(letters.substring(0, 2));
      }
      return letters.isEmpty ? '' : _toTurkishUpper(letters[0]);
    }

    final first = _firstLetter(source[0]);
    final second = _firstLetter(source[1]);
    return _toTurkishUpper('$first$second');
  }

  static String _firstLetter(String word) {
    final match = _letterCheck.firstMatch(word);
    return match?.group(0) ?? '';
  }

  static String _onlyLetters(String word) {
    return _letterCheck.allMatches(word).map((m) => m.group(0)!).join();
  }

  static bool _isGeneric(List<String> tokens, String normalizedKey) {
    if (normalizedKey.isEmpty || normalizedKey.length < 2) {
      return true;
    }
    if (tokens.every(_genericTerms.contains)) {
      return true;
    }
    if (_genericLeadingTerms.contains(tokens.first)) {
      return true;
    }
    return false;
  }
}
