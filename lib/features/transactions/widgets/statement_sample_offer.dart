import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../statement_file_picker.dart';
import 'statement_sample_screen.dart';

/// Invites the user to send a censored statement of an unsupported bank.
class StatementSampleOffer extends StatelessWidget {
  const StatementSampleOffer({super.key, this.file});

  /// The file that could not be read; without it one is picked first.
  final PickedStatementFile? file;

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
            Text(
              'Bankan listede yok mu?',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Bize örnek bir ekstre gönder, inceleyip bankanı ekleyelim.\n\n'
              'Adın, IBAN\'ın, numaralar, tutarlar, kişi ve işyeri adları '
              'telefonunda otomatik gizlenir. Dosyanın kendisi gönderilmez. '
              'Göndermeden önce ne gideceğini görürsün.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.mutedText,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                AppHaptics.light();
                showStatementSampleScreen(context, file: file);
              },
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: Text(
                file == null ? 'Dosya Seç ve Sansürle' : 'Bu Dosyayı Sansürle',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
