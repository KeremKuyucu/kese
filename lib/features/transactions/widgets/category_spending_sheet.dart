import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../merchants/widgets/merchant_logo_avatar.dart';
import '../transactions_providers.dart';

const _expandDuration = Duration(milliseconds: 200);

/// How many expenses a category lists at once: a year can hold hundreds, which
/// are too many to build in one frame.
const _pageSize = 100;

/// Shows what was spent in each category of the period on screen.
Future<void> showCategorySpendingSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _CategorySpendingSheet(),
  );
}

class _CategorySpendingSheet extends ConsumerWidget {
  const _CategorySpendingSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final filter = ref.watch(transactionsFilterProvider);
    final data = ref.watch(transactionsViewDataProvider).value;
    final categories = data?.categories ?? const <CategorySpending>[];
    final otherRefunds = data?.otherRefunds ?? 0;
    final spent = categories.fold<double>(
      0,
      (sum, item) => sum + math.max(0, item.amount),
    );
    final total =
        categories.fold<double>(0, (sum, item) => sum + item.amount) -
        otherRefunds;
    final amountStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: AppTheme.tabularFigures,
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Kategoriler', style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              [
                filter.isSearchingAllMonths
                    ? filter.allPeriodsLabel
                    : filter.periodLabel,
                if (filter.isRealCpi) 'Reel',
              ].join(' • '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.mutedText,
              ),
            ),
            const SizedBox(height: 10),
            for (final item in categories)
              _CategoryRow(
                key: ValueKey(item.category.key),
                item: item,
                share: spent > 0 ? math.max(0, item.amount) / spent : 0,
                year: filter.isYearly
                    ? filter.selectedYear
                    : filter.selectedMonth.year,
                amountStyle: amountStyle,
              ),
            if (otherRefunds > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.undo_rounded,
                      size: 20,
                      color: semantic.mutedText,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('Diğer iadeler')),
                    const SizedBox(width: 8),
                    Text(
                      AppFormatters.currency(-otherRefunds),
                      style: amountStyle,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text('Toplam', style: theme.textTheme.titleMedium),
                ),
                const SizedBox(width: 8),
                Text(
                  AppFormatters.currency(total),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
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

/// One category; tapping it lists its expenses.
class _CategoryRow extends StatefulWidget {
  const _CategoryRow({
    super.key,
    required this.item,
    required this.share,
    required this.year,
    required this.amountStyle,
  });

  final CategorySpending item;

  /// Part of all spending, from 0 to 1.
  final double share;

  /// Dates of other years are shown with their year.
  final int year;
  final TextStyle? amountStyle;

  @override
  State<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends State<_CategoryRow> {
  bool _expanded = false;
  int _shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final CategorySpending(:category, :amount, :items) = widget.item;
    final share = widget.share;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              AppHaptics.selection();
              setState(() {
                _expanded = !_expanded;
                _shown = _pageSize;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(category.icon, size: 20, color: category.color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          category.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        share > 0 && share < 0.005
                            ? '<%1'
                            : '%${(share * 100).round()}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.mutedText,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        AppFormatters.currency(amount),
                        style: widget.amountStyle,
                      ),
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: _expandDuration,
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.expand_more_rounded,
                          size: 20,
                          color: semantic.mutedText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: share,
                      minHeight: 6,
                      color: category.color,
                      backgroundColor: semantic.subtleSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: _expandDuration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _expanded
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      for (final item in items.take(_shown))
                        _ExpenseRow(item: item, year: widget.year),
                      if (items.length > _shown)
                        TextButton(
                          onPressed: () {
                            AppHaptics.selection();
                            setState(() => _shown += _pageSize);
                          },
                          child: Text(
                            'Daha fazla göster (${items.length - _shown})',
                          ),
                        ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.item, required this.year});

  final DisplayedExpense item;
  final int year;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final expense = item.expense;
    final date = expense.date;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          MerchantLogoAvatar(
            description: expense.description,
            category: expense.category,
            isPerson: expense.subcategory == ExpenseCategories.toPerson,
            size: 32,
            borderRadius: 9,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  [
                    AppFormatters.shortDayMonth(date),
                    if (date.year != year) '${date.year}',
                  ].join(' '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.mutedText,
                  ),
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
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: item.displayAmount < 0 ? semantic.income : null,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              if (item.netLabel case final label?)
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: semantic.income,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
