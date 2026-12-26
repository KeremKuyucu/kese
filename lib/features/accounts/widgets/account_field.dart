import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/account.dart';

const String _lastAccountKey = 'last_account_id';

/// Account chosen for the previous record; most people pay from the same one.
String? lastUsedAccountId(WidgetRef ref) {
  final id = ref.read(sharedPreferencesProvider)?.getString(_lastAccountKey);
  final accounts = ref.read(accountsStreamProvider).value ?? const [];
  return accounts.any((a) => a.id == id) ? id : null;
}

/// Picks the bank account a record belongs to. Empty without any account.
class AccountField extends ConsumerWidget {
  const AccountField({
    super.key,
    required this.label,
    required this.accountId,
    required this.onChanged,
  });

  final String label;
  final String? accountId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = [
      for (final account
          in ref.watch(accountsStreamProvider).value ?? const <Account>[])
        if (account.kind == AccountKind.bank) account,
    ];
    if (accounts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String?>(
        initialValue: accounts.any((a) => a.id == accountId) ? accountId : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.account_balance_outlined),
        ),
        items: [
          const DropdownMenuItem(child: Text('Hesap seçilmedi')),
          for (final account in accounts)
            DropdownMenuItem(
              value: account.id,
              child: Text(account.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) {
          AppHaptics.selection();
          final prefs = ref.read(sharedPreferencesProvider);
          value == null
              ? prefs?.remove(_lastAccountKey)
              : prefs?.setString(_lastAccountKey, value);
          onChanged(value);
        },
      ),
    );
  }
}
