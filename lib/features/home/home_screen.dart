import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/app_haptics.dart';
import '../../data/providers/repository_providers.dart';
import '../../data/sync/sync_service.dart';
import '../auth/auth_providers.dart';
import '../budgets/budgets_providers.dart';
import '../notifications/notification_settings_sheet.dart';
import '../privacy/privacy_sheet.dart';
import '../subscriptions/subscriptions_providers.dart';
import 'home_providers.dart';
import 'widgets/home_budgets_preview_card.dart';
import 'widgets/home_recent_transactions_card.dart';
import 'widgets/home_spending_chart_card.dart';
import 'widgets/home_summary_cards.dart';
import 'widgets/home_upcoming_subs_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authControllerProvider.notifier);
    final pending = await auth.signOut();
    if (pending == 0 || !context.mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Gönderilmemiş kayıtların var'),
        content: Text(
          '$pending değişiklik sunucuya gönderilemedi. Şimdi çıkarsan bunlar silinir. İnternete bağlanıp tekrar deneyebilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sil ve çık'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await auth.signOut(discardPending: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final layout = ref.watch(homeLayoutProvider);
    final statsAsync = ref.watch(homeDashboardStatsProvider);
    final budgetsAsync = ref.watch(budgetsWithProgressProvider);
    final now = ref.watch(nowProvider);
    final themeState = ref.watch(appThemeProvider);
    final syncState = ref.watch(syncControllerProvider);
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        actions: [
          IconButton(
            tooltip: 'Senkronize Et',
            icon: syncState.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
            onPressed: syncState.isSyncing
                ? null
                : () async {
                    AppHaptics.light();
                    final result = await ref
                        .read(syncControllerProvider.notifier)
                        .syncNow();
                    if (!context.mounted || result.skippedUnauthenticated) {
                      return;
                    }
                    final message = result.succeeded
                        ? (result.rejectedMessage ??
                              'Veriler Supabase ile senkronize edildi.')
                        : (result.errorMessage ?? 'Senkronizasyon başarısız.');
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(message)));
                  },
          ),
          IconButton(
            tooltip: 'Analiz',
            icon: const Icon(Icons.insights_rounded),
            onPressed: () => context.push(AppRoutes.analysis),
          ),
          IconButton(
            tooltip: 'Ana Sayfayı Düzenle',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.push(AppRoutes.homeEdit),
          ),
          PopupMenuButton<String>(
            tooltip: 'Tema Ayarları',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) async {
              final notifier = ref.read(appThemeProvider.notifier);
              switch (value) {
                case 'dark':
                  AppHaptics.selection();
                  notifier.setDark();
                case 'light':
                  AppHaptics.selection();
                  notifier.setLight();
                case 'system':
                  AppHaptics.selection();
                  notifier.setSystem();
                case 'dynamic':
                  AppHaptics.selection();
                  notifier.toggleDynamicColor();
                case 'logout':
                  AppHaptics.light();
                  await _signOut(context, ref);
                case 'notifications':
                  AppHaptics.light();
                  await showNotificationSettingsSheet(context);
                case 'privacy':
                  AppHaptics.light();
                  await showPrivacySheet(context);
              }
            },
            itemBuilder: (context) => [
              if (user?.email != null) ...[
                PopupMenuItem<String>(
                  enabled: false,
                  child: Text(
                    user!.email!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const PopupMenuDivider(),
              ],
              CheckedPopupMenuItem(
                value: 'dark',
                checked: themeState.mode == ThemeMode.dark,
                child: const Text('Koyu Tema'),
              ),
              CheckedPopupMenuItem(
                value: 'light',
                checked: themeState.mode == ThemeMode.light,
                child: const Text('Açık Tema'),
              ),
              CheckedPopupMenuItem(
                value: 'system',
                checked: themeState.mode == ThemeMode.system,
                child: const Text('Sistem Teması'),
              ),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(
                value: 'dynamic',
                checked: themeState.useDynamicColor,
                child: const Text('Dinamik Renkler'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'notifications',
                child: Row(
                  children: [
                    Icon(Icons.notifications_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Bildirimler'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'privacy',
                child: Row(
                  children: [
                    Icon(Icons.privacy_tip_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Gizlilik'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Çıkış Yap'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: statsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Veriler yüklenemedi: $err'),
          ),
        ),
        data: (stats) {
          final enabledSections = layout.where((item) => item.isEnabled);
          final budgetItems = budgetsAsync.value ?? const [];

          return RefreshIndicator(
            onRefresh: () async {
              AppHaptics.light();
              await ref.read(syncControllerProvider.notifier).syncNow();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('Ana Sayfa', style: theme.textTheme.headlineLarge),
                ),
                if (syncState.rejected.isNotEmpty) ...[
                  _RejectedRecordsCard(names: syncState.rejected),
                  const SizedBox(height: 12),
                ],
                for (final section in enabledSections) ...[
                  _buildSection(
                    context,
                    ref,
                    section.type,
                    stats,
                    budgetItems,
                    now,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSection(
    BuildContext context,
    WidgetRef ref,
    HomeSectionType type,
    HomeDashboardStats stats,
    List<BudgetWithProgress> budgets,
    DateTime now,
  ) {
    return switch (type) {
      HomeSectionType.summaryCards => HomeSummaryCards(
        stats: stats,
        currentMonth: now,
      ),
      HomeSectionType.spendingChart => HomeSpendingChartCard(
        points: stats.last30DaysPoints,
        onViewAllTransactions: () => context.go(AppRoutes.transactions),
      ),
      HomeSectionType.upcomingSubscriptions => HomeUpcomingSubsCard(
        upcomingSubscriptions: stats.upcomingSubscriptions,
        referenceDate: now,
        onMarkPaid: (id) async {
          AppHaptics.medium();
          final isPaid = await ref
              .read(subscriptionPayerProvider)
              .markAsPaid(id);
          if (isPaid && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Abonelik ödendi olarak işaretlendi.'),
              ),
            );
          }
        },
        onViewAll: () => context.go(AppRoutes.subscriptions),
      ),
      HomeSectionType.budgetsOverview => HomeBudgetsPreviewCard(
        budgets: budgets,
        onViewAll: () => context.go(AppRoutes.budgets),
      ),
      HomeSectionType.recentTransactions => HomeRecentTransactionsCard(
        expenses: stats.recentExpenses,
        onViewAll: () => context.go(AppRoutes.transactions),
      ),
    };
  }
}

/// Tells which records the server refused, since they exist only on this device.
class _RejectedRecordsCard extends StatelessWidget {
  const _RejectedRecordsCard({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.errorContainer,
      child: ListTile(
        textColor: colors.onErrorContainer,
        iconColor: colors.onErrorContainer,
        leading: const Icon(Icons.cloud_off_rounded),
        title: Text('${names.length} kayıt gönderilemedi'),
        subtitle: Text(
          '${names.join(', ')}. Kaydı düzenleyip kaydedince yeniden denenir.',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
