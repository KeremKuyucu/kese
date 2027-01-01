import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/telemetry/telemetry_setting.dart';
import '../../core/utils/app_haptics.dart';

Future<void> showPrivacySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    // Above the add button, which would cover the switch.
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => const PrivacySheet(),
  );
}

class PrivacySheet extends ConsumerWidget {
  const PrivacySheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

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
                  child: Text('Gizlilik', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Kapat',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Kullanım ve hata bilgisi gönder'),
              subtitle: const Text(
                'Uygulamanın açıldığını ve hataların türünü hesap kimliğinle birlikte geliştiriciye bildirir. Harcamaların, işyerleri ve banka hesapların gönderilmez.',
              ),
              value: ref.watch(telemetrySettingProvider),
              onChanged: (value) {
                AppHaptics.selection();
                ref.read(telemetrySettingProvider.notifier).setEnabled(value);
              },
            ),
          ],
        ),
      ),
    );
  }
}
