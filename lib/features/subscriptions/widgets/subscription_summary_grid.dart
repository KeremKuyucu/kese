import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../subscriptions_providers.dart';

/// 2x2 summary grid matching `web_subscriptions.png` using IntrinsicHeight
/// rows so text never clips on narrow 360px viewports.
class SubscriptionSummaryGrid extends StatelessWidget {
  const SubscriptionSummaryGrid({super.key, required this.metrics});

  final SubscriptionsMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final primary = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SummaryMetricCard(
                  title: 'AYLIK SABİT MALİYET',
                  icon: Icons.payments_outlined,
                  iconColor: semantic.income,
                  value: AppFormatters.currency(metrics.monthlyFixedCost),
                  subtitle:
                      'Yıllık tahmini: ~${AppFormatters.currency(metrics.yearlyEstimate)}',
                  subtitleColor: semantic.mutedText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryMetricCard(
                  title: '7 GÜN İÇİNDE',
                  icon: Icons.schedule_rounded,
                  iconColor: semantic.warning,
                  value: '${metrics.dueIn7DaysCount}',
                  subtitle: metrics.dueIn7DaysCount > 0
                      ? 'Yaklaşan yenileme var!'
                      : 'Yaklaşan yenileme yok',
                  subtitleColor: metrics.dueIn7DaysCount > 0
                      ? semantic.warning
                      : semantic.mutedText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SummaryMetricCard(
                  title: '30 GÜN İÇİNDE',
                  icon: Icons.calendar_today_outlined,
                  iconColor: primary,
                  value: AppFormatters.itemCount(
                    metrics.dueIn30DaysCount,
                    'servis',
                  ),
                  subtitle: 'Önümüzdeki bir ayda ödenecek',
                  subtitleColor: semantic.mutedText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryMetricCard(
                  title: 'AKTİF SERVİSLER',
                  icon: Icons.layers_outlined,
                  iconColor: primary,
                  value: '${metrics.activeCount} / ${metrics.totalCount}',
                  subtitle: '${metrics.inactiveCount} duraklatılmış veya iptal',
                  subtitleColor: semantic.mutedText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.subtitle,
    required this.subtitleColor,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final String value;
  final String subtitle;
  final Color subtitleColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: semantic.mutedText,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(icon, size: 17, color: iconColor),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: subtitleColor),
            ),
          ],
        ),
      ),
    );
  }
}
