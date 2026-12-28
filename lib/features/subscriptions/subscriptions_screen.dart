import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/categories.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_haptics.dart';
import '../../data/providers/repository_providers.dart';
import '../../data/sync/sync_service.dart';
import '../../domain/models/subscription.dart';
import 'subscription_link_providers.dart';
import 'subscriptions_providers.dart';
import 'widgets/subscription_card.dart';
import 'widgets/subscription_form_sheet.dart';
import 'widgets/subscription_link_sheet.dart';
import 'widgets/subscription_summary_grid.dart';

class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  ConsumerState<SubscriptionsScreen> createState() =>
      _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickStatus(SubscriptionStatus? current) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Durum Filtresi',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                ListTile(
                  title: const Text('Tüm Durumlar'),
                  trailing: current == null
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop('__ALL__'),
                ),
                for (final status in SubscriptionStatus.values)
                  ListTile(
                    title: Text(status.labelTr),
                    trailing: current == status
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(status.dbValue),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen == null) {
      return;
    }
    AppHaptics.selection();
    ref
        .read(subscriptionsFilterProvider.notifier)
        .setStatus(
          chosen == '__ALL__' ? null : SubscriptionStatus.fromDbValue(chosen),
        );
  }

  Future<void> _pickCategory(String? current) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kategori Filtresi',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.apps_rounded),
                  title: const Text('Tüm Kategoriler'),
                  trailing: current == null
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop('__ALL__'),
                ),
                for (final meta in SubscriptionCategories.all)
                  ListTile(
                    leading: Icon(meta.icon, color: meta.color),
                    title: Text(meta.label),
                    trailing: current == meta.key
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(meta.key),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen == null) {
      return;
    }
    AppHaptics.selection();
    ref
        .read(subscriptionsFilterProvider.notifier)
        .setCategory(chosen == '__ALL__' ? null : chosen);
  }

  Future<void> _pickSort(SubscriptionSort current) async {
    final chosen = await showModalBottomSheet<SubscriptionSort>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sıralama',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                for (final sort in SubscriptionSort.values)
                  ListTile(
                    leading: Icon(
                      sort == current
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                    ),
                    title: Text(sort.labelTr),
                    onTap: () => Navigator.of(sheetContext).pop(sort),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null) {
      AppHaptics.selection();
      ref.read(subscriptionsFilterProvider.notifier).setSort(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final now = ref.watch(nowProvider);
    final filter = ref.watch(subscriptionsFilterProvider);
    final viewAsync = ref.watch(subscriptionsViewDataProvider);
    final notifier = ref.read(subscriptionsFilterProvider.notifier);
    final suggestions = ref.watch(subscriptionLinkSuggestionsProvider);
    final lastCharges = ref.watch(lastSubscriptionChargesProvider);

    return Scaffold(
      body: SafeArea(
        child: viewAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Hata: $err')),
          data: (data) {
            return RefreshIndicator(
              onRefresh: () async {
                AppHaptics.light();
                await ref.read(syncControllerProvider.notifier).syncNow();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(
                  'Abonelikler',
                  style: theme.textTheme.headlineLarge,
                ),
                const SizedBox(height: 16),
                SubscriptionSummaryGrid(metrics: data.metrics),
                const SizedBox(height: 16),
                if (suggestions.isNotEmpty) ...[
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap: () {
                        AppHaptics.light();
                        showSubscriptionLinkSheet(context);
                      },
                      leading: Icon(
                        Icons.link_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        '${suggestions.length} harcama aboneliklerine benziyor',
                      ),
                      subtitle: const Text('İncele ve eşleştir'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _searchController,
                  onChanged: notifier.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'Abonelik adı, kart veya notlarda ara...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: filter.searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Aramayı temizle',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              notifier.setSearchQuery('');
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ActionChip(
                        avatar: const Icon(
                          Icons.verified_outlined,
                          size: 17,
                        ),
                        label: Text(
                          filter.statusFilter?.labelTr ?? 'Tüm Durumlar',
                        ),
                        onPressed: () => _pickStatus(filter.statusFilter),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(
                          Icons.filter_list_rounded,
                          size: 17,
                        ),
                        label: Text(
                          filter.categoryFilter != null
                              ? SubscriptionCategories.fromKey(
                                  filter.categoryFilter!,
                                ).label
                              : 'Tüm Kategoriler',
                        ),
                        onPressed: () => _pickCategory(filter.categoryFilter),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.sort_rounded, size: 17),
                        label: Text(filter.sort.labelTr),
                        onPressed: () => _pickSort(filter.sort),
                      ),
                      if (filter.hasActiveFilter) ...[
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.close_rounded, size: 16),
                          label: const Text('Filtreyi Temizle'),
                          onPressed: () {
                            AppHaptics.light();
                            _searchController.clear();
                            notifier.clearFilters();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (data.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Icon(
                          Icons.autorenew_rounded,
                          size: 48,
                          color: semantic.mutedText,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          filter.hasActiveFilter
                              ? 'Filtreye uygun abonelik bulunamadı.'
                              : 'Henüz kayıtlı abonelik yok.',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: semantic.mutedText,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (var i = 0; i < data.items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    SubscriptionCard(
                      subscription: data.items[i],
                      referenceDate: now,
                      lastCharge: lastCharges[data.items[i].id],
                      onMarkPaid: () async {
                        AppHaptics.medium();
                        final target = data.items[i];
                        final isPaid = await ref
                            .read(subscriptionPayerProvider)
                            .markAsPaid(target.id);
                        if (isPaid && context.mounted) {

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${target.name} ödendi olarak işaretlendi.',
                              ),
                            ),
                          );
                        }
                      },
                      onReactivate: () async {
                        AppHaptics.medium();
                        final target = data.items[i];
                        await ref
                            .read(subscriptionRepositoryProvider)
                            .reactivateSubscription(target.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${target.name} yeniden aktifleştirildi.',
                              ),
                            ),
                          );
                        }
                      },
                      onEdit: () {
                        AppHaptics.light();
                        showSubscriptionFormSheet(
                          context,
                          initialSubscription: data.items[i],
                        );
                      },
                      onDelete: () async {
                        AppHaptics.heavy();
                        final target = data.items[i];
                        await ref
                            .read(subscriptionRepositoryProvider)
                            .softDeleteSubscription(target.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('"${target.name}" silindi.'),
                            ),
                          );
                        }
                      },
                    ),
                  ],
              ],
            ),
            );
          },
        ),
      ),
    );
  }
}
