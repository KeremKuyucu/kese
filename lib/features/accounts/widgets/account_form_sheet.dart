import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/account.dart';
import '../../../domain/models/fund_lot.dart';
import '../../funds/widgets/fund_lot_fields.dart';
import '../../funds/widgets/fund_lot_form_sheet.dart';
import '../../transactions/statement_reader/statement_parser.dart';
import '../account_balances.dart';

Future<void> showAccountFormSheet(
  BuildContext context, {
  AccountBalance? initial,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Above the shell, whose add button would cover the form.
    useRootNavigator: true,
    builder: (_) => AccountFormSheet(initial: initial),
  );
}

/// Adds an account, or corrects the balance of [initial].
class AccountFormSheet extends ConsumerStatefulWidget {
  const AccountFormSheet({super.key, this.initial});

  final AccountBalance? initial;

  @override
  ConsumerState<AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<AccountFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late AccountKind _kind;
  String? _bank;
  bool _saving = false;

  /// The first purchase of a new account that holds a fund, `null` for lira.
  FundLotDraft? _fund;

  // Kept for the next try when saving fails halfway.
  final String _newId = const Uuid().v4();
  final String _newLotId = const Uuid().v4();

  /// What could not be done, shown above the buttons.
  String? _error;

  Account? get _account => widget.initial?.account;
  bool get _hasFunds => widget.initial?.funds.isNotEmpty ?? false;

  /// Shown when the name is left empty.
  String get _suggestedName {
    final bank = _bank;
    if (bank == null) return _kind.labelTr;
    return _kind == AccountKind.bank ? bank : '$bank ${_kind.labelTr}';
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _account?.name ?? '');
    _balanceController = TextEditingController(
      text:
          widget.initial?.cash.toStringAsFixed(2).replaceAll('.', ',') ?? '',
    );
    _kind = _account?.kind ?? AccountKind.bank;
    _bank = _account?.bank;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    _fund?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) return;
    AppHaptics.medium();
    setState(() {
      _saving = true;
      _error = null;
    });

    final now = ref.read(clockProvider)();
    final typed = _nameController.text.trim();
    final name = typed.isEmpty ? _suggestedName : typed;
    final fund = _fund;
    // Next to a fund there may be no lira at all.
    final balance = AppFormatters.parseAmount(_balanceController.text) ?? 0;
    final initial = widget.initial;

    Account account;
    if (initial == null) {
      account = Account(
        id: _newId,
        name: name,
        kind: _kind,
        bank: _bank,
        balance: balance,
        balanceDate: DateTime(now.year, now.month, now.day),
        balanceSetAt: now,
        createdAt: now,
        updatedAt: now,
      );
    } else {
      account = initial.account.copyWith(name: name);
      // Renaming alone must not make an old balance look current.
      if ((balance - initial.cash).abs() >= 0.005) {
        final spent = spentOnFunds(
          initial.funds.map((holding) => holding.lot),
          account.id,
        );
        account = account.withBalance(
          balance + spent,
          date: now,
          setAt: now,
          isFromStatement: false,
        );
      }
    }
    try {
      await ref.read(accountRepositoryProvider).saveAccounts([account]);
      if (fund != null) {
        final lot = fund.toLot(
          id: _newLotId,
          accountId: account.id,
          paidFromBalance: false,
          createdAt: now,
          now: now,
        );
        await ref.read(fundLotRepositoryProvider).saveLot(lot);
      }
    } catch (error) {
      debugPrint('Hesap kaydedilemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Hesap kaydedilemedi. Tekrar dene.';
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// Leaves this form, whose balance the purchase may change.
  void _addFund() {
    final initial = widget.initial;
    if (initial == null || _saving) return;
    final navigator = Navigator.of(context);
    navigator.pop();
    showFundLotFormSheet(navigator.context, account: initial);
  }

  void _setFundKind(FundKind? kind) {
    AppHaptics.selection();
    final old = _fund;
    setState(() {
      if (kind == null) {
        _fund = null;
      } else if (old == null) {
        _fund = FundLotDraft(kind: kind);
      } else {
        old.kind = kind;
      }
    });
    if (kind == null && old != null) {
      // Its fields are still on screen until the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  Future<void> _delete() async {
    final target = _account;
    if (target == null || _saving) return;
    AppHaptics.heavy();
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(accountRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await repo.softDeleteAccount(target.id);
    } catch (error) {
      debugPrint('Hesap silinemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Hesap silinemedi. Tekrar dene.';
        });
      }
      return;
    }
    if (mounted) navigator.pop();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('"${target.name}" silindi.'),
        persist: false,
        action: SnackBarAction(
          label: 'Geri Al',
          onPressed: () => repo.saveAccounts([target]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final isEditing = _account != null;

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
                      isEditing ? 'Hesabı Düzenle' : 'Yeni Hesap',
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
              // What a statement updates is decided once, when adding.
              if (!isEditing) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final kind in AccountKind.values)
                      ChoiceChip(
                        label: Text(kind.labelTr),
                        selected: _kind == kind,
                        onSelected: (_) {
                          if (kind == AccountKind.bank) _setFundKind(null);
                          AppHaptics.selection();
                          setState(() => _kind = kind);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Banka', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final bank in [...supportedBanks, null])
                      ChoiceChip(
                        label: Text(bank ?? 'Diğer'),
                        selected: _bank == bank,
                        onSelected: (_) {
                          AppHaptics.selection();
                          setState(() => _bank = bank);
                        },
                      ),
                  ],
                ),
                if (_kind != AccountKind.bank) ...[
                  const SizedBox(height: 14),
                  Text('Birikim türü', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final kind in [null, ...FundKind.values])
                        ChoiceChip(
                          label: Text(kind?.labelTr ?? 'TL'),
                          selected: _fund?.kind == kind,
                          onSelected: (_) => _setFundKind(kind),
                        ),
                    ],
                  ),
                ],
                if (_fund case final fund?) ...[
                  const SizedBox(height: 14),
                  FundLotFields(draft: fund),
                ],
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _balanceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: _fund != null || _hasFunds
                      ? 'Hesaptaki TL (fonlar hariç)'
                      : 'Şu anki bakiye',
                  hintText: _fund != null ? '0' : null,
                  prefixText: '₺ ',
                ),
                validator: (value) =>
                    !(_fund != null && (value ?? '').trim().isEmpty) &&
                        AppFormatters.parseAmount(value ?? '') == null
                    ? 'Geçerli bir tutar gir.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Ad',
                  hintText: _suggestedName,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _bank == null
                    ? 'Bu hesabın bakiyesini sen güncellersin.'
                    : _kind == AccountKind.bank
                    ? '$_bank ekstresi yükledikçe bakiye kendiliğinden '
                          'güncellenir.'
                    : '$_bank ekstresindeki ${_kind.labelTr.toLowerCase()} '
                          'aktarımları eklenir veya düşülür. '
                          '${_fund != null || _hasFunds ? 'Fonların değeri her gün son fiyatla güncellenir.' : 'Kazancı veya kaybı sen düzeltirsin.'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
              if (_account != null && _kind != AccountKind.bank) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _saving ? null : _addFund,
                    icon: const Icon(Icons.add_chart_rounded, size: 19),
                    label: const Text('Fon veya altın ekle'),
                  ),
                ),
              ],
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
                  label: const Text('Hesabı Sil'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
