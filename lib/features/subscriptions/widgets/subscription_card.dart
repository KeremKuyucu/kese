import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/subscription.dart';
import '../../merchants/widgets/merchant_logo_avatar.dart';

/// Subscription card matching `web_subscriptions.png` with business rule:
/// cancelled subscriptions display `Yeniden Aktifleştir` instead of `Ödendi`.
class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard({
    super.key,
    required this.subscription,
    required this.referenceDate,
    required this.onMarkPaid,
    this.lastCharge,
    required this.onReactivate,
    required this.onEdit,
    required this.onDelete,
  });

  final Subscription subscription;
  final DateTime referenceDate;
  final VoidCallback onMarkPaid;

  /// Newest card charge matched to this subscription.
  final Expense? lastCharge;
  final VoidCallback onReactivate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final meta = SubscriptionCategories.resolve(
      category: subscription.category,
      serviceName: subscription.name,
    );
    final daysLeft = subscription.daysUntilRenewal(referenceDate);
    final isCancelled = subscription.status == SubscriptionStatus.cancelled;
    final isPaused = subscription.status == SubscriptionStatus.paused;

    final (badgeText, badgeColor) = _resolveBadge(
      status: subscription.status,
      daysLeft: daysLeft,
      semantic: semantic,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MerchantLogoAvatar(
                  description: subscription.name,
                  category: subscription.category,
                  fallbackMeta: meta,
                  domainHint: subscription.url,
                  size: 44,
                  borderRadius: 22,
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
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isCancelled ? semantic.mutedText : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        meta.label,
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
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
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
                    subscription.price,
                    currency: subscription.currency,
                  ),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: AppTheme.tabularFigures,
                    color: isCancelled ? semantic.mutedText : null,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '/ ${subscription.billingCycle.labelTr}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.mutedText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Yenileme Tarihi:',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 13,
                        color: semantic.mutedText,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          AppFormatters.fullDate(subscription.renewalDate),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (lastCharge != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Son Çekim:',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantic.mutedText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${AppFormatters.currency(lastCharge!.amount, currency: lastCharge!.currency)} • ${AppFormatters.shortDayMonth(lastCharge!.date)}',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (subscription.paymentMethod != null &&
                subscription.paymentMethod!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Ödeme Yöntemi:',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantic.mutedText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subscription.paymentMethod!,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (subscription.notes != null &&
                subscription.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subscription.notes!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Divider(height: 1, color: semantic.cardBorder),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: isCancelled
                        ? FilledButton.tonalIcon(
                            onPressed: onReactivate,
                            style: FilledButton.styleFrom(
                              backgroundColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.16),
                              foregroundColor: theme.colorScheme.primary,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text(
                              'Yeniden Aktifleştir',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        : FilledButton.tonalIcon(
                            onPressed: onMarkPaid,
                            style: FilledButton.styleFrom(
                              backgroundColor: semantic.income.withValues(
                                alpha: 0.14,
                              ),
                              foregroundColor: semantic.income,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(
                              Icons.fast_forward_rounded,
                              size: 17,
                            ),
                            label: Text(
                              isPaused ? 'Ödendi' : 'Ödendi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Düzenle',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: semantic.mutedText,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Sil',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: semantic.expense,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  (String, Color) _resolveBadge({
    required SubscriptionStatus status,
    required int daysLeft,
    required AppSemanticColors semantic,
  }) {
    if (status == SubscriptionStatus.cancelled) {
      return ('İptal Edildi', semantic.mutedText);
    }
    if (status == SubscriptionStatus.paused) {
      return ('Duraklatıldı', semantic.warning);
    }
    if (daysLeft < 0) {
      return ('${daysLeft.abs()} gün gecikti!', semantic.expense);
    }
    if (daysLeft == 0) {
      return ('Bugün yenileniyor!', semantic.expense);
    }
    if (daysLeft <= 7) {
      return ('$daysLeft gün kaldı!', semantic.warning);
    }
    return ('$daysLeft gün kaldı', semantic.income);
  }
}
