import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/sliver_card_list.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/income.dart';
import '../../transactions/transactions_providers.dart';
import '../../transactions/widgets/transactions_empty_state.dart';
import '../incomes_providers.dart';
import 'income_form_sheet.dart';

/// Income total and records shown on the "Gelirler" side of Transactions, as a
/// sliver.
class IncomeList extends ConsumerWidget {
  const IncomeList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final filter = ref.watch(transactionsFilterProvider);

    return ref
        .watch(incomesViewDataProvider)
        .when(
          loading: () => const SliverToBoxAdapter(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) =>
              SliverToBoxAdapter(child: Center(child: Text('Hata: $err'))),
          data: (data) {
            if (data.items.isEmpty) {
              return SliverToBoxAdapter(
                child: TransactionsEmptyState(
                  message:
                      filter.searchQuery.trim().isEmpty &&
                          filter.selectedAccountId == null
                      ? '${filter.emptyPeriodLabel} için gelir yok.'
                      : 'Filtreye uygun gelir bulunamadı.',
                  actionLabel: 'Gelir Ekle',
                  onAction: () {
                    AppHaptics.light();
                    showIncomeFormSheet(
                      context,
                      initialDate: filter.initialDateFor(ref.read(nowProvider)),
                    );
                  },
                ),
              );
            }
            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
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
                ),
                if (data.refundTotal > 0)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                        '${AppFormatters.currency(data.refundTotal)} iade '
                        'gelire katılmadı, harcamadan düşüldü.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.mutedText,
                        ),
                      ),
                    ),
                  ),
                SliverCardList(
                  itemCount: data.items.length,
                  itemBuilder: (_, index) =>
                      _IncomeTile(income: data.items[index]),
                ),
              ],
            );
          },
        );
  }

}

enum _IncomeAction { edit, delete }

class _IncomeTile extends ConsumerWidget {
  const _IncomeTile({required this.income});

  final Income income;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final meta = IncomeCategories.fromKey(income.category);

    void edit() {
      AppHaptics.light();
      showIncomeFormSheet(context, initialIncome: income);
    }

    return ListTile(
      onTap: edit,
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      leading: Icon(meta.icon, color: meta.color),
      title: Text(
        income.description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${AppFormatters.fullDate(income.date)}\n'
        '${income.repeatDay == null ? '' : 'Her ay • '}${meta.label}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '+${AppFormatters.currency(income.amount, currency: income.currency)}',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: context.semanticColors.income,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          PopupMenuButton<_IncomeAction>(
            tooltip: 'Gelir seçenekleri',
            onSelected: (action) {
              switch (action) {
                case _IncomeAction.edit:
                  edit();
                case _IncomeAction.delete:
                  AppHaptics.heavy();
                  deleteIncomeWithUndo(
                    income,
                    repository: ref.read(incomeRepositoryProvider),
                    messenger: ScaffoldMessenger.of(context),
                  );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _IncomeAction.edit,
                child: Text('Düzenle'),
              ),
              PopupMenuItem(value: _IncomeAction.delete, child: Text('Sil')),
            ],
          ),
        ],
      ),
    );
  }
}
