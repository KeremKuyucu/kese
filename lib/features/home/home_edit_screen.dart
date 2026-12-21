import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_haptics.dart';
import 'home_providers.dart';

/// Modular layout customizer matching `cashew_home_edit.png`.
class HomeEditScreen extends ConsumerWidget {
  const HomeEditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final items = ref.watch(homeLayoutProvider);
    final notifier = ref.read(homeLayoutProvider.notifier);

    final enabledItems = items.where((item) => item.isEnabled).toList();
    final disabledItems = items.where((item) => !item.isEnabled).toList();

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: const Text('Ana Sayfayı Düzenle'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'Ana Sayfayı Düzenle',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ana sayfa bölümlerini sürükleyerek yeniden sıralayın ve '
                    'istediklerinizi etkinleştirip kapatın.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Aktif Bölümler',
            style: theme.textTheme.labelLarge?.copyWith(
              color: semantic.mutedText,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: enabledItems.length,
              onReorderItem: (oldIndex, newIndex) {
                AppHaptics.selection();
                notifier.reorderEnabled(oldIndex, newIndex);
              },
              itemBuilder: (context, index) {
                final item = enabledItems[index];
                final canDisable = enabledItems.length > 1;
                return Column(
                  key: ValueKey(item.type),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (index > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: Icon(
                        item.type.icon,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        item.type.labelTr,
                        style: theme.textTheme.titleMedium,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '${item.type.labelTr} bölümünü gizle',
                            onPressed: canDisable
                                ? () {
                                    AppHaptics.selection();
                                    notifier.toggleSection(item.type);
                                  }
                                : null,
                            icon: Icon(
                              Icons.remove_circle_rounded,
                              color: canDisable
                                  ? semantic.expense
                                  : semantic.mutedText.withValues(alpha: 0.4),
                            ),
                          ),
                          ReorderableDragStartListener(
                            index: index,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: semantic.mutedText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (disabledItems.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              'Gizli Bölümler',
              style: theme.textTheme.labelLarge?.copyWith(
                color: semantic.mutedText,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < disabledItems.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      key: ValueKey(disabledItems[i].type),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: Icon(
                        disabledItems[i].type.icon,
                        color: semantic.mutedText,
                      ),
                      title: Text(
                        disabledItems[i].type.labelTr,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: semantic.mutedText,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: '${disabledItems[i].type.labelTr} bölümünü ekle',
                        onPressed: () {
                          AppHaptics.selection();
                          notifier.toggleSection(disabledItems[i].type);
                        },
                        icon: Icon(
                          Icons.add_circle_rounded,
                          color: semantic.income,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
