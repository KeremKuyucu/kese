import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/account.dart';
import '../../funds/widgets/fund_holding_tile.dart';
import '../account_balances.dart';
import 'account_form_sheet.dart';

IconData accountIcon(AccountKind kind) => switch (kind) {
  AccountKind.bank => Icons.account_balance_outlined,
  AccountKind.savings => Icons.savings_outlined,
  AccountKind.investment => Icons.trending_up_rounded,
};

/// Money at each bank and in investments, with the total.
class AccountsCard extends ConsumerWidget {
  const AccountsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final balances = ref.watch(accountBalancesProvider);
    final total = balances.fold<double>(0, (sum, b) => sum + b.current);
    final gain = gainOf([for (final b in balances) ...b.funds]);

    void open([AccountBalance? balance]) {
      AppHaptics.light();
      showAccountFormSheet(context, initial: balance);
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Hesaplarım',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Hesap Ekle',
                  onPressed: open,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
          if (balances.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Ekstre yükleyince banka hesabın bakiyesiyle birlikte '
                'eklenir. Yatırımını veya başka bir hesabı + ile '
                'ekleyebilirsin.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                AppFormatters.currency(total),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
            if (gain != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: FundGainText(gain: gain, prefix: 'Fon kâr/zararı '),
              ),
            for (final item in balances) ...[
              const Divider(height: 1),
              ListTile(
                onTap: () => open(item),
                leading: Icon(
                  accountIcon(item.account.kind),
                  color: semantic.mutedText,
                ),
                title: Text(
                  item.account.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (item.funds.isNotEmpty)
                      'TL: ${AppFormatters.currency(item.cash)}',
                    '${AppFormatters.shortDayMonth(item.account.balanceDate)} '
                        '${item.account.isFromStatement ? 'ekstresi' : 'elle girildi'}',
                    if (item.laterRecords > 0)
                      '+${AppFormatters.itemCount(item.laterRecords, 'kayıt')}',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  AppFormatters.currency(item.current),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: item.current < 0 ? semantic.expense : null,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
              for (final holdings
                  in item.funds.groupListsBy((h) => h.lot.fundCode).values)
                FundHoldingTile(account: item, holdings: holdings),
            ],
          ],
        ],
      ),
    );
  }
}
