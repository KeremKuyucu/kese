import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';

/// Deterministic Turkish test fixtures relative to [referenceDate].
/// Used exclusively inside `test/` — never imported by `lib/`.
abstract final class TestFixtures {
  static DateTime _dayInOffsetMonth(
    DateTime referenceDate,
    int monthOffset,
    int preferredDay,
  ) {
    final totalMonths =
        (referenceDate.year * 12 + (referenceDate.month - 1)) + monthOffset;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final lastDay = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = preferredDay.clamp(1, lastDay);
    return DateTime(targetYear, targetMonth, clampedDay);
  }

  static List<Expense> expenses(DateTime referenceDate) {
    final now = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
      12,
    );
    final currentDay = referenceDate.day;

    Expense build({
      required String id,
      required int monthOffset,
      required int day,
      required String description,
      required double amount,
      required String category,
      String? installment,
      DateTime? deletedAt,
    }) {
      final date = _dayInOffsetMonth(referenceDate, monthOffset, day);
      final stamp = DateTime(date.year, date.month, date.day, 14, 30);
      return Expense(
        id: id,
        date: date,
        description: description,
        amount: amount,
        currency: 'TRY',
        category: category,
        installment: installment,
        createdAt: stamp,
        updatedAt: deletedAt ?? stamp,
        deletedAt: deletedAt,
        isSynced: true,
      );
    }

    return [
      build(
        id: '11111111-1111-4111-8111-000000000001',
        monthOffset: 0,
        day: currentDay,
        description: 'Migros Haftalık Market',
        amount: 1485.40,
        category: 'Pazar / Market',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000002',
        monthOffset: 0,
        day: currentDay,
        description: 'Kahve Dünyası',
        amount: 215.00,
        category: 'Yeme-İçme',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000003',
        monthOffset: 0,
        day: (currentDay - 1).clamp(1, 28),
        description: 'MediaMarkt Kulaklık',
        amount: 1250.00,
        category: 'Teknoloji',
        installment: '3/6',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000004',
        monthOffset: 0,
        day: (currentDay - 2).clamp(1, 28),
        description: 'Yemeksepeti Sipariş',
        amount: 428.50,
        category: 'Yeme-İçme',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000005',
        monthOffset: 0,
        day: (currentDay - 4).clamp(1, 28),
        description: 'İstanbulkart Aylık Abonman',
        amount: 1570.00,
        category: 'Ulaşım',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000006',
        monthOffset: 0,
        day: (currentDay - 6).clamp(1, 28),
        description: 'Trendyol Kışlık Mont',
        amount: 960.00,
        category: 'Alışveriş',
        installment: '2/4',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000007',
        monthOffset: 0,
        day: (currentDay - 8).clamp(1, 28),
        description: 'İSKİ Su Faturası',
        amount: 342.75,
        category: 'Faturalar',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000008',
        monthOffset: 0,
        day: (currentDay - 10).clamp(1, 28),
        description: 'Turkcell Mobil Fatura',
        amount: 519.90,
        category: 'Faturalar',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000009',
        monthOffset: 0,
        day: (currentDay - 12).clamp(1, 28),
        description: 'Kitapyurdu Teknik Kitaplar',
        amount: 640.00,
        category: 'Eğitim',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000010',
        monthOffset: 0,
        day: (currentDay - 14).clamp(1, 28),
        description: 'Eczane Vitamin & İlaç',
        amount: 495.20,
        category: 'Sağlık',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000011',
        monthOffset: -1,
        day: 25,
        description: 'BİM Market Alışverişi',
        amount: 920.30,
        category: 'Pazar / Market',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000012',
        monthOffset: -1,
        day: 21,
        description: 'Kadıköy Restoran Akşam Yemeği',
        amount: 1350.00,
        category: 'Yeme-İçme',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000013',
        monthOffset: -1,
        day: 16,
        description: 'MediaMarkt Kulaklık',
        amount: 1250.00,
        category: 'Teknoloji',
        installment: '2/6',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000014',
        monthOffset: -1,
        day: 10,
        description: 'Elektrik Faturası (CK)',
        amount: 685.40,
        category: 'Faturalar',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000015',
        monthOffset: -1,
        day: 5,
        description: 'Sinema & Bilet',
        amount: 460.00,
        category: 'Eğlence',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000016',
        monthOffset: -2,
        day: 22,
        description: 'Getir Büyük Sepet',
        amount: 1120.80,
        category: 'Pazar / Market',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000017',
        monthOffset: -2,
        day: 15,
        description: 'MediaMarkt Kulaklık',
        amount: 1250.00,
        category: 'Teknoloji',
        installment: '1/6',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000018',
        monthOffset: -2,
        day: 7,
        description: 'Türk Telekom Fiber',
        amount: 499.00,
        category: 'Faturalar',
      ),
      build(
        id: '11111111-1111-4111-8111-000000000099',
        monthOffset: 0,
        day: currentDay,
        description: 'Silinmiş Test Harcaması',
        amount: 9999.00,
        category: 'Diğer',
        deletedAt: now,
      ),
    ];
  }

  static List<Subscription> subscriptions(DateTime referenceDate) {
    final baseDay = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );
    final stamp = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
      10,
    );

    return [
      Subscription(
        id: '22222222-2222-4222-8222-000000000001',
        name: 'Spotify',
        category: 'Medya & Eğlence',
        price: 59.99,
        currency: 'TRY',
        billingCycle: BillingCycle.monthly,
        renewalDate: baseDay.add(const Duration(days: 1)),
        status: SubscriptionStatus.active,
        paymentMethod: 'İş Bankası Dijital',
        autoRenew: true,
        url: 'https://spotify.com',
        notes: 'Bireysel plan',
        createdAt: stamp.subtract(const Duration(days: 180)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Subscription(
        id: '22222222-2222-4222-8222-000000000002',
        name: 'Amazon Prime',
        category: 'Medya & Eğlence',
        price: 69.90,
        currency: 'TRY',
        billingCycle: BillingCycle.monthly,
        renewalDate: baseDay.add(const Duration(days: 3)),
        status: SubscriptionStatus.cancelled,
        paymentMethod: 'İş Bankası Dijital',
        autoRenew: false,
        url: 'https://amazon.com.tr/prime',
        notes: 'İptal edildi, tekrar değerlendirilebilir',
        createdAt: stamp.subtract(const Duration(days: 240)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Subscription(
        id: '22222222-2222-4222-8222-000000000003',
        name: 'Google AI Pro',
        category: 'Yapay Zeka (AI)',
        price: 217.99,
        currency: 'TRY',
        billingCycle: BillingCycle.monthly,
        renewalDate: baseDay.add(const Duration(days: 24)),
        status: SubscriptionStatus.active,
        paymentMethod: 'Papara',
        autoRenew: true,
        url: 'https://one.google.com',
        notes: 'Geliştirici ve AI araçları',
        createdAt: stamp.subtract(const Duration(days: 120)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Subscription(
        id: '22222222-2222-4222-8222-000000000004',
        name: 'Proton Pass Plus',
        category: 'SaaS & Hizmet',
        price: 1366.00,
        currency: 'TRY',
        billingCycle: BillingCycle.yearly,
        renewalDate: baseDay.add(const Duration(days: 362)),
        status: SubscriptionStatus.active,
        paymentMethod: 'Enpara Kredi Kartı',
        autoRenew: true,
        url: 'https://proton.me/pass',
        notes: 'Yıllık şifre yöneticisi aboneliği',
        createdAt: stamp.subtract(const Duration(days: 300)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Subscription(
        id: '22222222-2222-4222-8222-000000000005',
        name: 'YouTube Premium',
        category: 'Medya & Eğlence',
        price: 79.99,
        currency: 'TRY',
        billingCycle: BillingCycle.monthly,
        renewalDate: baseDay.add(const Duration(days: 5)),
        status: SubscriptionStatus.paused,
        paymentMethod: 'Garanti Bonus',
        autoRenew: false,
        notes: '1 aylığına duraklatıldı',
        createdAt: stamp.subtract(const Duration(days: 90)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Subscription(
        id: '22222222-2222-4222-8222-000000000099',
        name: 'Silinmiş Test Aboneliği',
        category: 'other',
        price: 499.00,
        currency: 'TRY',
        billingCycle: BillingCycle.monthly,
        renewalDate: baseDay.add(const Duration(days: 2)),
        status: SubscriptionStatus.active,
        createdAt: stamp.subtract(const Duration(days: 60)),
        updatedAt: stamp,
        deletedAt: stamp,
        isSynced: true,
      ),
    ];
  }

  static List<CpiIndex> cpiIndices(DateTime referenceDate) {
    final result = <CpiIndex>[];
    var value = 2150.00;
    for (var offset = -17; offset <= 0; offset++) {
      final date = _dayInOffsetMonth(referenceDate, offset, 1);
      final year = date.year.toString().padLeft(4, '0');
      final month = date.month.toString().padLeft(2, '0');
      final drift = 1.022 + ((offset.abs() % 4) * 0.003);
      if (offset > -17) {
        value = double.parse((value * drift).toStringAsFixed(2));
      }
      result.add(CpiIndex(period: '$year-$month', indexValue: value));
    }
    return result;
  }

  static List<Budget> budgets(DateTime referenceDate) {
    final monthStart = DateTime(referenceDate.year, referenceDate.month, 1);
    final stamp = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
      9,
    );

    return [
      Budget(
        id: '33333333-3333-4333-8333-000000000001',
        name: 'Aylık Genel Bütçe',
        budgetType: BudgetType.expense,
        amountLimit: 25000.00,
        currency: 'TRY',
        periodType: BudgetPeriodType.monthly,
        startDate: monthStart,
        categoryFilterMode: CategoryFilterMode.all,
        categories: const [],
        colorHex: '#4FC3F7',
        createdAt: stamp.subtract(const Duration(days: 60)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Budget(
        id: '33333333-3333-4333-8333-000000000002',
        name: 'Yeme-İçme & Market',
        budgetType: BudgetType.expense,
        amountLimit: 8000.00,
        currency: 'TRY',
        periodType: BudgetPeriodType.monthly,
        startDate: monthStart,
        categoryFilterMode: CategoryFilterMode.include,
        categories: const ['Yeme-İçme', 'Pazar / Market'],
        colorHex: '#66BB6A',
        createdAt: stamp.subtract(const Duration(days: 45)),
        updatedAt: stamp,
        isSynced: true,
      ),
      Budget(
        id: '33333333-3333-4333-8333-000000000003',
        name: 'Acil Durum Fonu',
        budgetType: BudgetType.savings,
        amountLimit: 10000.00,
        currency: 'TRY',
        periodType: BudgetPeriodType.yearly,
        startDate: monthStart,
        categoryFilterMode: CategoryFilterMode.exclude,
        categories: const ['Faturalar'],
        colorHex: '#26A69A',
        createdAt: stamp.subtract(const Duration(days: 30)),
        updatedAt: stamp,
        isSynced: true,
      ),
    ];
  }
}
