import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/categories.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/income.dart';
import '../../../domain/repositories/income_repository.dart';
import '../../accounts/widgets/account_field.dart';
import '../../transactions/transactions_providers.dart';

/// Opens the create/edit income modal bottom sheet.
Future<void> showIncomeFormSheet(
  BuildContext context, {
  Income? initialIncome,
  DateTime? initialDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        IncomeFormSheet(initialIncome: initialIncome, initialDate: initialDate),
  );
}

/// Deletes [income] and offers to restore it.
Future<void> deleteIncomeWithUndo(
  Income income, {
  required IncomeRepository repository,
  required ScaffoldMessengerState messenger,
}) async {
  await repository.softDeleteIncome(income.id);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        income.repeatDay == null
            ? '"${income.description}" silindi.'
            : '"${income.description}" silindi, artık her ay eklenmeyecek.',
      ),
      persist: false,
      action: SnackBarAction(
        label: 'Geri Al',
        onPressed: () {
          AppHaptics.light();
          repository.saveIncome(income);
        },
      ),
    ),
  );
}

class IncomeFormSheet extends ConsumerStatefulWidget {
  const IncomeFormSheet({super.key, this.initialIncome, this.initialDate});

  final Income? initialIncome;
  final DateTime? initialDate;

  @override
  ConsumerState<IncomeFormSheet> createState() => _IncomeFormSheetState();
}

class _IncomeFormSheetState extends ConsumerState<IncomeFormSheet> {
  static const Uuid _uuid = Uuid();

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descController;
  late final TextEditingController _amountController;
  late String _category;
  late DateTime _date;
  late bool _repeats;
  String? _accountId;
  bool _userChoseRepeat = false;
  bool _saving = false;
  bool _saveFailed = false;

  bool get _isEditing => widget.initialIncome != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialIncome;
    _descController = TextEditingController(text: initial?.description ?? '');
    _amountController = TextEditingController(
      text: initial?.amount.toStringAsFixed(2).replaceAll('.', ',') ?? '',
    );
    _category = initial?.category ?? IncomeCategories.all.first.key;
    _date = initial?.date ?? widget.initialDate ?? ref.read(clockProvider)();

    _accountId = initial == null ? lastUsedAccountId(ref) : initial.accountId;
    _repeats = initial == null
        ? IncomeCategories.isUsuallyMonthly(_category)
        : initial.repeatDay != null;
  }

  @override
  void dispose() {
    _descController.dispose();
    _amountController.dispose();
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

  int get _repeatDay {
    final initial = widget.initialIncome;
    // A 31st shortened to 28 February must go back to the 31st in March.
    final keepsDay = initial != null && DateUtils.isSameDay(initial.date, _date);
    return keepsDay ? initial.repeatDay ?? _date.day : _date.day;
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

    final now = ref.read(nowProvider);
    final filter = ref.read(transactionsFilterProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final router = GoRouter.of(context);
    final date = _date;
    final typed = _descController.text.trim();
    try {
      await ref
          .read(incomeRepositoryProvider)
          .saveIncome(
            Income(
              id: widget.initialIncome?.id ?? _uuid.v4(),
              date: DateTime(_date.year, _date.month, _date.day),
              description: typed.isEmpty ? _category : typed,
              amount: AppFormatters.parseAmount(_amountController.text)!,
              currency: widget.initialIncome?.currency ?? 'TRY',
              category: _category,
              bankDescription: widget.initialIncome?.bankDescription,
              repeatDay: _repeats ? _repeatDay : null,
              accountId: _accountId,
              createdAt:
                  widget.initialIncome?.createdAt ?? ref.read(clockProvider)(),
              updatedAt: now,
            ),
          );
    } catch (error) {
      debugPrint('Gelir kaydedilemedi: $error');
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
    // Incomes are listed apart from expenses, so show where the record went.
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Gelir kaydedildi.'),
        persist: false,
        action: SnackBarAction(
          label: 'Göster',
          onPressed: () {
            AppHaptics.light();
            filter.showMonth(TransactionsTab.incomes, date);
            router.go(AppRoutes.transactions);
          },
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final target = widget.initialIncome;
    if (target == null || _saving) {
      return;
    }
    AppHaptics.heavy();
    setState(() => _saving = true);

    final repo = ref.read(incomeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await deleteIncomeWithUndo(target, repository: repo, messenger: messenger);
    if (mounted) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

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
                      _isEditing ? 'Geliri Düzenle' : 'Yeni Gelir',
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
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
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
              TextFormField(
                controller: _descController,
                decoration: const InputDecoration(
                  labelText: 'Açıklama (Opsiyonel)',
                  hintText: 'Örn: KYK kredisi',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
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
              if (widget.initialIncome?.bankDescription == null)
                AccountField(
                  label: 'Yatan Hesap (Opsiyonel)',
                  accountId: _accountId,
                  onChanged: (id) => setState(() => _accountId = id),
                ),
              const SizedBox(height: 16),
              Text('Gelir Türü', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final meta in IncomeCategories.all)
                    ChoiceChip(
                      selected: _category == meta.key,
                      avatar: Icon(meta.icon, size: 16, color: meta.color),
                      label: Text(meta.label),
                      onSelected: (_) {
                        AppHaptics.selection();
                        setState(() {
                          _category = meta.key;
                          if (!_isEditing && !_userChoseRepeat) {
                            _repeats = IncomeCategories.isUsuallyMonthly(
                              meta.key,
                            );
                          }
                        });
                      },
                    ),
                ],
              ),
              if (_category == IncomeCategories.refund) ...[
                const SizedBox(height: 8),
                Text(
                  'Gelire katılmaz, o ayın harcamasından düşülür.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.semanticColors.mutedText,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Her ay otomatik ekle'),
                subtitle: Text(
                  _repeats
                      ? 'Her ayın $_repeatDay. günü aynı tutarla eklenir'
                      : 'Yalnızca bu kayıt eklenir',
                ),
                value: _repeats,
                onChanged: (value) {
                  AppHaptics.selection();
                  setState(() {
                    _repeats = value;
                    _userChoseRepeat = true;
                  });
                },
              ),
              if (_saveFailed) ...[
                const SizedBox(height: 12),
                Text(
                  'Gelir kaydedilemedi. Tekrar dene.',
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
                  _isEditing ? 'Değişiklikleri Kaydet' : 'Geliri Kaydet',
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
                  label: const Text('Geliri Sil'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
