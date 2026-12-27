import 'package:material_ui/material_ui.dart';

/// Immutable metadata describing an expense or subscription category.
@immutable
class CategoryMeta {
  const CategoryMeta({
    required this.key,
    required this.label,
    required this.icon,
    required this.color,
    this.groups = const [],
  });

  final String key;
  final String label;
  final IconData icon;
  final Color color;

  /// Names of the narrower groups inside this category.
  final List<String> groups;
}

/// Standard expense categories aligned with Turkish finance tracking.
abstract final class ExpenseCategories {
  /// Group of money sent to people, whose names must not leave the device.
  static const String toPerson = 'Kişiye Transfer';

  static const List<CategoryMeta> all = [
    CategoryMeta(
      key: 'Yeme-İçme',
      label: 'Yeme-İçme',
      icon: Icons.restaurant_rounded,
      color: Color(0xFFFF8A65),
      groups: ['Restoran', 'Kafe', 'Fırın & Pastane', 'Paket Sipariş'],
    ),
    CategoryMeta(
      key: 'Market',
      label: 'Pazar / Market',
      icon: Icons.shopping_basket_rounded,
      color: Color(0xFF2E7D32),
      groups: ['Süpermarket', 'Bakkal', 'Manav & Kasap', 'Kuruyemiş'],
    ),
    CategoryMeta(
      key: 'Giyim',
      label: 'Giyim',
      icon: Icons.checkroom_rounded,
      color: Color(0xFFEC407A),
    ),
    CategoryMeta(
      key: 'Ulaşım',
      label: 'Ulaşım',
      icon: Icons.directions_transit_rounded,
      color: Color(0xFFC0CA33),
      groups: ['Toplu Taşıma', 'Taksi', 'Akaryakıt'],
    ),
    CategoryMeta(
      key: 'Alışveriş',
      label: 'Alışveriş',
      icon: Icons.shopping_bag_rounded,
      color: Color(0xFFC2185B),
    ),
    CategoryMeta(
      key: 'Fatura',
      label: 'Faturalar',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFFEF6C00),
      groups: ['İnternet', 'Telefon', 'Elektrik, Su, Gaz'],
    ),
    CategoryMeta(
      key: 'Ev & Kira',
      label: 'Ev & Kira',
      icon: Icons.home_rounded,
      color: Color(0xFF5C6BC0),
    ),
    CategoryMeta(
      key: 'Sağlık',
      label: 'Sağlık',
      icon: Icons.medical_services_rounded,
      color: Color(0xFFE53935),
      groups: ['Eczane', 'Hastane'],
    ),
    CategoryMeta(
      key: 'Kişisel Bakım',
      label: 'Kişisel Bakım',
      icon: Icons.spa_rounded,
      color: Color(0xFFAB47BC),
    ),
    CategoryMeta(
      key: 'Eğlence',
      label: 'Eğlence',
      icon: Icons.movie_rounded,
      color: Color(0xFF8E24AA),
      groups: ['Müzik', 'Oyun', 'Film & Video'],
    ),
    CategoryMeta(
      key: 'Spor',
      label: 'Spor',
      icon: Icons.fitness_center_rounded,
      color: Color(0xFF26A69A),
    ),
    CategoryMeta(
      key: 'Teknoloji',
      label: 'Teknoloji',
      icon: Icons.devices_rounded,
      color: Color(0xFF00ACC1),
      groups: ['Yapay Zeka', 'Yazılım & Bulut', 'Elektronik'],
    ),
    CategoryMeta(
      key: 'Seyahat',
      label: 'Seyahat',
      icon: Icons.flight_rounded,
      color: Color(0xFF29B6F6),
    ),
    CategoryMeta(
      key: 'Eğitim',
      label: 'Eğitim',
      icon: Icons.school_rounded,
      color: Color(0xFF3949AB),
      groups: ['Sınav & Harç', 'Kırtasiye & Kitap', 'Kurs'],
    ),
    CategoryMeta(
      key: 'Finans',
      label: 'Finans',
      icon: Icons.account_balance_outlined,
      color: Color(0xFF8D9EFF),
      groups: [
        toPerson,
        'Hesaba Yükleme',
        'Yatırım',
        'Nakit Çekim',
        'Ücret & Vergi',
      ],
    ),
    CategoryMeta(
      key: 'Diğer',
      label: 'Diğer',
      icon: Icons.category_rounded,
      color: Color(0xFF78909C),
    ),
  ];

  static String _normalize(String input) {
    return input
        .trim()
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .toLowerCase();
  }

  static final Map<String, CategoryMeta> _byKey = {
    for (final meta in all) _normalize(meta.key): meta,
  };

  /// Returns metadata for [key], matching exact keys and common Turkish
  /// category names before falling back to `Diğer`.
  static CategoryMeta fromKey(String key) {
    final normalized = _normalize(key);
    final exact = _byKey[normalized];
    if (exact != null) {
      return exact;
    }

    if (normalized.contains('giyim') ||
        normalized.contains('kıyafet') ||
        normalized.contains('moda') ||
        normalized.contains('ayakkabı')) {
      return _byKey['giyim']!;
    }
    if (normalized.contains('market') ||
        normalized.contains('pazar') ||
        normalized.contains('bakkal') ||
        normalized.contains('süpermarket')) {
      return _byKey['market']!;
    }
    if (normalized.contains('yemek') ||
        normalized.contains('yeme') ||
        normalized.contains('kafe') ||
        normalized.contains('kahve') ||
        normalized.contains('restoran') ||
        normalized.contains('gıda')) {
      return _byKey['yeme-içme']!;
    }
    if (normalized.contains('ulaşım') ||
        normalized.contains('taksi') ||
        normalized.contains('yakıt') ||
        normalized.contains('akaryakıt') ||
        normalized.contains('otobüs') ||
        normalized.contains('metro') ||
        normalized.contains('araç')) {
      return _byKey['ulaşım']!;
    }
    if (normalized.contains('fatura') ||
        normalized.contains('elektrik') ||
        normalized.contains('doğalgaz') ||
        normalized.contains('internet') ||
        normalized.contains('telefon') ||
        normalized.contains('abonelik')) {
      return _byKey['fatura']!;
    }
    if (normalized.contains('kira') ||
        normalized.contains('ev') ||
        normalized.contains('aidat') ||
        normalized.contains('mobilya')) {
      return _byKey['ev & kira']!;
    }
    if (normalized.contains('sağlık') ||
        normalized.contains('eczane') ||
        normalized.contains('hastane') ||
        normalized.contains('doktor') ||
        normalized.contains('ilaç')) {
      return _byKey['sağlık']!;
    }
    if (normalized.contains('bakım') ||
        normalized.contains('kozmetik') ||
        normalized.contains('kuaför') ||
        normalized.contains('berber')) {
      return _byKey['kişisel bakım']!;
    }
    if (normalized.contains('spor') ||
        normalized.contains('fitness') ||
        normalized.contains('gym')) {
      return _byKey['spor']!;
    }
    if (normalized.contains('teknoloji') ||
        normalized.contains('elektronik') ||
        normalized.contains('yazılım') ||
        normalized.contains('bilgisayar')) {
      return _byKey['teknoloji']!;
    }
    if (normalized.contains('seyahat') ||
        normalized.contains('tatil') ||
        normalized.contains('otel') ||
        normalized.contains('uçak')) {
      return _byKey['seyahat']!;
    }
    if (normalized.contains('eğitim') ||
        normalized.contains('kitap') ||
        normalized.contains('kurs') ||
        normalized.contains('okul')) {
      return _byKey['eğitim']!;
    }
    if (normalized.contains('eğlence') ||
        normalized.contains('sinema') ||
        normalized.contains('oyun') ||
        normalized.contains('konser')) {
      return _byKey['eğlence']!;
    }
    if (normalized.contains('alışveriş')) {
      return _byKey['alışveriş']!;
    }
    return all.last;
  }
}

/// Standard subscription categories matching the web reference panel.
abstract final class SubscriptionCategories {
  static const List<CategoryMeta> all = [
    CategoryMeta(
      key: 'Medya & Eğlence',
      label: 'Medya & Eğlence',
      icon: Icons.music_note_rounded,
      color: Color(0xFFE11D48),
    ),
    CategoryMeta(
      key: 'Yapay Zeka (AI)',
      label: 'Yapay Zeka (AI)',
      icon: Icons.smart_toy_rounded,
      color: Color(0xFFF43F5E),
    ),
    CategoryMeta(
      key: 'SaaS & Hizmet',
      label: 'SaaS & Hizmet',
      icon: Icons.cloud_outlined,
      color: Color(0xFF0EA5E9),
    ),
    CategoryMeta(
      key: 'Bulut & Sunucu',
      label: 'Bulut & Sunucu',
      icon: Icons.dns_rounded,
      color: Color(0xFF6366F1),
    ),
    CategoryMeta(
      key: 'Alan Adı',
      label: 'Alan Adı',
      icon: Icons.language_rounded,
      color: Color(0xFF10B981),
    ),
    CategoryMeta(
      key: 'Oyun',
      label: 'Oyun',
      icon: Icons.sports_esports_rounded,
      color: Color(0xFFA855F7),
    ),
    CategoryMeta(
      key: 'Eğitim',
      label: 'Eğitim',
      icon: Icons.menu_book_rounded,
      color: Color(0xFFF59E0B),
    ),
    CategoryMeta(
      key: 'other',
      label: 'Diğer',
      icon: Icons.subscriptions_rounded,
      color: Color(0xFF64748B),
    ),
  ];

  static String _normalize(String input) {
    return input
        .trim()
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .replaceAll('ı', 'i')
        .toLowerCase();
  }

  static final Map<String, CategoryMeta> _byKey = {
    for (final meta in all) _normalize(meta.key): meta,
    'diğer': all.last,
    'diger': all.last,
    'media': all[0],
    'entertainment': all[0],
    'streaming': all[0],
    'music': all[0],
    'medya': all[0],
    'eğlence': all[0],
    'eglence': all[0],
    'ai': all[1],
    'yapay zeka': all[1],
    'saas': all[2],
    'productivity': all[2],
    'service': all[2],
    'cloud': all[3],
    'server': all[3],
    'hosting': all[3],
    'bulut': all[3],
    'domain': all[4],
    'alan adi': all[4],
    'gaming': all[5],
    'game': all[5],
    'oyun': all[5],
    'education': all[6],
    'eğitim': all[6],
    'egitim': all[6],
  };

  static const CategoryMeta _spotifyMeta = CategoryMeta(
    key: 'Medya & Eğlence',
    label: 'Medya & Eğlence',
    icon: Icons.music_note_rounded,
    color: Color(0xFF1DB954),
  );

  static const CategoryMeta _primeMeta = CategoryMeta(
    key: 'Medya & Eğlence',
    label: 'Medya & Eğlence',
    icon: Icons.play_circle_outline_rounded,
    color: Color(0xFF38BDF8),
  );

  static const CategoryMeta _streamingMeta = CategoryMeta(
    key: 'Medya & Eğlence',
    label: 'Medya & Eğlence',
    icon: Icons.movie_rounded,
    color: Color(0xFFE11D48),
  );

  /// Returns metadata for [key], falling back to `Diğer` when unknown.
  static CategoryMeta fromKey(String key) {
    final normalized = _normalize(key);
    final exact = _byKey[normalized];
    if (exact != null) {
      return exact;
    }
    if (normalized.contains('medya') ||
        normalized.contains('eğlence') ||
        normalized.contains('music') ||
        normalized.contains('stream')) {
      return all[0];
    }
    if (normalized.contains('yapay zeka') || normalized.contains('ai')) {
      return all[1];
    }
    if (normalized.contains('saas') || normalized.contains('hizmet')) {
      return all[2];
    }
    if (normalized.contains('bulut') || normalized.contains('sunucu')) {
      return all[3];
    }
    if (normalized.contains('alan adi') || normalized.contains('domain')) {
      return all[4];
    }
    if (normalized.contains('oyun') || normalized.contains('gam')) {
      return all[5];
    }
    if (normalized.contains('eğitim') || normalized.contains('educat')) {
      return all[6];
    }
    return all.last;
  }

  /// Resolves metadata using [category] first, and when the category is
  /// `'other'`/`'Diğer'` or unknown, inspects [serviceName] for known services.
  static CategoryMeta resolve({
    required String category,
    String? serviceName,
  }) {
    final direct = fromKey(category);
    if (direct.key != 'other') {
      return direct;
    }
    final name = serviceName == null ? '' : _normalize(serviceName);
    if (name.isEmpty) {
      return direct;
    }
    if (name.contains('spotify')) {
      return _spotifyMeta;
    }
    if (_matchesAny(name, const [
      'apple music',
      'deezer',
      'tidal',
      'soundcloud',
    ])) {
      return all[0];
    }
    if (_matchesAny(name, const ['prime', 'amazon'])) {
      return _primeMeta;
    }
    if (_matchesAny(name, const [
      'netflix',
      'disney',
      'blutv',
      'exxen',
      'gain',
      'mubi',
      'hbo',
      'max',
      'youtube',
      'twitch',
    ])) {
      return _streamingMeta;
    }
    if (_matchesAny(name, const [
      'google ai',
      'gemini',
      'chatgpt',
      'openai',
      'claude',
      'anthropic',
      'copilot',
      'cursor',
      'midjourney',
      'perplexity',
      'grok',
    ])) {
      return all[1];
    }
    if (_matchesAny(name, const [
      'proton',
      '1password',
      'bitwarden',
      'notion',
      'figma',
      'adobe',
      'microsoft',
      'office',
      'google one',
      'icloud',
      'dropbox',
      'canva',
      'slack',
      'linear',
      'github',
    ])) {
      return all[2];
    }
    if (_matchesAny(name, const [
      'aws',
      'azure',
      'gcp',
      'digitalocean',
      'hetzner',
      'vercel',
      'cloudflare',
      'supabase',
      'railway',
      'fly.io',
      'netlify',
    ])) {
      return all[3];
    }
    if (_matchesAny(name, const [
      'domain',
      '.com',
      '.dev',
      '.net',
      '.io',
      'namecheap',
      'godaddy',
      'porkbun',
    ])) {
      return all[4];
    }
    if (_matchesAny(name, const [
      'xbox',
      'playstation',
      'ps plus',
      'steam',
      'ea play',
      'nintendo',
      'game pass',
    ])) {
      return all[5];
    }
    if (_matchesAny(name, const [
      'udemy',
      'coursera',
      'duolingo',
      'skillshare',
      'masterclass',
      'brilliant',
    ])) {
      return all[6];
    }
    return all.last;
  }

  static bool _matchesAny(String input, List<String> terms) {
    for (final term in terms) {
      if (input.contains(term)) {
        return true;
      }
    }
    return false;
  }
}

/// Curated budget accent colors inspired by Cashew.
abstract final class BudgetPalette {
  static const List<String> hexColors = [
    '#4FC3F7',
    '#66BB6A',
    '#26A69A',
    '#26C6DA',
    '#42A5F5',
    '#7E57C2',
    '#EC407A',
    '#EF5350',
    '#FFA726',
  ];

  static List<Color> get colors => [
    for (final hex in hexColors) colorFromHex(hex),
  ];

  /// Parses `#RRGGBB` or `RRGGBB` into a [Color]. Falls back to accent blue.
  static Color colorFromHex(String hex) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) {
        return Color(value);
      }
    } else if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) {
        return Color(value);
      }
    }
    return const Color(0xFF9BB0F8);
  }
}

/// Income sources matching `public.incomes.category`.
abstract final class IncomeCategories {
  /// Money back from a purchase; lowers the spending instead of being income.
  static const String refund = 'İade';

  static const List<CategoryMeta> all = [
    CategoryMeta(
      key: 'Maaş',
      label: 'Maaş',
      icon: Icons.payments_outlined,
      color: Color(0xFF26A69A),
    ),
    CategoryMeta(
      key: 'Burs',
      label: 'Burs / KYK',
      icon: Icons.school_rounded,
      color: Color(0xFF5C6BC0),
    ),
    CategoryMeta(
      key: 'Ek İş',
      label: 'Ek İş',
      icon: Icons.work_outline_rounded,
      color: Color(0xFF42A5F5),
    ),
    CategoryMeta(
      key: 'Aile Desteği',
      label: 'Aile Desteği',
      icon: Icons.volunteer_activism_outlined,
      color: Color(0xFFEC407A),
    ),
    CategoryMeta(
      key: 'Yatırım',
      label: 'Yatırım',
      icon: Icons.trending_up_rounded,
      color: Color(0xFFFFA726),
    ),
    CategoryMeta(
      key: refund,
      label: 'İade',
      icon: Icons.undo_rounded,
      color: Color(0xFFAB47BC),
    ),
    CategoryMeta(
      key: 'Diğer',
      label: 'Diğer',
      icon: Icons.category_rounded,
      color: Color(0xFF78909C),
    ),
  ];

  static CategoryMeta fromKey(String key) {
    return all.firstWhere((meta) => meta.key == key, orElse: () => all.last);
  }

  /// Sources that usually arrive every month.
  static bool isUsuallyMonthly(String key) => key == 'Maaş' || key == 'Burs';
}
