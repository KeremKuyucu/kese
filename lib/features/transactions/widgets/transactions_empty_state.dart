import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Clean empty state inspired by `cashew_transactions.png` and `web_expenses.png`.
class TransactionsEmptyState extends StatelessWidget {
  const TransactionsEmptyState({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: semantic.cardBackground,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: semantic.cardBorder),
            ),
            child: Icon(
              Icons.receipt_long_outlined,
              size: 40,
              color: theme.colorScheme.primary.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: semantic.mutedText,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: onAction,
            icon: const Icon(Icons.add_rounded),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
