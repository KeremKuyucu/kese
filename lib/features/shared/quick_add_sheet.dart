import 'package:material_ui/material_ui.dart';

import '../../core/utils/app_haptics.dart';

/// Persistent quick-add chooser opened by the shell FloatingActionButton.
Future<void> showQuickAddSheet(
  BuildContext context, {
  VoidCallback? onAddExpense,
  VoidCallback? onAddIncome,
  VoidCallback? onAddTransfer,
  VoidCallback? onImportStatement,
  VoidCallback? onAddSubscription,
  VoidCallback? onAddBudget,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Hızlı Ekle',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _QuickAddTile(
                icon: Icons.receipt_long_rounded,
                title: 'Harcama Ekle',
                subtitle: 'Yeni bir gider veya taksitli işlem kaydet',
                onTap: () {
                  AppHaptics.light();
                  Navigator.of(sheetContext).pop();
                  onAddExpense?.call();
                },
              ),
              const SizedBox(height: 10),
              _QuickAddTile(
                icon: Icons.payments_outlined,
                title: 'Gelir Ekle',
                subtitle: 'Maaş, burs veya diğer gelirlerini kaydet',
                onTap: () {
                  AppHaptics.light();
                  Navigator.of(sheetContext).pop();
                  onAddIncome?.call();
                },
              ),
              const SizedBox(height: 10),
              _QuickAddTile(
                icon: Icons.swap_horiz_rounded,
                title: 'Aktarma Ekle',
                subtitle: 'Kendi hesapların arasında taşıdığın para',
                onTap: () {
                  AppHaptics.light();
                  Navigator.of(sheetContext).pop();
                  onAddTransfer?.call();
                },
              ),
              const SizedBox(height: 10),
              _QuickAddTile(
                icon: Icons.document_scanner_outlined,
                title: 'Ekstre Yükle',
                subtitle: 'PDF veya Excel ekstreden toplu harcama al',
                onTap: () {
                  AppHaptics.light();
                  Navigator.of(sheetContext).pop();
                  onImportStatement?.call();
                },
              ),
              const SizedBox(height: 10),
              _QuickAddTile(
                icon: Icons.autorenew_rounded,
                title: 'Abonelik Ekle',
                subtitle: 'Düzenli ödeme veya servis takibi başlat',
                onTap: () {
                  AppHaptics.light();
                  Navigator.of(sheetContext).pop();
                  onAddSubscription?.call();
                },
              ),
              const SizedBox(height: 10),
              _QuickAddTile(
                icon: Icons.pie_chart_outline_rounded,
                title: 'Bütçe Ekle',
                subtitle: 'Aylık gider limiti veya tasarruf hedefi tanımla',
                onTap: () {
                  AppHaptics.light();
                  Navigator.of(sheetContext).pop();
                  onAddBudget?.call();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _QuickAddTile extends StatelessWidget {
  const _QuickAddTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: scheme.primary),
        ),
        title: Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}
