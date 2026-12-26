import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/app_haptics.dart';
import 'notification_providers.dart';

Future<void> showNotificationSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    // Above the add button, which would cover the last options.
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => const NotificationSettingsSheet(),
  );
}

class NotificationSettingsSheet extends ConsumerStatefulWidget {
  const NotificationSettingsSheet({super.key});

  @override
  ConsumerState<NotificationSettingsSheet> createState() =>
      _NotificationSettingsSheetState();
}

class _NotificationSettingsSheetState
    extends ConsumerState<NotificationSettingsSheet> {
  bool _permissionDenied = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(notificationSettingsProvider).anyEnabled) {
      _checkPermission();
    }
  }

  Future<void> _checkPermission() async {
    final granted = await ref
        .read(notificationGatewayProvider)
        .requestPermission();
    if (mounted) {
      setState(() => _permissionDenied = !granted);
    }
  }

  void _update({
    bool? renewalReminders,
    int? daysBefore,
    bool? statementReminders,
    bool? statementWeekly,
  }) {
    AppHaptics.selection();
    ref
        .read(notificationSettingsProvider.notifier)
        .update(
          renewalReminders: renewalReminders,
          daysBefore: daysBefore,
          statementReminders: statementReminders,
          statementWeekly: statementWeekly,
        );
    if ((renewalReminders ?? false) || (statementReminders ?? false)) {
      _checkPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final settings = ref.watch(notificationSettingsProvider);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Bildirimler', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Kapat',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (_permissionDenied && settings.anyEnabled)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Bildirim izni kapalı. Android ayarlarından Kese için bildirimlere izin ver.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.warning,
                  ),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Abonelik yenilemeleri'),
              subtitle: const Text('Ödeme gününden önce, saat 10.00 civarında'),
              value: settings.renewalReminders,
              onChanged: (value) => _update(renewalReminders: value),
            ),
            if (settings.renewalReminders)
              Wrap(
                spacing: 8,
                children: [
                  for (final days in const [1, 3, 7])
                    ChoiceChip(
                      label: Text('$days gün önce'),
                      selected: settings.daysBefore == days,
                      onSelected: (_) => _update(daysBefore: days),
                    ),
                ],
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ekstre hatırlatması'),
              subtitle: Text(
                settings.statementWeekly
                    ? 'Her pazartesi, saat 10.00 civarında'
                    : 'Her ayın 1\'inde, saat 10.00 civarında',
              ),
              value: settings.statementReminders,
              onChanged: (value) => _update(statementReminders: value),
            ),
            if (settings.statementReminders)
              Wrap(
                spacing: 8,
                children: [
                  for (final (label, weekly) in const [
                    ('Her ay', false),
                    ('Her hafta', true),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: settings.statementWeekly == weekly,
                      onSelected: (_) => _update(statementWeekly: weekly),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
