import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/budget.dart';
import '../budgets_providers.dart';

/// Budget summary card displaying period range, categories, progress bar,
/// and edit/delete actions.
class BudgetCard extends StatelessWidget {
  const BudgetCard({
    super.key,
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetWithProgress item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final budget = item.budget;
    final accent = item.isOverBudget
        ? semantic.expense
        : BudgetPalette.colorFromHex(budget.colorHex);

    final categoriesSummary = _buildCategoriesSummary();
    final remainingLabel = item.isOverBudget
        ? 'Limit ${AppFormatters.currency(item.remainingAmount.abs(), currency: budget.currency)} aşıldı'
        : budget.isSavings
        ? 'Hedefe ${AppFormatters.currency(item.remainingAmount.clamp(0, double.infinity), currency: budget.currency)} kaldı'
        : 'Kalan: ${AppFormatters.currency(item.remainingAmount.clamp(0, double.infinity), currency: budget.currency)}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        budget.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              budget.isSavings
                                  ? 'Tasarruf Bütçesi'
                                  : 'Gider Bütçesi',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                          Text(
                            '${budget.periodType.labelTr} • ${AppFormatters.dateRangeShort(item.periodStart, item.periodEnd)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantic.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Düzenle',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 19,
                    color: semantic.mutedText,
                  ),
                ),
                IconButton(
                  tooltip: 'Sil',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: semantic.expense,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  AppFormatters.currency(
                    item.currentAmount,
                    currency: budget.currency,
                  ),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: item.isOverBudget ? semantic.expense : null,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '/ ${AppFormatters.currency(budget.amountLimit, currency: budget.currency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: semantic.mutedText,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ),
                Text(
                  '%${item.rawPercent.round()}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: accent,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: item.progressRatio,
                minHeight: 10,
                backgroundColor: semantic.subtleSurface,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    categoriesSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    remainingLabel,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: item.isOverBudget
                          ? semantic.expense
                          : semantic.mutedText,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _buildCategoriesSummary() {
    final budget = item.budget;
    if (budget.isSavings) {
      return 'Gelir − gider';
    }
    if (budget.categoryFilterMode == CategoryFilterMode.all ||
        budget.categories.isEmpty) {
      return 'Tüm Kategoriler';
    }
    final names = budget.categories
        .map((key) => ExpenseCategories.fromKey(key).label)
        .join(', ');
    return switch (budget.categoryFilterMode) {
      CategoryFilterMode.all => 'Tüm Kategoriler',
      CategoryFilterMode.include => names,
      CategoryFilterMode.exclude => 'Hariç: $names',
    };
  }
}
