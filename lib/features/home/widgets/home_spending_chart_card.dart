import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../home_providers.dart';

/// 30-day cumulative spending line chart with tight rounded Y-axis ticks and
/// soft M3 contrast matching `cashew_home.png`.
class HomeSpendingChartCard extends StatelessWidget {
  const HomeSpendingChartCard({
    super.key,
    required this.points,
    required this.onViewAllTransactions,
  });

  final List<DailySpendingPoint> points;
  final VoidCallback onViewAllTransactions;

  /// Computes tight rounded Y-axis bounds with 4 equal intervals (5 ticks).
  /// Example: peak ~11.000 -> step = 3.000, maxY = 12.000.
  (double maxY, double interval) _computeNiceYAxis(double maxVal) {
    if (maxVal <= 0) {
      return (1000.0, 250.0);
    }
    final rawStep = (maxVal * 1.03) / 4;
    final magnitude = math.pow(10, (math.log(rawStep) / math.ln10).floor());
    final normalized = rawStep / magnitude;
    const multipliers = [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0];
    var niceMultiplier = 10.0;
    for (final candidate in multipliers) {
      if (normalized <= candidate) {
        niceMultiplier = candidate;
        break;
      }
    }
    final step = (niceMultiplier * magnitude).toDouble();
    return (step * 4, step);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    final maxVal = points.fold<double>(
      0,
      (prev, item) => math.max(prev, item.total),
    );
    final (chartMaxY, intervalY) = _computeNiceYAxis(maxVal);

    final spots = [
      for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].total),
    ];

    final gridColor = scheme.onSurface.withValues(alpha: 0.06);
    final lineColor = isDark
        ? scheme.primary.withValues(alpha: 0.85)
        : scheme.primary;
    final areaTopColor = scheme.primary.withValues(alpha: isDark ? 0.14 : 0.20);

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 14, 28, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 10),
                  child: Text(
                    'Son 30 Gün Kümülatif Harcama',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: semantic.mutedText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(
                  height: 152,
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: math.max(1, (points.length - 1).toDouble()),
                      minY: 0,
                      maxY: chartMaxY,
                      gridData: FlGridData(
                        show: true,
                        horizontalInterval: intervalY,
                        verticalInterval: 7,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: gridColor,
                          strokeWidth: 1,
                          dashArray: const [3, 5],
                        ),
                        getDrawingVerticalLine: (_) => FlLine(
                          color: gridColor,
                          strokeWidth: 1,
                          dashArray: const [3, 5],
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => scheme.surfaceContainerHigh,
                          getTooltipItems: (touchedSpots) {
                            return touchedSpots.map((spot) {
                              final idx = spot.x.round().clamp(
                                0,
                                points.length - 1,
                              );
                              final point = points[idx];
                              return LineTooltipItem(
                                '${AppFormatters.shortDayMonth(point.date)}\n${AppFormatters.currency(point.total)}',
                                TextStyle(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 64,
                            interval: intervalY,
                            getTitlesWidget: (value, meta) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  AppFormatters.wholeCurrency(value),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: semantic.mutedText,
                                    fontSize: 11,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 7,
                            getTitlesWidget: (value, meta) {
                              final idx = value.round();
                              if (idx < 0 || idx >= points.length) {
                                return const SizedBox.shrink();
                              }
                              // Skip very close trailing duplicate labels
                              if (idx > points.length - 4 &&
                                  idx != points.length - 1) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  AppFormatters.shortDayMonth(points[idx].date),
                                  style: TextStyle(
                                    color: semantic.mutedText,
                                    fontSize: 11,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          curveSmoothness: 0.28,
                          color: lineColor,
                          barWidth: 2.5,
                          isStrokeCapRound: true,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                areaTopColor,
                                scheme.primary.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: FilledButton(
            onPressed: onViewAllTransactions,
            style: FilledButton.styleFrom(
              backgroundColor: scheme.surfaceContainer,
              foregroundColor: scheme.onSurface,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              shape: const StadiumBorder(),
            ),
            child: const Text(
              'Tüm işlemleri görüntüle',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
