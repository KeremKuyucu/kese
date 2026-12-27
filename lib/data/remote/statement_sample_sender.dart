import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/auth_providers.dart';
import '../../features/transactions/statement_reader/statement_sample.dart';

/// Sends censored statement layouts, so that more banks can be supported.
abstract class StatementSampleSender {
  Future<void> send({
    required String bankName,
    required StatementSample sample,
  });
}

class SupabaseStatementSampleSender implements StatementSampleSender {
  const SupabaseStatementSampleSender(this._client);

  final SupabaseClient _client;

  @override
  Future<void> send({
    required String bankName,
    required StatementSample sample,
  }) async {
    await _client.from('statement_samples').insert({
      'bank_name': bankName,
      'file_type': sample.fileType,
      'content': [for (final row in sample.rows) row.toJson()],
    });
  }
}

final statementSampleSenderProvider = Provider<StatementSampleSender>(
  (ref) => SupabaseStatementSampleSender(ref.watch(supabaseClientProvider)),
);
