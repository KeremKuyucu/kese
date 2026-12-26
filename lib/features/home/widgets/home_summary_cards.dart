import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../incomes/widgets/income_form_sheet.dart';
import '../../transactions/transactions_providers.dart';
import '../home_providers.dart';

/// Balanced, borderless Material 3 summary cards for the Home screen.
class HomeSummaryCards extends StatelessWidget {
  const HomeSummaryCards({
    super.key,
    required this.stats,
    required this.currentMonth,
  });

  final HomeDashboardStats stats;
  final DateTime currentMonth;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final topCategoryMeta = stats.topCategory != null
        ? ExpenseCategories.fromKey(stats.topCategory!)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BalanceCard(stats: stats),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.arrow_drop_down_rounded,
                              color: semantic.expense,
                              size: 20,
                            ),
                            Expanded(
                              child: Text(
                                'Bu Ay Harcama',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              AppFormatters.currency(stats.monthlyExpenseTotal),
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: semantic.expense,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                AppFormatters.itemCount(
                                  stats.monthlyExpenseCount,
                                  'işlem',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: semantic.mutedText,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              AppFormatters.shortMonthName(currentMonth.month),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantic.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              topCategoryMeta?.icon ?? Icons.category_outlined,
                              color: topCategoryMeta?.color ?? semantic.income,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'En Çok Harcanan',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              stats.topCategory != null
                                  ? AppFormatters.currency(
                                      stats.topCategoryAmount,
                                    )
                                  : AppFormatters.currency(0),
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          topCategoryMeta?.label ?? 'Veri yok',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantic.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 20,
                      color: theme.colorScheme.onSurface,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Aylık Toplam Yük',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      AppFormatters.currency(stats.combinedMonthlyLoad),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Harcama: ${AppFormatters.currency(stats.monthlyExpenseTotal)}  •  Bekleyen abonelik: ${AppFormatters.currency(stats.pendingSubscriptions)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.mutedText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppFormatters.monthName(currentMonth.month),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantic.mutedText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// This month's income and what is left of it after expenses.
class _BalanceCard extends ConsumerWidget {
  const _BalanceCard({required this.stats});

  final HomeDashboardStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    if (stats.monthlyIncomeTotal <= 0) {
      return Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => showIncomeFormSheet(context),
          leading: Icon(Icons.payments_outlined, color: semantic.income),
          title: const Text('Bu ayın gelirini ekle'),
          subtitle: const Text('Ay sonuna ne kaldığını gör'),
          trailing: const Icon(Icons.add_rounded),
        ),
      );
    }

    final isNegative = stats.monthlyBalance < 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isNegative ? 'Gelirini Aştın' : 'Bu Ay Kalan',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                AppFormatters.currency(stats.monthlyBalance),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isNegative ? semantic.expense : semantic.income,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Gelir: ${AppFormatters.currency(stats.monthlyIncomeTotal)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    AppHaptics.light();
                    ref
                        .read(transactionsFilterProvider.notifier)
                        .showMonth(
                          TransactionsTab.incomes,
                          ref.read(nowProvider),
                        );
                    context.go(AppRoutes.transactions);
                  },
                  child: const Text('Gelirleri yönet'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
