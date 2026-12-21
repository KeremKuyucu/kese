import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/expense.dart';

/// Opens the create/edit expense modal bottom sheet.
Future<void> showExpenseFormSheet(
  BuildContext context, {
  Expense? initialExpense,
  DateTime? initialDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => ExpenseFormSheet(
      initialExpense: initialExpense,
      initialDate: initialDate,
    ),
  );
}

class ExpenseFormSheet extends ConsumerStatefulWidget {
  const ExpenseFormSheet({super.key, this.initialExpense, this.initialDate});

  final Expense? initialExpense;
  final DateTime? initialDate;

  @override
  ConsumerState<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<ExpenseFormSheet> {
  static final RegExp _installmentRegex = RegExp(r'^\d+/\d+$');
  static const Uuid _uuid = Uuid();

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descController;
  late final TextEditingController _amountController;
  late final TextEditingController _installmentController;
  late String _category;
  late DateTime _selectedDate;
  bool _saving = false;

  bool get _isEditing => widget.initialExpense != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialExpense;
    _descController = TextEditingController(text: initial?.description ?? '');
    _amountController = TextEditingController(
      text: initial != null
          ? initial.amount.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _installmentController = TextEditingController(
      text: initial?.installment ?? '',
    );
    _category = initial?.category ?? ExpenseCategories.all.first.key;
    _selectedDate = initial?.date ?? widget.initialDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _descController.dispose();
    _amountController.dispose();
    _installmentController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) {
      return;
    }
    AppHaptics.medium();
    setState(() => _saving = true);

    final amount = AppFormatters.parseAmount(_amountController.text)!;
    final installmentRaw = _installmentController.text.trim();
    final installment = installmentRaw.isEmpty ? null : installmentRaw;
    final now = ref.read(nowProvider);
    final repo = ref.read(expenseRepositoryProvider);

    if (_isEditing) {
      final updated = widget.initialExpense!.copyWith(
        description: _descController.text.trim(),
        amount: amount,
        category: _category,
        date: _selectedDate,
        installment: installment,
        clearInstallment: installment == null,
        updatedAt: now,
        isSynced: false,
      );
      await repo.updateExpense(updated);
    } else {
      final expense = Expense(
        id: _uuid.v4(),
        date: _selectedDate,
        description: _descController.text.trim(),
        amount: amount,
        currency: 'TRY',
        category: _category,
        installment: installment,
        createdAt: now,
        updatedAt: now,
        isSynced: false,
      );
      await repo.addExpense(expense);
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final target = widget.initialExpense;
    if (target == null || _saving) {
      return;
    }
    AppHaptics.heavy();
    setState(() => _saving = true);

    final repo = ref.read(expenseRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await repo.softDeleteExpense(target.id);

    if (mounted) {
      navigator.pop();
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('"${target.description}" silindi.'),
        action: SnackBarAction(
          label: 'Geri Al',
          onPressed: () {
            AppHaptics.light();
            repo.addExpense(target.copyWith(clearDeletedAt: true));
          },
        ),
      ),
    );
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
                      _isEditing ? 'Harcamayı Düzenle' : 'Yeni Harcama',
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
                controller: _descController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Açıklama',
                  hintText: 'Örn: Migros Haftalık Market',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Lütfen bir açıklama girin.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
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
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Tarih',
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(AppFormatters.fullDate(_selectedDate)),
                ),
              ),
              const SizedBox(height: 16),
              Text('Kategori', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final meta in ExpenseCategories.all)
                    ChoiceChip(
                      selected: _category == meta.key,
                      avatar: Icon(meta.icon, size: 16, color: meta.color),
                      label: Text(meta.label),
                      onSelected: (_) {
                        AppHaptics.selection();
                        setState(() => _category = meta.key);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _installmentController,
                decoration: const InputDecoration(
                  labelText: 'Taksit (Opsiyonel)',
                  hintText: 'Örn: 2/6',
                  prefixIcon: Icon(Icons.credit_card_outlined),
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return null;
                  }
                  if (!_installmentRegex.hasMatch(trimmed)) {
                    return 'Taksit formatı "2/6" şeklinde olmalıdır.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  _isEditing ? 'Değişiklikleri Kaydet' : 'Harcamayı Kaydet',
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
                  label: const Text('Harcamayı Sil'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
