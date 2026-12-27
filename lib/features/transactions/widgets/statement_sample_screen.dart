import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../data/remote/statement_sample_sender.dart';
import '../statement_file_picker.dart';
import '../statement_reader/local_statement_reader.dart';
import '../statement_reader/statement_sample.dart';

/// Shows the censored statement and sends it only when the user agrees.
Future<void> showStatementSampleScreen(
  BuildContext context, {
  PickedStatementFile? file,
}) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => StatementSampleScreen(file: file),
    ),
  );
}

class StatementSampleScreen extends ConsumerStatefulWidget {
  const StatementSampleScreen({super.key, this.file});

  final PickedStatementFile? file;

  @override
  ConsumerState<StatementSampleScreen> createState() =>
      _StatementSampleScreenState();
}

class _StatementSampleScreenState extends ConsumerState<StatementSampleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _bankController = TextEditingController();
  StatementSample? _sample;

  /// Rows the user hid completely.
  final Set<int> _hiddenRows = {};
  bool _reading = false;
  bool _sending = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _load(widget.file, isFirst: true),
    );
  }

  @override
  void dispose() {
    _bankController.dispose();
    super.dispose();
  }

  Future<void> _load(PickedStatementFile? given, {bool isFirst = false}) async {
    setState(() {
      _reading = true;
      _errorMessage = null;
    });
    try {
      final file =
          given ??
          await ref.read(statementFilePickerProvider).pickStatementFile();
      if (file == null) {
        // Nothing was picked on the way in, so there is nothing to show.
        if (isFirst && mounted) Navigator.of(context).pop();
        return;
      }
      final sample = await buildStatementSample(
        file.bytes,
        ownerNames: ref.read(statementOwnerNamesProvider),
        now: ref.read(nowProvider),
      );
      if (!mounted) return;
      setState(() {
        _sample = sample;
        _hiddenRows.clear();
      });
    } catch (error) {
      if (mounted) setState(() => _errorMessage = error.toString());
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  List<SampleRow> _rowsOf(StatementSample sample) => [
    for (final (index, row) in sample.rows.indexed)
      _hiddenRows.contains(index) ? row.hidden : row,
  ];

  Future<void> _send(StatementSample sample) async {
    if (_sending || !(_formKey.currentState?.validate() ?? false)) return;
    AppHaptics.medium();
    setState(() {
      _sending = true;
      _errorMessage = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref
          .read(statementSampleSenderProvider)
          .send(
            bankName: _bankController.text.trim(),
            sample: StatementSample(
              fileType: sample.fileType,
              rows: _rowsOf(sample),
            ),
          );
    } catch (error) {
      debugPrint('Örnek ekstre gönderilemedi: $error');
      if (mounted) {
        setState(() {
          _sending = false;
          _errorMessage = '$error'.contains('sample_limit')
              ? 'Bugün yeterince örnek gönderdin. Yarın tekrar dene.'
              : 'Gönderilemedi. İnternet bağlantını kontrol edip tekrar dene.';
        });
      }
      return;
    }
    if (mounted) navigator.pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Teşekkürler! Sansürlü örneğin bize ulaştı.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final sample = _sample;
    return Scaffold(
      appBar: AppBar(title: const Text('Örnek Ekstre Gönder')),
      bottomNavigationBar: sample == null
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  12 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: FilledButton.icon(
                  onPressed: _sending || _reading ? null : () => _send(sample),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _sending ? 'Gönderiliyor...' : 'Sansürlü Hâlini Gönder',
                  ),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_reading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_errorMessage case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: semantic.expense,
                ),
              ),
            ),
          if (sample != null) ...[
            Text(
              'Yalnızca aşağıda gördüklerin gönderilir.',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Gizlenen kelimeler "xxx", rakamlar "0" oldu. Banka terimleri '
              've işlem tarihleri, düzeni anlayabilmemiz için kaldı. Yazıların '
              'sayfadaki yerleri de gider. Gitmesini '
              'istemediğin bir satır varsa dokun, tamamı gizlensin.\n\n'
              'Örnek, hesabınla birlikte sunucumuzda saklanır ve yalnızca '
              'bankanı eklemek için kullanılır.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.mutedText,
              ),
            ),
            const SizedBox(height: 14),
            Form(
              key: _formKey,
              child: TextFormField(
                controller: _bankController,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Banka adı',
                  hintText: 'Örn: Garanti BBVA',
                  counterText: '',
                  prefixIcon: Icon(Icons.account_balance_outlined),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Hangi banka olduğunu yaz.'
                    : null,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, row) in _rowsOf(sample).indexed)
                    InkWell(
                      onTap: _sending
                          ? null
                          : () {
                              AppHaptics.selection();
                              setState(() {
                                if (!_hiddenRows.remove(index)) {
                                  _hiddenRows.add(index);
                                }
                              });
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Text(
                          row.preview,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            color: _hiddenRows.contains(index)
                                ? semantic.mutedText
                                : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (!_reading) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _sending ? null : () => _load(null),
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              label: Text(sample == null ? 'Dosya Seç' : 'Başka Dosya Seç'),
            ),
          ],
        ],
      ),
    );
  }
}
