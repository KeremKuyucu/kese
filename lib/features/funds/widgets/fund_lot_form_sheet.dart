import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/fund_lot.dart';
import '../../accounts/account_balances.dart';
import 'fund_lot_fields.dart';

Future<void> showFundLotFormSheet(
  BuildContext context, {
  required AccountBalance account,
  FundLot? initial,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Above the shell, whose add button would cover the form.
    useRootNavigator: true,
    builder: (_) => FundLotFormSheet(account: account, initial: initial),
  );
}

/// Adds a fund purchase to [account], or changes [initial].
class FundLotFormSheet extends ConsumerStatefulWidget {
  const FundLotFormSheet({super.key, required this.account, this.initial});

  final AccountBalance account;
  final FundLot? initial;

  @override
  ConsumerState<FundLotFormSheet> createState() => _FundLotFormSheetState();
}

class _FundLotFormSheetState extends ConsumerState<FundLotFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _draft = FundLotDraft(initial: widget.initial);
  late final String _id = widget.initial?.id ?? const Uuid().v4();

  /// Lira in the account that this purchase could have been paid with.
  late final double _available =
      widget.account.cash +
      (widget.initial?.paidFromBalance ?? false ? widget.initial!.cost : 0);
  late bool _paidFromBalance =
      widget.initial?.paidFromBalance ?? _available >= 0.005;
  bool _saving = false;

  /// What could not be done, shown above the buttons.
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() change, String error) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await change();
    } catch (cause) {
      debugPrint('$error $cause');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) return;
    AppHaptics.medium();
    final now = ref.read(clockProvider)();
    final lot = _draft.toLot(
      id: _id,
      accountId: widget.account.account.id,
      paidFromBalance: _paidFromBalance,
      createdAt: widget.initial?.createdAt ?? now,
      now: now,
    );
    await _run(
      () => ref.read(fundLotRepositoryProvider).saveLot(lot),
      'Fon kaydedilemedi. Tekrar dene.',
    );
  }

  Future<void> _delete() async {
    final target = widget.initial;
    if (target == null || _saving) return;
    AppHaptics.heavy();
    final repo = ref.read(fundLotRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    await _run(() async {
      await repo.softDeleteLot(target.id);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('${target.fundCode} alışı silindi.'),
          persist: false,
          action: SnackBarAction(
            label: 'Geri Al',
            onPressed: () => repo.saveLot(target),
          ),
        ),
      );
    }, 'Fon silinemedi. Tekrar dene.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final isEditing = widget.initial != null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing ? 'Alışı Düzenle' : 'Fon veya Altın Ekle',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                widget.account.account.name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final kind in FundKind.values)
                    ChoiceChip(
                      label: Text(kind.labelTr),
                      selected: _draft.kind == kind,
                      onSelected: (_) {
                        AppHaptics.selection();
                        setState(() => _draft.kind = kind);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              FundLotFields(
                draft: _draft,
                costError: (cost) =>
                    _paidFromBalance && cost > _available + 0.005
                    ? 'Hesapta bu kadar TL yok. Aşağıdaki seçeneği kapat.'
                    : null,
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hesaptaki TL ile alındı'),
                subtitle: Text(
                  'Açıksa maliyet, hesaptaki '
                  '${AppFormatters.currency(_available)} içinden düşülür.',
                ),
                value: _paidFromBalance,
                onChanged: (value) {
                  AppHaptics.selection();
                  setState(() => _paidFromBalance = value);
                },
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.expense,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Kaydet'),
              ),
              if (isEditing) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _delete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: semantic.expense,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  label: const Text('Alışı Sil'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
