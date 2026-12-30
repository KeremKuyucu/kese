import 'package:flutter/foundation.dart';

import '../../data/remote/fund_price_source.dart';
import '../../domain/repositories/fund_price_repository.dart';

/// Asks for each fund's price once a day and keeps the last known one.
class FundPriceService {
  FundPriceService({
    required this._source,
    required this._repository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final FundPriceSource _source;
  final FundPriceRepository _repository;
  final DateTime Function() _clock;

  /// How long to leave TEFAS alone after it gave no price.
  static const Duration _retryAfter = Duration(hours: 1);

  Future<void> _queue = Future<void>.value();

  /// Updates the prices of [codes] that were not updated today. Never throws:
  /// without a new price the last known one stays.
  Future<void> refresh(Set<String> codes) =>
      // One after another, so nothing is asked for twice.
      _queue = _queue.then((_) => _refresh(codes)).catchError((Object error) {
        debugPrint('Fon fiyatları güncellenemedi: $error');
      });

  Future<void> _refresh(Set<String> codes) async {
    if (codes.isEmpty) return;
    final checks = await _repository.getChecks();
    for (final code in codes) {
      final now = _clock();
      if (!_isDue(checks[code], now)) continue;
      try {
        final prices = await _source.fetchPrices(code, since: now);
        if (prices.isEmpty) throw StateError('fiyat yok');
        await _repository.savePrice(prices.last, fetchedAt: _clock());
      } catch (error) {
        debugPrint('$code fiyatı alınamadı: $error');
        await _repository.noteFailure(code, attemptedAt: _clock());
      }
    }
  }

  static bool _isDue(FundPriceCheck? check, DateTime now) {
    if (check == null) return true;
    final fetchedAt = check.fetchedAt?.toLocal();
    if (fetchedAt != null &&
        DateTime(fetchedAt.year, fetchedAt.month, fetchedAt.day) ==
            DateTime(now.year, now.month, now.day)) {
      return false;
    }
    final hasFailed =
        fetchedAt == null || check.attemptedAt.isAfter(fetchedAt);
    return !hasFailed || now.difference(check.attemptedAt).abs() >= _retryAfter;
  }
}
