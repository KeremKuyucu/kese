import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../budgets/budgets_providers.dart';

/// Compact preview of active budgets shown on the Home screen.
class HomeBudgetsPreviewCard extends StatelessWidget {
  const HomeBudgetsPreviewCard({
    super.key,
    required this.budgets,
    required this.onViewAll,
  });

  final List<BudgetWithProgress> budgets;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final visible = budgets.take(3).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.pie_chart_outline_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bütçe Durumu',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('Bütçelere Git'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (visible.isEmpty)
              Text(
                'Henüz bütçe oluşturulmadı.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: semantic.mutedText,
                ),
              )
            else
              for (var i = 0; i < visible.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                _BudgetPreviewRow(item: visible[i]),
              ],
          ],
        ),
      ),
    );
  }
}

class _BudgetPreviewRow extends StatelessWidget {
  const _BudgetPreviewRow({required this.item});

  final BudgetWithProgress item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final color = item.isOverBudget
        ? semantic.expense
        : BudgetPalette.colorFromHex(item.budget.colorHex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.budget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${AppFormatters.currency(item.currentAmount)} / ${AppFormatters.currency(item.budget.limitAmount)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.mutedText,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: item.progressRatio,
            minHeight: 7,
            backgroundColor: semantic.subtleSurface,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
