import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/transfer.dart';
import '../../transactions/transactions_providers.dart';
import '../account_balances.dart';
import '../transfers_providers.dart';
import 'account_field.dart';
import 'accounts_card.dart';

/// Opens the create/edit transfer modal bottom sheet.
Future<void> showTransferFormSheet(
  BuildContext context, {
  Transfer? initial,
  DateTime? initialDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (_) =>
        TransferFormSheet(initial: initial, initialDate: initialDate),
  );
}

class TransferFormSheet extends ConsumerStatefulWidget {
  const TransferFormSheet({super.key, this.initial, this.initialDate});

  final Transfer? initial;
  final DateTime? initialDate;

  @override
  ConsumerState<TransferFormSheet> createState() => _TransferFormSheetState();
}

class _TransferFormSheetState extends ConsumerState<TransferFormSheet> {
  static const Uuid _uuid = Uuid();

  /// Stands for an account that is not in the app; `null` is not chosen yet.
  static const String _other = '';

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late DateTime _date;
  String? _from;
  String? _to;
  bool _saving = false;
  bool _saveFailed = false;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _amountController = TextEditingController(
      text: initial?.amount.toStringAsFixed(2).replaceAll('.', ',') ?? '',
    );
    _noteController = TextEditingController(text: initial?.note ?? '');
    _date = initial?.date ?? widget.initialDate ?? ref.read(nowProvider);
    _from = initial == null
        ? lastUsedAccountId(ref)
        : initial.fromAccountId ?? _other;
    _to = initial == null ? null : initial.toAccountId ?? _other;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) {
      return;
    }
    AppHaptics.medium();
    setState(() {
      _saving = true;
      _saveFailed = false;
    });

    final filter = ref.read(transactionsFilterProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final router = GoRouter.of(context);
    final note = _noteController.text.trim();
    final now = ref.read(clockProvider)();
    final transfer = Transfer(
      id: widget.initial?.id ?? _uuid.v4(),
      date: DateTime(_date.year, _date.month, _date.day),
      amount: AppFormatters.parseAmount(_amountController.text)!,
      fromAccountId: _from == _other ? null : _from,
      toAccountId: _to == _other ? null : _to,
      note: note.isEmpty ? null : note,
      createdAt: widget.initial?.createdAt ?? now,
      updatedAt: now,
    );
    try {
      await ref.read(transferRepositoryProvider).saveTransfer(transfer);
    } catch (error) {
      debugPrint('Aktarma kaydedilemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
      return;
    }
    if (mounted) {
      navigator.pop();
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Aktarma kaydedildi.'),
        persist: false,
        action: SnackBarAction(
          label: 'Göster',
          onPressed: () {
            AppHaptics.light();
            filter.showMonth(TransactionsTab.transfers, transfer.date);
            router.go(AppRoutes.transactions);
          },
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final target = widget.initial;
    if (target == null || _saving) {
      return;
    }
    AppHaptics.heavy();
    setState(() => _saving = true);

    final repository = ref.read(transferRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await repository.softDeleteTransfer(target.id);
    if (mounted) {
      navigator.pop();
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Aktarma silindi.'),
        persist: false,
        action: SnackBarAction(
          label: 'Geri Al',
          onPressed: () {
            AppHaptics.light();
            repository.saveTransfer(target);
          },
        ),
      ),
    );
  }

  Widget _accountDropdown({
    required String label,
    required List<AccountBalance> accounts,
    required String? value,
    required ValueChanged<String?> onChanged,
    required String? Function(String? value) validator,
  }) {
    // An account deleted since then has to be chosen again.
    final isKnown =
        value == _other || accounts.any((a) => a.account.id == value);
    return DropdownButtonFormField<String>(
      initialValue: isKnown ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.account_balance_outlined),
      ),
      items: [
        // Only lira can be moved; funds have to be sold first.
        for (final AccountBalance(:account, :cash) in accounts)
          DropdownMenuItem(
            value: account.id,
            child: Row(
              children: [
                Icon(accountIcon(account.kind), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${account.name} • ${AppFormatters.currency(cash)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        const DropdownMenuItem(value: _other, child: Text(otherAccountLabel)),
      ],
      validator: validator,
      onChanged: (value) {
        AppHaptics.selection();
        onChanged(value);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final accounts = ref.watch(accountBalancesProvider);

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
                      _isEditing ? 'Aktarmayı Düzenle' : 'Yeni Aktarma',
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
                accounts.isEmpty
                    ? 'Önce Bütçeler sayfasından bir hesap ekle.'
                    : 'Harcamaya ve gelire katılmaz, yalnızca hesap '
                          'bakiyelerini değiştirir.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Tutar (₺)',
                  hintText: '0,00',
                  prefixText: '₺ ',
                ),
                validator: (value) {
                  final parsed = AppFormatters.parseAmount(value ?? '');
                  if (parsed == null || parsed <= 0) {
                    return '0\'dan büyük geçerli bir tutar girin.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              _accountDropdown(
                label: 'Çıktığı hesap',
                accounts: accounts,
                value: _from,
                onChanged: (value) => _from = value,
                validator: (value) =>
                    value == null ? 'Paranın çıktığı hesabı seç.' : null,
              ),
              const SizedBox(height: 12),
              _accountDropdown(
                label: 'Girdiği hesap',
                accounts: accounts,
                value: _to,
                onChanged: (value) => _to = value,
                validator: (value) {
                  if (value == null) return 'Paranın girdiği hesabı seç.';
                  if (value != _from) return null;
                  return value == _other
                      ? 'En az biri uygulamadaki bir hesabın olmalı.'
                      : 'İki hesap aynı olamaz.';
                },
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Tarih',
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(AppFormatters.fullDate(_date)),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'Not (Opsiyonel)',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
              ),
              if (_saveFailed) ...[
                const SizedBox(height: 12),
                Text(
                  'Aktarma kaydedilemedi. Tekrar dene.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.expense,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  _isEditing ? 'Değişiklikleri Kaydet' : 'Aktarmayı Kaydet',
                ),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _delete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: semantic.expense,
                    side: BorderSide(
                      color: semantic.expense.withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  label: const Text('Aktarmayı Sil'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
