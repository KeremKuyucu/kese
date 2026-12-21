import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/subscription.dart';
import '../../merchants/widgets/merchant_logo_avatar.dart';

/// Compact summary block for active subscriptions renewing within 7 days.
class HomeUpcomingSubsCard extends StatelessWidget {
  const HomeUpcomingSubsCard({
    super.key,
    required this.upcomingSubscriptions,
    required this.referenceDate,
    required this.onMarkPaid,
    required this.onViewAll,
  });

  final List<Subscription> upcomingSubscriptions;
  final DateTime referenceDate;
  final ValueChanged<String> onMarkPaid;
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
                  Icons.event_repeat_rounded,
                  size: 20,
                  color: semantic.warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Yaklaşan Abonelikler (7 Gün)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('Tümünü Gör'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (upcomingSubscriptions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Önümüzdeki 7 gün içinde yenilenecek aktif abonelik yok.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.mutedText,
                  ),
                ),
              )
            else
              for (var i = 0; i < upcomingSubscriptions.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                _UpcomingSubRow(
                  subscription: upcomingSubscriptions[i],
                  daysLeft: upcomingSubscriptions[i].daysUntilRenewal(
                    referenceDate,
                  ),
                  onMarkPaid: () => onMarkPaid(upcomingSubscriptions[i].id),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _UpcomingSubRow extends StatelessWidget {
  const _UpcomingSubRow({
    required this.subscription,
    required this.daysLeft,
    required this.onMarkPaid,
  });

  final Subscription subscription;
  final int daysLeft;
  final VoidCallback onMarkPaid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final meta = SubscriptionCategories.resolve(
      category: subscription.category,
      serviceName: subscription.name,
    );
    final badgeText = daysLeft == 0 ? 'Bugün!' : '$daysLeft gün kaldı!';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            MerchantLogoAvatar(
              description: subscription.name,
              category: subscription.category,
              fallbackMeta: meta,
              domainHint: subscription.url,
              size: 40,
              borderRadius: 12,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subscription.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$badgeText • ${AppFormatters.currency(subscription.price, currency: subscription.currency)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.warning,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 52, top: 8),
          child: FilledButton.tonalIcon(
            onPressed: onMarkPaid,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Ödendi'),
          ),
        ),
      ],
    );
  }
}
