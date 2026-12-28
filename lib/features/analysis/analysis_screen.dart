import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/utils/formatters.dart';
import 'analysis_providers.dart';

/// Income/expense trend, category breakdown and inflation split.
class AnalysisScreen extends ConsumerWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(analysisFilterProvider);
    final notifier = ref.read(analysisFilterProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: const Text('Analiz'),
      ),
      body: ref
          .watch(analysisDataProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Hata: $err')),
            data: (data) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 6, label: Text('6 ay')),
                      ButtonSegment(value: 12, label: Text('12 ay')),
                    ],
                    selected: {filter.monthCount},
                    onSelectionChanged: (values) {
                      AppHaptics.selection();
                      notifier.setMonthCount(values.first);
                    },
                  ),
                ),
                const SizedBox(height: 12),
                _MonthlyChartCard(
                  months: data.months,
                  selectedMonth: filter.selectedMonth,
                  onSelectMonth: notifier.selectMonth,
                ),
                const SizedBox(height: 20),
                _MonthHeader(
                  month: filter.selectedMonth,
                  latestMonth: data.months.last.month,
                  onChanged: notifier.selectMonth,
                ),
                const SizedBox(height: 8),
                _TotalsCard(totals: data.selected),
                const SizedBox(height: 12),
                _ComparisonCard(
                  month: filter.selectedMonth,
                  comparison: data.comparison,
                  base: filter.base,
                  onBaseChanged: notifier.setBase,
                ),
                const SizedBox(height: 12),
                _CategoriesCard(
                  categories: data.categories,
                  otherRefunds: data.otherRefunds,
                  comparison: data.comparison,
                ),
              ],
            ),
          ),
    );
  }
}

/// Colors checked for color-blind separation and contrast on both surfaces.
({Color income, Color expense}) _seriesColors(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return (
    income: isDark ? const Color(0xFF2BA8A0) : const Color(0xFF00897B),
    expense: context.semanticColors.expense,
  );
}

class _MonthlyChartCard extends StatelessWidget {
  const _MonthlyChartCard({
    required this.months,
    required this.selectedMonth,
    required this.onSelectMonth,
  });

  final List<MonthTotals> months;
  final DateTime selectedMonth;
  final ValueChanged<DateTime> onSelectMonth;

  static double _niceInterval(double maxValue) {
    if (maxValue <= 0) return 250;
    final raw = maxValue / 4;
    final magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    for (final step in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (raw <= step * magnitude) return step * magnitude;
    }
    return 10 * magnitude;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final colors = _seriesColors(context);
    final maxValue = months.fold<double>(
      0,
      (value, m) => math.max(value, math.max(m.expense, m.income)),
    );
    final interval = _niceInterval(maxValue);
    final barWidth = months.length > 6 ? 7.0 : 12.0;
    final axisStyle = TextStyle(color: semantic.mutedText, fontSize: 11);

    BarChartRodData rod(double value, Color color, bool selected) {
      return BarChartRodData(
        toY: math.max(0, value),
        width: barWidth,
        color: selected ? color : color.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aylık gelir ve gider',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              children: [
                _LegendItem(color: colors.income, label: 'Gelir'),
                _LegendItem(color: colors.expense, label: 'Gider'),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 190,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: maxValue <= 0
                      ? interval * 4
                      : (maxValue / interval).ceil() * interval,
                  alignment: BarChartAlignment.spaceAround,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: interval,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
                      strokeWidth: 1,
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchExtraThreshold: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 200,
                    ),
                    touchCallback: (event, response) {
                      final index = response?.spot?.touchedBarGroupIndex;
                      if (event is FlTapUpEvent && index != null) {
                        AppHaptics.selection();
                        onSelectMonth(months[index].month);
                      }
                    },
                    touchTooltipData: BarTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipColor: (_) =>
                          theme.colorScheme.surfaceContainerHigh,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final item = months[groupIndex];
                        return BarTooltipItem(
                          '${AppFormatters.monthYear(item.month)}\n'
                          'Gelir ${AppFormatters.wholeCurrency(item.income)}\n'
                          'Gider ${AppFormatters.wholeCurrency(item.expense)}',
                          TextStyle(
                            color: theme.colorScheme.onSurface,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 52,
                        interval: interval,
                        getTitlesWidget: (value, meta) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            AppFormatters.compactCurrency(value),
                            textAlign: TextAlign.right,
                            style: axisStyle,
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (value, meta) {
                          final month = months[value.toInt()].month;
                          final isSelected = month == selectedMonth;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              AppFormatters.shortMonthName(month.month),
                              style: axisStyle.copyWith(
                                fontSize: months.length > 6 ? 9.5 : 11,
                                fontWeight: isSelected ? FontWeight.w800 : null,
                                color: isSelected
                                    ? theme.colorScheme.onSurface
                                    : null,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 2,
                        barRods: [
                          rod(
                            months[i].income,
                            colors.income,
                            months[i].month == selectedMonth,
                          ),
                          rod(
                            months[i].expense,
                            colors.expense,
                            months[i].month == selectedMonth,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Tablo olarak göster',
                  style: theme.textTheme.bodyMedium,
                ),
                children: [_MonthsTable(months: months)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _MonthsTable extends StatelessWidget {
  const _MonthsTable({required this.months});

  final List<MonthTotals> months;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontFeatures: AppTheme.tabularFigures);
    final header = style?.copyWith(fontWeight: FontWeight.w700);

    Widget cell(String text, TextStyle? style, {bool end = true}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Text(
        text,
        style: style,
        textAlign: end ? TextAlign.right : TextAlign.left,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Table(
        children: [
          TableRow(
            children: [
              cell('Ay', header, end: false),
              cell('Gelir', header),
              cell('Gider', header),
              cell('Kalan', header),
            ],
          ),
          for (final item in months.reversed)
            TableRow(
              children: [
                cell(
                  '${AppFormatters.shortMonthName(item.month.month)} ${item.month.year}',
                  style,
                  end: false,
                ),
                cell(AppFormatters.wholeCurrency(item.income), style),
                cell(AppFormatters.wholeCurrency(item.expense), style),
                cell(AppFormatters.wholeCurrency(item.net), style),
              ],
            ),
        ],
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.latestMonth,
    required this.onChanged,
  });

  final DateTime month;
  final DateTime latestMonth;
  final ValueChanged<DateTime> onChanged;

  void _move(int offset) {
    AppHaptics.selection();
    onChanged(DateTime(month.year, month.month + offset));
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            AppFormatters.monthYear(month),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Önceki ay',
          onPressed: () => _move(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        IconButton(
          tooltip: 'Sonraki ay',
          onPressed: month.isBefore(latestMonth) ? () => _move(1) : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.totals});

  final MonthTotals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget figure(String label, double value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.semanticColors.mutedText,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              AppFormatters.wholeCurrency(value),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            figure('Gelir', totals.income),
            const SizedBox(width: 12),
            figure('Gider', totals.expense),
            const SizedBox(width: 12),
            figure('Kalan', totals.net),
          ],
        ),
      ),
    );
  }
}

String _signed(double value) {
  final text = AppFormatters.wholeCurrency(value);
  return value > 0 ? '+$text' : text;
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({
    required this.month,
    required this.comparison,
    required this.base,
    required this.onBaseChanged,
  });

  final DateTime month;
  final SpendingComparison comparison;
  final ComparisonBase base;
  final ValueChanged<ComparisonBase> onBaseChanged;

  String _summary() {
    final inflation = comparison.inflationEffect;
    final consumption = comparison.consumptionEffect;
    final baseLabel = AppFormatters.monthYear(comparison.baseMonth);
    if (comparison.previous <= 0) {
      return '$baseLabel için harcama kaydı yok, karşılaştırma yapılamıyor.';
    }
    if (inflation == null || consumption == null) {
      return 'Bu iki ayın TÜFE verisi henüz tamamlanmadı. Açıklandığında farkın ne kadarının zamdan geldiğini burada görürsün.';
    }
    // Below 1% of the base month's spending the difference is just noise.
    if (consumption.abs() < comparison.previous * 0.01) {
      return 'Aynı şeyleri almışsın; fark neredeyse tamamen fiyatlardan.';
    }
    return consumption > 0
        ? 'Fiyat artışı çıkarıldığında da daha çok harcamışsın.'
        : 'Fiyat artışı çıkarıldığında daha az harcamışsın.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final hasBase = comparison.previous > 0;
    final throughDay = comparison.throughDay;

    Widget row(String label, double value, {bool strong = false}) {
      final style = theme.textTheme.bodyMedium?.copyWith(
        fontWeight: strong ? FontWeight.w700 : null,
        fontFeatures: AppTheme.tabularFigures,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            const SizedBox(width: 8),
            Text(_signed(value), style: style),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Zam mı, daha çok harcama mı?',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            SegmentedButton<ComparisonBase>(
              showSelectedIcon: false,
              segments: [
                for (final option in ComparisonBase.values)
                  ButtonSegment(value: option, label: Text(option.labelTr)),
              ],
              selected: {base},
              onSelectionChanged: (values) {
                AppHaptics.selection();
                onBaseChanged(values.first);
              },
            ),
            const SizedBox(height: 12),
            if (hasBase) ...[
              row(
                '${AppFormatters.monthYear(comparison.baseMonth)} ayına göre fark',
                comparison.change,
                strong: true,
              ),
              if (comparison.inflationEffect != null) ...[
                row('Fiyat artışından', comparison.inflationEffect!),
                row('Harcama miktarından', comparison.consumptionEffect!),
              ],
              const SizedBox(height: 6),
            ],
            Text(_summary(), style: theme.textTheme.bodyMedium),
            if (hasBase && throughDay != null) ...[
              const SizedBox(height: 6),
              Text(
                'Ay bitmediği için iki ayın da ilk $throughDay günü karşılaştırılıyor.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoriesCard extends StatelessWidget {
  const _CategoriesCard({
    required this.categories,
    required this.otherRefunds,
    required this.comparison,
  });

  final List<CategoryTotal> categories;
  final double otherRefunds;
  final SpendingComparison comparison;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final total = categories.fold<double>(0, (sum, c) => sum + c.amount);
    // Category changes are only shown between two complete months.
    final showChange = comparison.throughDay == null && comparison.previous > 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Kategoriler',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (showChange)
              Text(
                'Fark, ${AppFormatters.monthYear(comparison.baseMonth)} ayına göredir.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
            const SizedBox(height: 12),
            if (categories.isEmpty)
              Text(
                'Bu ay için harcama yok.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
            for (final item in categories)
              _CategoryRow(
                item: item,
                total: total,
                largest: categories.first.amount,
                showChange: showChange,
              ),
            if (otherRefunds > 0)
              Row(
                children: [
                  Icon(Icons.undo_rounded, size: 18, color: semantic.mutedText),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Diğer iadeler')),
                  const SizedBox(width: 8),
                  Text(
                    AppFormatters.wholeCurrency(-otherRefunds),
                    style: theme.textTheme.bodyMedium?.copyWith(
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

/// One category; tapping it shows how it splits into groups.
class _CategoryRow extends StatefulWidget {
  const _CategoryRow({
    required this.item,
    required this.total,
    required this.largest,
    required this.showChange,
  });

  final CategoryTotal item;
  final double total;
  final double largest;
  final bool showChange;

  @override
  State<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends State<_CategoryRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final item = widget.item;
    final canExpand = item.groups.any((group) => group.$1 != null);
    // Groups that got back more than was spent have no share, and must not
    // push those of the others above the whole.
    final spentInGroups = item.groups.fold<double>(
      0,
      (sum, group) => group.$2 > 0 ? sum + group.$2 : sum,
    );

    return InkWell(
      onTap: canExpand
          ? () {
              AppHaptics.selection();
              setState(() => _expanded = !_expanded);
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(item.category.icon, size: 18, color: semantic.mutedText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.category.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppFormatters.wholeCurrency(item.amount),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                if (canExpand) ...[
                  const SizedBox(width: 2),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: semantic.mutedText,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: item.amount / widget.largest,
                minHeight: 8,
                color: theme.colorScheme.primary,
                backgroundColor: semantic.subtleSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                '%${(item.amount / widget.total * 100).round()}',
                if (widget.showChange)
                  _signed(item.amount - item.previousAmount),
              ].join(' • '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.mutedText,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
            if (_expanded)
              for (final (name, amount) in item.groups)
                Padding(
                  padding: const EdgeInsets.only(left: 26, top: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name ?? 'Grupsuz',
                          style: theme.textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (amount > 0)
                        Text(
                          '%${(amount / spentInGroups * 100).round()}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantic.mutedText,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      const SizedBox(width: 10),
                      Text(
                        AppFormatters.wholeCurrency(amount),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
