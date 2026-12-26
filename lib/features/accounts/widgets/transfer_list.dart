import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../transactions/transactions_providers.dart';
import '../../transactions/widgets/transactions_empty_state.dart';
import '../transfers_providers.dart';
import 'transfer_form_sheet.dart';

/// Records shown on the "Aktarmalar" side of Transactions.
class TransferList extends ConsumerWidget {
  const TransferList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final filter = ref.watch(transactionsFilterProvider);
    final month = filter.selectedMonth;

    return ref
        .watch(transfersViewDataProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Hata: $err')),
          data: (items) {
            if (items.isEmpty) {
              return TransactionsEmptyState(
                message:
                    filter.searchQuery.trim().isEmpty &&
                        filter.selectedAccountId == null
                    ? '${AppFormatters.monthName(month.month)} için aktarma yok.'
                    : 'Filtreye uygun aktarma bulunamadı.',
                actionLabel: 'Aktarma Ekle',
                onAction: () {
                  AppHaptics.light();
                  showTransferFormSheet(
                    context,
                    initialDate: DateTime(month.year, month.month),
                  );
                },
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                    'Kendi hesapların arasında taşıdığın para. Harcamaya ve '
                    'gelire katılmaz.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (index, item) in items.indexed) ...[
                        if (index > 0) const Divider(height: 1),
                        ListTile(
                          onTap: () {
                            AppHaptics.light();
                            showTransferFormSheet(
                              context,
                              initial: item.transfer,
                            );
                          },
                          leading: Icon(
                            Icons.swap_horiz_rounded,
                            color: semantic.mutedText,
                          ),
                          title: Text(
                            '${item.from} → ${item.to}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              AppFormatters.fullDate(item.transfer.date),
                              ?item.transfer.note,
                            ].join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(
                            AppFormatters.currency(item.transfer.amount),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        );
  }
}
