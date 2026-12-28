import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/budget.dart';

/// Opens the create/edit budget modal bottom sheet aligned with `public.budgets`
/// and `cashew_budget_add.png`.
Future<void> showBudgetFormSheet(
  BuildContext context, {
  Budget? initialBudget,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => BudgetFormSheet(initialBudget: initialBudget),
  );
}

class BudgetFormSheet extends ConsumerStatefulWidget {
  const BudgetFormSheet({super.key, this.initialBudget});

  final Budget? initialBudget;

  @override
  ConsumerState<BudgetFormSheet> createState() => _BudgetFormSheetState();
}

class _BudgetFormSheetState extends ConsumerState<BudgetFormSheet> {
  static const Uuid _uuid = Uuid();

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late BudgetType _budgetType;
  late BudgetPeriodType _periodType;
  late DateTime _startDate;
  DateTime? _endDate;
  late String _colorHex;
  late CategoryFilterMode _categoryFilterMode;
  late Set<String> _selectedCategories;
  bool _saving = false;

  /// What could not be done, shown above the buttons.
  String? _error;

  bool get _isEditing => widget.initialBudget != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialBudget;
    final now = DateTime.now();
    _nameController = TextEditingController(text: initial?.name ?? '');
    _amountController = TextEditingController(
      text: initial != null
          ? initial.amountLimit.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _budgetType = initial?.budgetType ?? BudgetType.expense;
    _periodType = initial?.periodType ?? BudgetPeriodType.monthly;
    _startDate = initial?.startDate ?? DateTime(now.year, now.month, 1);
    _endDate = initial?.endDate;
    _colorHex = initial?.colorHex ?? BudgetPalette.hexColors.first;
    _categoryFilterMode = initial?.categoryFilterMode ?? CategoryFilterMode.all;
    _selectedCategories = Set<String>.from(initial?.categories ?? const []);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      });
    }
  }

  Future<void> _pickEndDate() async {
    final initial = _endDate != null && !_endDate!.isBefore(_startDate)
        ? _endDate!
        : _startDate.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _startDate,
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) {
      setState(() => _endDate = picked);
    }
  }

  void _toggleIncludeCategory(String key) {
    AppHaptics.selection();
    setState(() {
      if (_categoryFilterMode != CategoryFilterMode.include) {
        _categoryFilterMode = CategoryFilterMode.include;
        _selectedCategories = {key};
      } else if (_selectedCategories.contains(key)) {
        _selectedCategories.remove(key);
        if (_selectedCategories.isEmpty) {
          _categoryFilterMode = CategoryFilterMode.all;
        }
      } else {
        _selectedCategories.add(key);
      }
    });
  }

  void _toggleExcludeCategory(String key) {
    AppHaptics.selection();
    setState(() {
      if (_categoryFilterMode != CategoryFilterMode.exclude) {
        _categoryFilterMode = CategoryFilterMode.exclude;
        _selectedCategories = {key};
      } else if (_selectedCategories.contains(key)) {
        _selectedCategories.remove(key);
        if (_selectedCategories.isEmpty) {
          _categoryFilterMode = CategoryFilterMode.all;
        }
      } else {
        _selectedCategories.add(key);
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) {
      return;
    }
    AppHaptics.medium();
    setState(() {
      _saving = true;
      _error = null;
    });

    final limit = AppFormatters.parseAmount(_amountController.text)!;
    final now = ref.read(nowProvider);
    final repo = ref.read(budgetRepositoryProvider);

    final effectiveMode =
        _budgetType == BudgetType.savings || _selectedCategories.isEmpty
        ? CategoryFilterMode.all
        : _categoryFilterMode;
    final effectiveCategories = effectiveMode == CategoryFilterMode.all
        ? const <String>[]
        : _selectedCategories.toList();
    final effectiveEndDate = _periodType == BudgetPeriodType.custom
        ? (_endDate != null && !_endDate!.isBefore(_startDate)
              ? _endDate!
              : _startDate.add(const Duration(days: 30)))
        : null;

    try {
      if (_isEditing) {
        final updated = widget.initialBudget!.copyWith(
          name: _nameController.text.trim(),
          budgetType: _budgetType,
          amountLimit: limit,
          currency: widget.initialBudget!.currency,
          periodType: _periodType,
          startDate: _startDate,
          endDate: effectiveEndDate,
          clearEndDate: effectiveEndDate == null,
          categoryFilterMode: effectiveMode,
          categories: effectiveCategories,
          colorHex: _colorHex,
          updatedAt: now,
          isSynced: false,
        );
        await repo.updateBudget(updated);
      } else {
        final budget = Budget(
          id: _uuid.v4(),
          name: _nameController.text.trim(),
          budgetType: _budgetType,
          amountLimit: limit,
          currency: 'TRY',
          periodType: _periodType,
          startDate: _startDate,
          endDate: effectiveEndDate,
          categoryFilterMode: effectiveMode,
          categories: effectiveCategories,
          colorHex: _colorHex,
          createdAt: now,
          updatedAt: now,
          isSynced: false,
        );
        await repo.addBudget(budget);
      }
    } catch (error) {
      debugPrint('Bütçe kaydedilemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Bütçe kaydedilemedi. Tekrar dene.';
        });
      }
      return;
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final selectedColor = BudgetPalette.colorFromHex(_colorHex);
    final previewEnd = _periodType == BudgetPeriodType.custom
        ? (_endDate ?? _startDate.add(const Duration(days: 30)))
        : null;
    final previewBudget = Budget(
      id: 'preview',
      name: '',
      amountLimit: 1,
      periodType: _periodType,
      startDate: _startDate,
      endDate: previewEnd,
      createdAt: _startDate,
      updatedAt: _startDate,
    );
    final (rangeStart, rangeEnd) = previewBudget.currentPeriodRange(
      ref.watch(nowProvider),
    );

    final isInclude = _categoryFilterMode == CategoryFilterMode.include;
    final isExclude = _categoryFilterMode == CategoryFilterMode.exclude;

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
                      _isEditing ? 'Bütçeyi Düzenle' : 'Bütçe ekle',
                      style: theme.textTheme.headlineMedium,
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
              const SizedBox(height: 14),
              SegmentedButton<BudgetType>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: BudgetType.expense,
                    icon: Icon(
                      Icons.arrow_drop_down_rounded,
                      color: semantic.expense,
                    ),
                    label: const Text(
                      'Gider Bütçesi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment(
                    value: BudgetType.savings,
                    icon: Icon(
                      Icons.arrow_drop_up_rounded,
                      color: semantic.income,
                    ),
                    label: const Text(
                      'Tasarruf Bütçesi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {_budgetType},
                onSelectionChanged: (values) {
                  AppHaptics.selection();
                  setState(() => _budgetType = values.first);
                },
              ),
              const SizedBox(height: 16),
              // Hero box matching cashew_budget_add.png
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _nameController,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                        decoration: const InputDecoration(
                          hintText: 'İsim',
                          filled: false,
                          border: UnderlineInputBorder(),
                          enabledBorder: UnderlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Lütfen bütçe adı belirleyin.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              textAlign: TextAlign.right,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontFeatures: AppTheme.tabularFigures,
                                fontWeight: FontWeight.w800,
                              ),
                              decoration: const InputDecoration(
                                hintText: '0',
                                prefixText: '₺ ',
                                filled: false,
                                border: UnderlineInputBorder(),
                                enabledBorder: UnderlineInputBorder(),
                              ),
                              validator: (value) {
                                final parsed = AppFormatters.parseAmount(
                                  value ?? '',
                                );
                                if (parsed == null || parsed <= 0) {
                                  return 'Geçerli tutar girin.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('/', style: theme.textTheme.headlineSmall),
                          const SizedBox(width: 8),
                          DropdownButton<BudgetPeriodType>(
                            value: _periodType,
                            underline: Container(
                              height: 1.5,
                              color: semantic.cardBorder,
                            ),
                            items: [
                              for (final period in BudgetPeriodType.values)
                                DropdownMenuItem(
                                  value: period,
                                  child: Text(period.labelTr),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                AppHaptics.selection();
                                setState(() {
                                  _periodType = value;
                                  if (_periodType == BudgetPeriodType.custom &&
                                      (_endDate == null ||
                                          _endDate!.isBefore(_startDate))) {
                                    _endDate = _startDate.add(
                                      const Duration(days: 30),
                                    );
                                  }
                                });
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          InkWell(
                            onTap: _pickStartDate,
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'başlangıç ',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: semantic.mutedText,
                                    ),
                                  ),
                                  Text(
                                    AppFormatters.shortDayMonth(_startDate),
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          decoration: TextDecoration.underline,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_periodType == BudgetPeriodType.custom)
                            InkWell(
                              onTap: _pickEndDate,
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'bitiş ',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: semantic.mutedText),
                                    ),
                                    Text(
                                      AppFormatters.shortDayMonth(
                                        _endDate ??
                                            _startDate.add(
                                              const Duration(days: 30),
                                            ),
                                      ),
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Mevcut dönem: ${AppFormatters.dateRangeShort(rangeStart, rangeEnd)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Horizontal color picker
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: BudgetPalette.hexColors.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final hex = BudgetPalette.hexColors[index];
                    final color = BudgetPalette.colorFromHex(hex);
                    final isSelected =
                        hex.toLowerCase() == _colorHex.toLowerCase();

                    return GestureDetector(
                      onTap: () {
                        AppHaptics.selection();
                        setState(() => _colorHex = hex);
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                          border: isSelected
                              ? Border.all(
                                  color: theme.colorScheme.onSurface,
                                  width: 3,
                                )
                              : null,
                        ),
                        child: isSelected
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 22,
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              if (_budgetType == BudgetType.savings)
                Text(
                  'Dönem içindeki gelirinden giderlerin çıkarılır; kalan tutar hedefe sayılır.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.mutedText,
                  ),
                )
              else ...[
              // Include categories horizontal grid
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kategorileri Seçin',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    isInclude
                        ? '${_selectedCategories.length} seçili'
                        : 'Tüm Kategoriler',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _CategorySelectTile(
                      label: 'Tümü',
                      icon: Icons.category_rounded,
                      color: selectedColor,
                      isSelected:
                          _categoryFilterMode == CategoryFilterMode.all ||
                          _selectedCategories.isEmpty,
                      onTap: () {
                        AppHaptics.selection();
                        setState(() {
                          _categoryFilterMode = CategoryFilterMode.all;
                          _selectedCategories.clear();
                        });
                      },
                    ),
                    for (final meta in ExpenseCategories.all) ...[
                      const SizedBox(width: 10),
                      _CategorySelectTile(
                        label: meta.label,
                        icon: meta.icon,
                        color: meta.color,
                        isSelected:
                            isInclude && _selectedCategories.contains(meta.key),
                        onTap: () => _toggleIncludeCategory(meta.key),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // Exclude categories horizontal grid
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kategorileri Hariç Tut',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    isExclude
                        ? '${_selectedCategories.length} hariç'
                        : 'Hiçbiri hariç tutulmadı',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ExpenseCategories.all.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final meta = ExpenseCategories.all[index];
                    final isSelected =
                        isExclude && _selectedCategories.contains(meta.key);
                    return _CategorySelectTile(
                      label: meta.label,
                      icon: meta.icon,
                      color: meta.color,
                      isSelected: isSelected,
                      highlightColor: semantic.expense,
                      onTap: () => _toggleExcludeCategory(meta.key),
                    );
                  },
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
              const SizedBox(height: 22),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                child: Text(
                  _isEditing ? 'Değişiklikleri Kaydet' : 'Bütçeyi Kaydet',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategorySelectTile extends StatelessWidget {
  const _CategorySelectTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
    this.highlightColor,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = isSelected
        ? (highlightColor ?? theme.colorScheme.onSurface)
        : Colors.transparent;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: color.withValues(alpha: isSelected ? 0.92 : 0.65),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderColor, width: 2.5),
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
