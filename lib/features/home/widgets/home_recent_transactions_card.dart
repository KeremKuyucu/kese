import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/expense.dart';

/// Compact preview of the most recent expenses shown on the Home screen.
class HomeRecentTransactionsCard extends StatelessWidget {
  const HomeRecentTransactionsCard({
    super.key,
    required this.expenses,
    required this.onViewAll,
  });

  final List<Expense> expenses;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Son İşlemler',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(onPressed: onViewAll, child: const Text('Tümü')),
              ],
            ),
            const SizedBox(height: 8),
            if (expenses.isEmpty)
              Text(
                'Henüz kayıtlı harcama bulunmuyor.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: semantic.mutedText,
                ),
              )
            else
              for (var i = 0; i < expenses.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                _RecentExpenseRow(expense: expenses[i]),
              ],
          ],
        ),
      ),
    );
  }
}

class _RecentExpenseRow extends StatelessWidget {
  const _RecentExpenseRow({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final meta = ExpenseCategories.fromKey(expense.category);

    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: meta.color.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(meta.icon, color: meta.color, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                expense.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${expense.category} • ${AppFormatters.shortDayMonth(expense.date)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          AppFormatters.currency(expense.amount, currency: expense.currency),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: semantic.expense,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ],
    );
  }
}
