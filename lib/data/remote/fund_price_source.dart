import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/fund_price.dart';

/// Where fund prices come from.
abstract class FundPriceSource {
  /// Prices of [code] from [since] at the latest until today, oldest first.
  /// Empty when the fund is not known.
  ///
  /// Throws when the prices could not be had.
  Future<List<FundPrice>> fetchPrices(String code, {required DateTime since});
}

/// TEFAS, the public fund platform. This address is not officially documented,
/// so nothing in an answer is taken for granted.
class TefasPriceSource implements FundPriceSource {
  TefasPriceSource({
    http.Client? httpClient,
    DateTime Function()? clock,
    Future<void> Function(Duration duration)? wait,
  }) : _httpClient = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now,
       _wait = wait ?? Future<void>.delayed;

  final http.Client _httpClient;
  final DateTime Function() _clock;
  final Future<void> Function(Duration duration) _wait;

  static final Uri _address = Uri.parse(
    'https://www.tefas.gov.tr/api/funds/fonFiyatBilgiGetir',
  );
  static const Duration _timeout = Duration(seconds: 20);

  /// How far back an answer may reach, in months.
  static const List<int> _periods = [1, 12, 60];

  /// TEFAS allows this many requests a minute.
  static const int _maxPerMinute = 6;
  static const Duration _minute = Duration(minutes: 1);

  final List<DateTime> _sentAt = [];
  Future<void> _turn = Future<void>.value();

  /// Completes when the next request may be sent.
  Future<void> _waitForTurn() => _turn = _turn.then((_) async {
    final now = _clock();
    _sentAt.removeWhere((time) => now.difference(time).abs() >= _minute);
    if (_sentAt.length >= _maxPerMinute) {
      await _wait(_minute - now.difference(_sentAt.first).abs());
      _sentAt.removeAt(0);
    }
    _sentAt.add(_clock());
  });

  @override
  Future<List<FundPrice>> fetchPrices(
    String code, {
    required DateTime since,
  }) async {
    final now = _clock();
    final period = _periods.firstWhere(
      (months) =>
          DateTime(now.year, now.month - months, now.day).isBefore(since),
      orElse: () => _periods.last,
    );
    await _waitForTurn();
    final response = await _httpClient
        .post(
          _address,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'fonKodu': code, 'dil': 'TR', 'periyod': period}),
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('TEFAS HTTP ${response.statusCode}', _address);
    }
    return _parse(code, utf8.decode(response.bodyBytes));
  }

  static List<FundPrice> _parse(String code, String body) {
    final json = jsonDecode(body);
    if (json is! Map<String, dynamic> || json['errorCode'] != null) {
      throw FormatException('TEFAS: ${json is Map ? json['errorMessage'] : ''}');
    }
    final rows = json['resultList'];
    if (rows is! List) throw const FormatException('TEFAS: resultList yok');
    return [
      for (final row in rows)
        if (row case {
          'fonKodu': final String rowCode,
          'tarih': final String day,
          'fiyat': final num price,
        } when rowCode == code && price > 0 && price.isFinite)
          if (DateTime.tryParse(day) case final date?)
            FundPrice(
              code: code,
              date: DateTime(date.year, date.month, date.day),
              price: price.toDouble(),
            ),
    ]..sort((a, b) => a.date.compareTo(b.date));
  }
}
