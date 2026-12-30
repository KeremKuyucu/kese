import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/categories.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/period_header.dart';
import '../../data/providers/repository_providers.dart';
import '../../data/sync/sync_service.dart';
import '../../domain/models/account.dart';
import '../accounts/account_balances.dart';
import '../accounts/widgets/transfer_list.dart';
import '../incomes/widgets/income_list.dart';
import 'transactions_providers.dart';
import 'widgets/category_spending_sheet.dart';
import 'widgets/expense_form_sheet.dart';
import 'widgets/expense_summary_strip.dart';
import 'widgets/expense_tile.dart';
import 'widgets/transactions_empty_state.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _monthScrollController = ScrollController();
  final Set<String> _swipeHapticFiredIds = {};

  @override
  void initState() {
    super.initState();
    // Near the current month.
    _scrollToMonth(monthsBack);
  }

  void _scrollToMonth(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _monthScrollController.hasClients) {
        const itemExtent = 104.0;
        final viewport = _monthScrollController.position.viewportDimension;
        final offset = (index * itemExtent) - (viewport / 2) + (itemExtent / 2);
        _monthScrollController.jumpTo(
          offset.clamp(0.0, _monthScrollController.position.maxScrollExtent),
        );
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _monthScrollController.dispose();
    super.dispose();
  }

  List<DateTime> _buildMonths(DateTime now) {
    final result = <DateTime>[];
    for (var offset = -monthsBack; offset <= monthsAhead; offset++) {
      final total = (now.year * 12 + (now.month - 1)) + offset;
      result.add(DateTime(total ~/ 12, (total % 12) + 1));
    }
    return result;
  }

  Future<void> _pickCategory(String? current) async {
    final chosen = await showModalBottomSheet<String?>(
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
                for (final meta in ExpenseCategories.all)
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
        .read(transactionsFilterProvider.notifier)
        .setCategory(chosen == '__ALL__' ? null : chosen);
  }

  Future<void> _pickAccount(String? current) async {
    const all = '__ALL__';
    final accounts = ref
        .read(accountBalancesProvider)
        .where((b) => b.account.kind == AccountKind.bank);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (sheetContext) {
        ListTile option(
          String value,
          IconData icon,
          String title, {
          String? subtitle,
        }) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: (current ?? all) == value
              ? const Icon(Icons.check_rounded)
              : null,
          onTap: () => Navigator.of(sheetContext).pop(value),
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hesap Filtresi',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                option(all, Icons.apps_rounded, 'Tüm Hesaplar'),
                for (final AccountBalance(:account, current: balance)
                    in accounts)
                  option(
                    account.id,
                    Icons.account_balance_outlined,
                    account.name,
                    // Tells apart accounts with the same name.
                    subtitle: 'Bakiye ${AppFormatters.currency(balance)}',
                  ),
                option(
                  TransactionsFilterState.noAccount,
                  Icons.help_outline_rounded,
                  'Hesabı seçilmemiş',
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen == null) return;
    AppHaptics.selection();
    ref
        .read(transactionsFilterProvider.notifier)
        .setAccount(chosen == all ? null : chosen);
  }

  /// Empty until there is an account to choose.
  List<Widget> _accountChip(String? selected) {
    final accounts = [
      for (final account in ref.watch(accountsStreamProvider).value ?? const <Account>[])
        if (account.kind == AccountKind.bank) account,
    ];
    if (accounts.isEmpty) return const [];
    final label = switch (selected) {
      null => 'Tüm Hesaplar',
      TransactionsFilterState.noAccount => 'Hesabı seçilmemiş',
      _ => accounts.where((a) => a.id == selected).firstOrNull?.name ?? 'Hesap',
    };
    return [
      ActionChip(
        avatar: const Icon(Icons.account_balance_outlined, size: 18),
        label: Text(label),
        onPressed: () => _pickAccount(selected),
      ),
      const SizedBox(width: 8),
    ];
  }

  static List<String> _groupsOf(String? category) =>
      category == null ? const [] : ExpenseCategories.fromKey(category).groups;

  Future<void> _pickSort(ExpenseSort current) async {
    final chosen = await showModalBottomSheet<ExpenseSort>(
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
                for (final sort in ExpenseSort.values)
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
      ref.read(transactionsFilterProvider.notifier).setSort(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final now = ref.watch(nowProvider);
    final filter = ref.watch(transactionsFilterProvider);
    final viewAsync = ref.watch(transactionsViewDataProvider);
    final notifier = ref.read(transactionsFilterProvider.notifier);
    final showsExpenses = filter.tab == TransactionsTab.expenses;
    final groups = _groupsOf(filter.selectedCategory);
    final months = _buildMonths(now);
    // The month tabs are built anew when they take over from the year.
    ref.listen(transactionsFilterProvider, (previous, next) {
      if ((previous?.isYearly ?? false) && !next.isYearly) {
        final index = months.indexOf(next.selectedMonth);
        _scrollToMonth(index < 0 ? monthsBack : index);
      }
    });

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            AppHaptics.light();
            await ref.read(syncControllerProvider.notifier).syncNow();
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Text('İşlemler', style: theme.textTheme.headlineLarge),
                    SegmentedButton<TransactionsPeriod>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        for (final period in TransactionsPeriod.values)
                          ButtonSegment(
                            value: period,
                            label: Text(period.labelTr, maxLines: 1),
                          ),
                      ],
                      selected: {filter.period},
                      onSelectionChanged: (values) {
                        AppHaptics.selection();
                        notifier.setPeriod(values.first);
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (filter.isYearly)
            SliverToBoxAdapter(child: _YearBar(year: filter.selectedYear))
            else
            // Horizontal month tabs matching cashew_transactions.png
            SliverToBoxAdapter(
              child: Container(
                height: 58,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: semantic.cardBorder, width: 1),
                  ),
                ),
                child: ListView.builder(
                  controller: _monthScrollController,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: months.length,
                  itemBuilder: (context, index) {
                    final month = months[index];
                    final isSelected =
                        month.year == filter.selectedMonth.year &&
                        month.month == filter.selectedMonth.month;
                    final showYear = month.year != now.year;

                    return InkWell(
                      onTap: () {
                        if (!isSelected) {
                          AppHaptics.selection();
                        }
                        notifier.selectMonth(month);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 104,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              AppFormatters.monthName(month.month),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? theme.colorScheme.onSurface
                                    : semantic.mutedText,
                              ),
                            ),
                            if (showYear)
                              Text(
                                '${month.year}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: semantic.mutedText,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: SegmentedButton<TransactionsTab>(
                  showSelectedIcon: false,
                  segments: [
                    for (final tab in TransactionsTab.values)
                      ButtonSegment(
                        value: tab,
                        label: Text(tab.labelTr, maxLines: 1),
                      ),
                  ],
                  selected: {filter.tab},
                  onSelectionChanged: (values) {
                    AppHaptics.selection();
                    notifier.setTab(values.first);
                  },
                ),
              ),
            ),
            if (showsExpenses)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: viewAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (data) => ExpenseSummaryStrip(
                    data: data,
                    isRealCpi: filter.isRealCpi,
                    onShowCategories: () {
                      AppHaptics.selection();
                      showCategorySpendingSheet(context);
                    },
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: TextField(
                  controller: _searchController,
                  onChanged: notifier.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: switch (filter.tab) {
                      TransactionsTab.expenses =>
                        'Harcama veya kategori ara...',
                      TransactionsTab.incomes => 'Gelir ara...',
                      TransactionsTab.transfers => 'Aktarma ara...',
                    },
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
              ),
            ),
            if (filter.searchQuery.trim().isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(filter.allPeriodsLabel),
                        selected: filter.searchAllMonths,
                        onSelected: (_) {
                          AppHaptics.selection();
                          notifier.setSearchAllMonths(true);
                        },
                      ),
                      ChoiceChip(
                        label: Text('Yalnızca ${filter.periodLabel}'),
                        selected: !filter.searchAllMonths,
                        onSelected: (_) {
                          AppHaptics.selection();
                          notifier.setSearchAllMonths(false);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            if (!showsExpenses)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: _accountChip(filter.selectedAccountId)),
                ),
              ),
            // Horizontally scrollable filter & Nominal/Reel (TÜFE) chip bar
            if (showsExpenses)
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    FilterChip(
                      selected: filter.isRealCpi,
                      showCheckmark: false,
                      selectedColor: semantic.cpi.withValues(alpha: 0.22),
                      side: filter.isRealCpi
                          ? BorderSide(color: semantic.cpi)
                          : BorderSide.none,
                      avatar: Icon(
                        Icons.swap_horiz_rounded,
                        size: 18,
                        color: filter.isRealCpi
                            ? semantic.cpi
                            : theme.colorScheme.onSurface,
                      ),
                      label: Text(
                        filter.isRealCpi ? 'Reel (TÜFE)' : 'Nominal',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: filter.isRealCpi
                              ? semantic.cpi
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      onSelected: (_) {
                        AppHaptics.selection();
                        notifier.toggleRealCpi();
                      },
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.filter_list_rounded, size: 18),
                      label: Text(
                        filter.selectedCategory == null
                            ? 'Tüm Kategoriler'
                            : ExpenseCategories.fromKey(
                                filter.selectedCategory!,
                              ).label,
                      ),
                      onPressed: () => _pickCategory(filter.selectedCategory),
                    ),
                    const SizedBox(width: 8),
                    ..._accountChip(filter.selectedAccountId),
                    ActionChip(
                      avatar: const Icon(Icons.sort_rounded, size: 18),
                      label: Text(filter.sort.chipLabelTr),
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
            ),
            if (showsExpenses && groups.isNotEmpty)
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final group in [null, ...groups])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(group ?? 'Tümü'),
                            showCheckmark: false,
                            selected: filter.selectedGroup == group,
                            onSelected: (_) {
                              AppHaptics.selection();
                              notifier.setGroup(group);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
            if (!showsExpenses)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                sliver: filter.tab == TransactionsTab.incomes
                    ? const IncomeList()
                    : const TransferList(),
              )
            else
            viewAsync.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                child: Center(child: Text('Hata: $err')),
              ),
              data: (data) {
                if (data.dayGroups.isEmpty) {
                  final emptyMessage = data.periodHasAnyExpenses
                      ? 'Filtreye uygun kayıt bulunamadı.'
                      : '${filter.emptyPeriodLabel} için işlem yok.';
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 96),
                      child: TransactionsEmptyState(
                        message: emptyMessage,
                        actionLabel: data.periodHasAnyExpenses
                            ? 'Filtreleri Temizle'
                            : 'Harcama Ekle',
                        onAction: () {
                          AppHaptics.light();
                          if (data.periodHasAnyExpenses) {
                            _searchController.clear();
                            notifier.clearFilters();
                          } else {
                            showExpenseFormSheet(
                              context,
                              initialDate: filter.initialDateFor(now),
                            );
                          }
                        },
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  sliver: SliverList.separated(
                    itemCount: data.dayGroups.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (context, groupIndex) {
                      final group = data.dayGroups[groupIndex];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    AppFormatters.dayGroupHeader(group.date),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: semantic.mutedText,
                                    ),
                                  ),
                                ),
                                Text(
                                  AppFormatters.currency(group.dayTotal),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontFeatures: AppTheme.tabularFigures,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (var i = 0; i < group.items.length; i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  Dismissible(
                                    key: ValueKey(
                                      'expense_${group.items[i].expense.id}',
                                    ),
                                    direction: DismissDirection.endToStart,
                                    onUpdate: (details) {
                                      final expenseId = group.items[i].expense.id;
                                      if (details.reached &&
                                          !details.previousReached) {
                                        if (_swipeHapticFiredIds.add(
                                          expenseId,
                                        )) {
                                          AppHaptics.heavy();
                                        }
                                      } else if (!details.reached &&
                                          details.previousReached) {
                                        _swipeHapticFiredIds.remove(expenseId);
                                      }
                                    },
                                    background: Container(
                                      color: semantic.expense.withValues(
                                        alpha: 0.16,
                                      ),
                                      alignment: Alignment.centerRight,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                      ),
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        color: semantic.expense,
                                      ),
                                    ),
                                    onDismissed: (_) async {
                                      final target = group.items[i].expense;
                                      if (!_swipeHapticFiredIds.remove(
                                        target.id,
                                      )) {
                                        AppHaptics.heavy();
                                      }
                                      final repo = ref.read(
                                        expenseRepositoryProvider,
                                      );
                                      final messenger = ScaffoldMessenger.of(
                                        context,
                                      );
                                      await repo.softDeleteExpense(target.id);
                                      messenger.hideCurrentSnackBar();
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '"${target.description}" silindi.',
                                          ),
                                          action: SnackBarAction(
                                            label: 'Geri Al',
                                            onPressed: () {
                                              AppHaptics.light();
                                              repo.addExpense(
                                                target.copyWith(
                                                  clearDeletedAt: true,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      );
                                    },
                                    child: ExpenseTile(
                                      item: group.items[i],
                                      onTap: () {
                                        AppHaptics.light();
                                        showExpenseFormSheet(
                                          context,
                                          initialExpense:
                                              group.items[i].expense,
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// Moves the Transactions screen from year to year, in the space of the month
/// tabs.
class _YearBar extends ConsumerWidget {
  const _YearBar({required this.year});

  final int year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final years = ref.watch(transactionYearsProvider);
    final notifier = ref.read(transactionsFilterProvider.notifier);
    return Container(
      height: 58,
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.semanticColors.cardBorder),
        ),
      ),
      child: PeriodHeader(
        label: '$year',
        previousTooltip: 'Önceki yıl',
        nextTooltip: 'Sonraki yıl',
        onPrevious: year > years.first
            ? () => notifier.selectYear(year - 1)
            : null,
        onNext: year < years.last ? () => notifier.selectYear(year + 1) : null,
      ),
    );
  }
}
