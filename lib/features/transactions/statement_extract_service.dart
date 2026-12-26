import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../config/supabase_config.dart';
import '../../core/utils/merchant_normalizer.dart';

/// User-facing exception thrown when statement extraction fails.
class StatementExtractException implements Exception {
  const StatementExtractException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Summary of PII redaction returned by `/api/admin/expenses/extract`.
@immutable
class ExtractRedactionInfo {
  const ExtractRedactionInfo({
    required this.applied,
    required this.method,
    this.totalRedactions = 0,
    this.redactedRegionsCount = 0,
    this.metadataStripped = false,
  });

  final bool applied;
  final String method;
  final int totalRedactions;
  final int redactedRegionsCount;
  final bool metadataStripped;

  factory ExtractRedactionInfo.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'];
    final totalFromSummary = summary is Map
        ? (summary['totalRedactions'] as num?)?.toInt() ?? 0
        : 0;
    return ExtractRedactionInfo(
      applied: (json['applied'] as bool?) ?? false,
      method: (json['method'] as String?) ?? '',
      totalRedactions: totalFromSummary,
      redactedRegionsCount: (json['redactedRegionsCount'] as num?)?.toInt() ?? 0,
      metadataStripped: (json['metadataStripped'] as bool?) ?? false,
    );
  }
}

/// Editable draft expense produced by AI statement extraction before saving.
///
/// Supports optional `merchant_name` (or `merchantName` / `brand`) and
/// `merchant_domain` (or `merchantDomain` / `domain`) fields when returned by
/// `/api/admin/expenses/extract` to improve automatic brand logo resolution.
@immutable
class ExtractedExpenseDraft {
  const ExtractedExpenseDraft({
    required this.date,
    required this.description,
    required this.amount,
    required this.category,
    this.installment,
    this.merchantName,
    this.merchantDomain,
    this.isSelected = true,
    this.isPossibleDuplicate = false,
    this.matchedSubscriptionId,
    this.linkToSubscription = true,
  });

  final DateTime date;
  final String description;
  final double amount;
  final String category;
  final String? installment;
  final String? merchantName;
  final String? merchantDomain;
  final bool isSelected;
  final bool isPossibleDuplicate;

  /// Subscription this charge appears to pay for, if any.
  final String? matchedSubscriptionId;

  /// Whether the user keeps the suggested subscription match.
  final bool linkToSubscription;

  String? get subscriptionId =>
      linkToSubscription ? matchedSubscriptionId : null;

  ExtractedExpenseDraft copyWith({
    DateTime? date,
    String? description,
    double? amount,
    String? category,
    String? installment,
    bool clearInstallment = false,
    String? merchantName,
    String? merchantDomain,
    bool? isSelected,
    bool? isPossibleDuplicate,
    String? matchedSubscriptionId,
    bool? linkToSubscription,
  }) {
    return ExtractedExpenseDraft(
      date: date ?? this.date,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      installment: clearInstallment ? null : (installment ?? this.installment),
      merchantName: merchantName ?? this.merchantName,
      merchantDomain: merchantDomain ?? this.merchantDomain,
      isSelected: isSelected ?? this.isSelected,
      isPossibleDuplicate: isPossibleDuplicate ?? this.isPossibleDuplicate,
      matchedSubscriptionId:
          matchedSubscriptionId ?? this.matchedSubscriptionId,
      linkToSubscription: linkToSubscription ?? this.linkToSubscription,
    );
  }

  factory ExtractedExpenseDraft.fromJson(Map<String, dynamic> json) {
    final rawAmount = json['amount'];
    final amount = rawAmount is num
        ? rawAmount.toDouble().abs()
        : double.parse(rawAmount.toString()).abs();
    final installmentRaw = json['installment'] as String?;
    final installment =
        installmentRaw == null || installmentRaw.trim().isEmpty
        ? null
        : installmentRaw.trim();
    final rawMerchantName =
        (json['merchant_name'] ?? json['merchantName'] ?? json['brand'])
            as String?;
    final merchantName =
        rawMerchantName == null || rawMerchantName.trim().isEmpty
        ? null
        : rawMerchantName.trim();
    final rawMerchantDomain =
        (json['merchant_domain'] ?? json['merchantDomain'] ?? json['domain'])
            as String?;
    final merchantDomain = MerchantNormalizer.sanitizeDomain(rawMerchantDomain);

    return ExtractedExpenseDraft(
      date: DateTime.parse(json['date'] as String),
      description: (json['description'] as String).trim(),
      amount: amount,
      category: (json['category'] as String?)?.trim().isNotEmpty == true
          ? (json['category'] as String).trim()
          : 'Diğer',
      installment: installment,
      merchantName: merchantName,
      merchantDomain: merchantDomain,
    );
  }
}

/// Full parsed response from `/api/admin/expenses/extract`.
@immutable
class StatementExtractResponse {
  const StatementExtractResponse({
    required this.period,
    required this.expenses,
    this.redaction,
  });

  final String period;
  final List<ExtractedExpenseDraft> expenses;
  final ExtractRedactionInfo? redaction;
}

/// File payload picked by the user or injected by tests.
@immutable
class PickedStatementFile {
  const PickedStatementFile({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;

  bool get isImage =>
      mimeType == 'image/png' ||
      mimeType == 'image/jpeg' ||
      mimeType == 'image/webp';
}

/// Infers a supported MIME type from a file name, or `null` if unsupported.
String? inferStatementMimeType(String fileName) {
  final lower = fileName.trim().toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.xls')) return 'application/vnd.ms-excel';
  if (lower.endsWith('.xlsx')) {
    return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  }
  return null;
}

/// Abstract service contract so widget tests can fake API extraction cleanly.
abstract class StatementExtractService {
  Future<StatementExtractResponse> extract({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? customRedactTerms,
    int redactedRegionsCount = 0,
  });
}

/// Real HTTP multipart client for `https://kuyucu.dev/api/admin/expenses/extract`.
class HttpStatementExtractService implements StatementExtractService {
  HttpStatementExtractService({
    required this._getAccessToken,
    http.Client? httpClient,
    String? endpointUrl,
  }) : _httpClient = httpClient ?? http.Client(),
       _endpointUrl = endpointUrl ?? SupabaseConfig.extractApiUrl;

  final String? Function() _getAccessToken;
  final http.Client _httpClient;
  final String _endpointUrl;

  @override
  Future<StatementExtractResponse> extract({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? customRedactTerms,
    int redactedRegionsCount = 0,
  }) async {
    final token = _getAccessToken()?.trim();
    if (token == null || token.isEmpty) {
      throw const StatementExtractException(
        'Oturum bulunamadı. Lütfen tekrar giriş yapın.',
        statusCode: 401,
      );
    }

    if (bytes.length > SupabaseConfig.maxExtractFileSizeBytes) {
      throw const StatementExtractException(
        'Dosya boyutu 20 MB sınırını aşıyor.',
        statusCode: 400,
      );
    }

    final request = http.MultipartRequest('POST', Uri.parse(_endpointUrl));
    request.headers['Authorization'] = 'Bearer $token';
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
        contentType: MediaType.parse(mimeType),
      ),
    );

    final trimmedTerms = customRedactTerms?.trim();
    if (trimmedTerms != null && trimmedTerms.isNotEmpty) {
      request.fields['customRedactTerms'] = trimmedTerms;
    }
    if (redactedRegionsCount > 0) {
      request.fields['redactedRegionsCount'] = '$redactedRegionsCount';
    }

    http.Response response;
    try {
      final streamed = await _httpClient
          .send(request)
          .timeout(const Duration(seconds: 90));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const StatementExtractException(
        'Sunucu yanıt süresi doldu. Lütfen tekrar deneyin.',
      );
    } catch (error) {
      throw StatementExtractException(
        'Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edin. ($error)',
      );
    }

    Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      decoded = raw is Map<String, dynamic> ? raw : const {};
    } catch (_) {
      decoded = const {};
    }

    if (response.statusCode != 200) {
      final serverError = decoded['error'] as String?;
      if (response.statusCode == 401) {
        throw const StatementExtractException(
          'Oturum süresi doldu veya admin yetkisi doğrulanamadı.',
          statusCode: 401,
        );
      }
      throw StatementExtractException(
        serverError ?? 'Ekstre ayrıştırılamadı (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      throw const StatementExtractException(
        'Sunucudan beklenmeyen bir yanıt alındı.',
      );
    }

    final rawExpenses = data['expenses'];
    final drafts = <ExtractedExpenseDraft>[];
    if (rawExpenses is List) {
      for (final item in rawExpenses) {
        if (item is Map) {
          drafts.add(
            ExtractedExpenseDraft.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawRedaction = decoded['redaction'];
    final redaction = rawRedaction is Map
        ? ExtractRedactionInfo.fromJson(
            Map<String, dynamic>.from(rawRedaction),
          )
        : null;

    return StatementExtractResponse(
      period: (data['period'] as String?) ?? '',
      expenses: drafts,
      redaction: redaction,
    );
  }
}
