import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../merchants/widgets/merchant_logo_avatar.dart';
import '../expense_labels.dart';
import '../transactions_providers.dart';

/// Single expense row inside a day-grouped card.
class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    super.key,
    required this.item,
    required this.onTap,
  });

  final DisplayedExpense item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final expense = item.expense;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            MerchantLogoAvatar(
              description: expense.description,
              category: expense.category,
              size: 42,
              borderRadius: 12,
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
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        expense.groupLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.mutedText,
                        ),
                      ),
                      if (expense.subscriptionId != null)
                        Icon(
                          Icons.autorenew_rounded,
                          size: 14,
                          color: theme.colorScheme.primary,
                          semanticLabel: 'Abonelik ödemesi',
                        ),
                      if (expense.installment != null &&
                          expense.installment!.trim().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.16,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Taksit ${expense.installment}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  AppFormatters.currency(
                    item.displayAmount,
                    currency: expense.currency,
                  ),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: item.isAdjusted ? semantic.cpi : semantic.expense,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                if (item.netAmount case final net?)
                  Text(
                    net < 0.005
                        ? 'iade edildi'
                        : 'cashback ile ${AppFormatters.currency(net, currency: expense.currency)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: semantic.income,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                if (item.isAdjusted)
                  Text(
                    'Nom: ${AppFormatters.currency(expense.amount, currency: expense.currency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: semantic.mutedText,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
