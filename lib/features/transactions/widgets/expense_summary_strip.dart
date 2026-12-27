import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../transactions_providers.dart';

/// Compact summary cards showing total spending (Nominal/Reel) and top category.
class ExpenseSummaryStrip extends StatelessWidget {
  const ExpenseSummaryStrip({
    super.key,
    required this.data,
    required this.isRealCpi,
    required this.onShowCategories,
  });

  final TransactionsViewData data;
  final bool isRealCpi;

  /// Called when the top category is tapped.
  final VoidCallback onShowCategories;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final topMeta = data.topCategory != null
        ? ExpenseCategories.fromKey(data.topCategory!)
        : null;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: (isRealCpi
                                    ? semantic.cpi
                                    : theme.colorScheme.primary)
                                .withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            isRealCpi
                                ? Icons.trending_up_rounded
                                : Icons.account_balance_wallet_outlined,
                            size: 16,
                            color: isRealCpi
                                ? semantic.cpi
                                : theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isRealCpi ? 'Reel Toplam' : 'Toplam Harcama',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: semantic.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        AppFormatters.currency(data.totalAmount),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: isRealCpi
                              ? semantic.cpi
                              : theme.colorScheme.onSurface,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isRealCpi && data.basePeriod != null
                          ? '${AppFormatters.itemCount(data.count, 'işlem')} • Baz ${data.basePeriod}'
                          : AppFormatters.itemCount(data.count, 'işlem'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantic.mutedText,
                      ),
                    ),
                    if (data.refundTotal > 0)
                      Text(
                        '${AppFormatters.currency(data.refundTotal)} iade düşüldü',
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
          const SizedBox(width: 12),
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: data.categories.isEmpty ? null : onShowCategories,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: (topMeta?.color ?? semantic.income)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              topMeta?.icon ?? Icons.pie_chart_outline_rounded,
                              size: 16,
                              color: topMeta?.color ?? semantic.income,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'En Çok Harcanan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: semantic.mutedText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        topMeta?.label ?? 'Yok',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppFormatters.currency(data.topCategoryAmount),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: semantic.mutedText,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ),
                          if (data.categories.isNotEmpty)
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: semantic.mutedText,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
