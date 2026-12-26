import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/app_haptics.dart';
import '../../data/providers/repository_providers.dart';
import '../../data/sync/sync_service.dart';
import '../accounts/widgets/accounts_card.dart';
import 'budgets_providers.dart';
import 'widgets/budget_card.dart';
import 'widgets/budget_form_sheet.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final budgetsAsync = ref.watch(budgetsWithProgressProvider);

    return Scaffold(
      body: SafeArea(
        child: budgetsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Hata: $err')),
          data: (budgets) {
            return RefreshIndicator(
              onRefresh: () async {
                AppHaptics.light();
                await ref.read(syncControllerProvider.notifier).syncNow();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Bütçeler',
                        style: theme.textTheme.headlineLarge,
                      ),
                    ),
                    if (budgets.isNotEmpty)
                      IconButton(
                        tooltip: 'Yeni Bütçe Ekle',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () {
                          AppHaptics.light();
                          showBudgetFormSheet(context);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const AccountsCard(),
                const SizedBox(height: 12),
                for (var i = 0; i < budgets.length; i++) ...[
                  BudgetCard(
                    item: budgets[i],
                    onEdit: () {
                      AppHaptics.light();
                      showBudgetFormSheet(
                        context,
                        initialBudget: budgets[i].budget,
                      );
                    },
                    onDelete: () async {
                      AppHaptics.heavy();
                      final target = budgets[i].budget;
                      await ref
                          .read(budgetRepositoryProvider)
                          .softDeleteBudget(target.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('"${target.name}" silindi.'),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                // Prominent outlined '+' add card matching cashew_budgets.png
                InkWell(
                  onTap: () {
                    AppHaptics.light();
                    showBudgetFormSheet(context);
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 112,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: semantic.cardBorder,
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            size: 32,
                            color: semantic.mutedText,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Yeni Bütçe Ekle',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: semantic.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            );
          },
        ),
      ),
    );
  }
}
