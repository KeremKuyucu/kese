import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../transactions/transactions_providers.dart';
import '../../transactions/widgets/transactions_empty_state.dart';
import '../incomes_providers.dart';
import 'income_form_sheet.dart';

/// Income total and records shown on the "Gelirler" side of Transactions.
class IncomeList extends ConsumerWidget {
  const IncomeList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final filter = ref.watch(transactionsFilterProvider);
    final month = filter.selectedMonth;

    return ref
        .watch(incomesViewDataProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Hata: $err')),
          data: (data) {
            if (data.items.isEmpty) {
              return TransactionsEmptyState(
                message: filter.searchQuery.trim().isEmpty
                    ? '${AppFormatters.monthName(month.month)} için gelir yok.'
                    : 'Aramaya uygun gelir bulunamadı.',
                actionLabel: 'Gelir Ekle',
                onAction: () {
                  AppHaptics.light();
                  showIncomeFormSheet(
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
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Toplam gelir',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: semantic.mutedText,
                          ),
                        ),
                      ),
                      Text(
                        AppFormatters.currency(data.total),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < data.items.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _buildTile(context, data, i),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        );
  }

  Widget _buildTile(BuildContext context, IncomesViewData data, int index) {
    final theme = Theme.of(context);
    final income = data.items[index];
    final meta = IncomeCategories.fromKey(income.category);
    return ListTile(
      onTap: () {
        AppHaptics.light();
        showIncomeFormSheet(context, initialIncome: income);
      },
      leading: Icon(meta.icon, color: meta.color),
      title: Text(
        income.description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${AppFormatters.fullDate(income.date)} • ${meta.label}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        '+${AppFormatters.currency(income.amount, currency: income.currency)}',
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: context.semanticColors.income,
          fontFeatures: AppTheme.tabularFigures,
        ),
      ),
    );
  }
}
