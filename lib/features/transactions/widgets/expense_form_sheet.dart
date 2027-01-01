import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/utils/brand_logo_urls.dart';
import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/category_guesser.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/merchant_normalizer.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/merchant_logo.dart';
import '../../accounts/widgets/account_field.dart';
import '../../merchants/merchant_logo_providers.dart';
import '../../merchants/widgets/merchant_logo_avatar.dart';
import '../../subscriptions/subscription_link_providers.dart';
import '../expense_labels.dart';
import '../statement_reader/merchant_memory.dart';
import 'category_picker.dart';

/// Opens the create/edit expense modal bottom sheet.
Future<void> showExpenseFormSheet(
  BuildContext context, {
  Expense? initialExpense,
  DateTime? initialDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Above the shell, whose add button would cover the category chips.
    useRootNavigator: true,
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

  /// Kept for the whole form, so that saving again does not add a second record.
  final String _newId = const Uuid().v4();

  final _formKey = GlobalKey<FormState>();
  final _descFocusNode = FocusNode();
  late final TextEditingController _descController;
  late final TextEditingController _amountController;
  late final TextEditingController _installmentController;
  late String _category;

  /// Empty when there is none; `null` until the user picks one, so that the
  /// name decides.
  String? _group;
  late DateTime _selectedDate;
  late bool _userPickedCategory;
  String? _subscriptionId;
  String? _accountId;
  bool _saving = false;

  /// What could not be done, shown above the buttons.
  String? _error;

  Timer? _autocompleteDebounce;
  List<BrandSuggestion> _suggestions = const [];
  BrandSuggestion? _selectedSuggestion;
  bool _loadingRemoteSuggestions = false;
  bool _suppressNextLookup = false;
  int _autocompleteSeq = 0;

  /// The name when the user last left its field.
  late String _typedName;

  bool get _isTypingName =>
      _selectedSuggestion == null && _descController.text != _typedName;

  bool get _isEditing => widget.initialExpense != null;

  String? get _shownGroup {
    if (_group == '') return null;
    final bankText = widget.initialExpense?.bankDescription ?? '';
    return _group ??
        guessGroup(_category, '$bankText ${_descController.text}');
  }

  /// Whether the money went to a person, whose name is not looked up.
  bool get _isPerson => _shownGroup == ExpenseCategories.toPerson;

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
    _category =
        initial?.category ?? ExpenseCategories.all.first.key;
    _group = initial == null ? null : initial.subcategory ?? '';
    _selectedDate =
        initial?.date ?? widget.initialDate ?? ref.read(clockProvider)();

    _userPickedCategory = _isEditing;
    _subscriptionId = initial?.subscriptionId;
    _accountId = initial == null
        ? lastUsedAccountId(ref)
        : initial.accountId;

    _typedName = _descController.text;
    _descController.addListener(_onDescriptionChanged);
    _descFocusNode.addListener(_onDescriptionFocusChanged);
  }

  @override
  void dispose() {
    _autocompleteDebounce?.cancel();
    _descController.removeListener(_onDescriptionChanged);
    _descFocusNode.removeListener(_onDescriptionFocusChanged);
    _descFocusNode.dispose();
    _descController.dispose();
    _amountController.dispose();
    _installmentController.dispose();
    super.dispose();
  }

  void _onDescriptionFocusChanged() {
    if (!mounted) return;
    // Closing the form takes the focus away too, with the name half typed.
    final isDone =
        !_descFocusNode.hasFocus && (ModalRoute.of(context)?.isCurrent ?? true);
    setState(() {
      if (isDone) _typedName = _descController.text;
    });
  }

  void _onDescriptionChanged() {
    if (_suppressNextLookup) {
      _suppressNextLookup = false;
      return;
    }

    final text = _descController.text;
    final trimmed = text.trim();

    if (_selectedSuggestion != null &&
        MerchantNormalizer.foldTurkish(trimmed) !=
            MerchantNormalizer.foldTurkish(_selectedSuggestion!.displayName)) {
      _selectedSuggestion = null;
    }

    _autocompleteDebounce?.cancel();
    final seq = ++_autocompleteSeq;

    if (trimmed.length < 2) {
      if (mounted) {
        setState(() {
          _suggestions = const [];
          _loadingRemoteSuggestions = false;
        });
      }
      return;
    }

    final service = ref.read(merchantLogoServiceProvider);
    final canSearchRemote =
        BrandLogoUrls.hasClientId(ref.read(brandfetchClientIdProvider)) &&
        !_isPerson;

    // Refresh prefixIcon live preview even before async suggestions arrive.
    if (mounted) {
      setState(() {
        _loadingRemoteSuggestions = canSearchRemote;
      });
    }

    unawaited(() async {
      final local = await service.searchLocalAutocomplete(trimmed, limit: 4);
      if (!mounted || seq != _autocompleteSeq) return;
      setState(() {
        _suggestions = local;
      });
    }());

    if (!canSearchRemote) {
      return;
    }

    _autocompleteDebounce = Timer(const Duration(milliseconds: 250), () async {
      final remote = await service.searchRemoteAutocomplete(trimmed, limit: 4);
      if (!mounted || seq != _autocompleteSeq) return;
      final seenDomains = <String>{
        for (final item in _suggestions) item.domain,
      };
      final merged = List<BrandSuggestion>.from(_suggestions);
      for (final item in remote) {
        if (merged.length >= 4) break;
        if (seenDomains.add(item.domain)) {
          merged.add(item);
        }
      }
      setState(() {
        _suggestions = merged;
        _loadingRemoteSuggestions = false;
      });
    });
  }

  void _applySuggestion(BrandSuggestion suggestion) {
    final previousRaw = _descController.text.trim();
    _autocompleteDebounce?.cancel();
    _autocompleteSeq++;
    _suppressNextLookup = true;

    AppHaptics.selection();
    setState(() {
      _selectedSuggestion = suggestion;
      _suggestions = const [];
      _loadingRemoteSuggestions = false;
      _descController.value = TextEditingValue(
        text: suggestion.displayName,
        selection: TextSelection.collapsed(
          offset: suggestion.displayName.length,
        ),
      );
      if (!_isEditing &&
          !_userPickedCategory &&
          suggestion.suggestedCategory != null) {
        _category = suggestion.suggestedCategory!;
        _group = null;
      }
    });

    unawaited(
      ref
          .read(merchantLogoServiceProvider)
          .cacheSuggestion(suggestion, rawInput: previousRaw),
    );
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
    setState(() {
      _saving = true;
      _error = null;
    });

    final description = _descController.text.trim();
    final logoService = ref.read(merchantLogoServiceProvider);
    final pickedSuggestion = _selectedSuggestion;
    final isPerson = _isPerson;
    try {
      await _store(description);
    } catch (error) {
      debugPrint('Harcama kaydedilemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Harcama kaydedilemedi. Tekrar dene.';
        });
      }
      return;
    }

    if (pickedSuggestion != null) {
      unawaited(
        logoService.cacheSuggestion(pickedSuggestion, rawInput: description),
      );
    } else if (!isPerson) {
      unawaited(logoService.resolve(description));
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _store(String description) async {
    final amount = AppFormatters.parseAmount(_amountController.text)!;
    final installmentRaw = _installmentController.text.trim();
    final installment = installmentRaw.isEmpty ? null : installmentRaw;
    final now = ref.read(nowProvider);
    final repo = ref.read(expenseRepositoryProvider);
    final linker = ref.read(subscriptionLinkerProvider);
    final subscriptionId = _subscriptionId;

    if (_isEditing) {
      final initial = widget.initialExpense!;
      final updated = initial.copyWith(
        description: description,
        amount: amount,
        category: _category,
        subcategory: _shownGroup,
        clearSubcategory: _shownGroup == null,
        date: _selectedDate,
        installment: installment,
        clearInstallment: installment == null,
        subscriptionId: _subscriptionId,
        clearSubscriptionId: _subscriptionId == null,
        accountId: _accountId,
        clearAccountId: _accountId == null,
        updatedAt: now,
        isSynced: false,
      );
      await repo.updateExpense(updated);
      if (mounted) await _offerSameShop(initial, updated);
    } else {
      final expense = Expense(
        id: _newId,
        date: _selectedDate,
        description: description,
        amount: amount,
        currency: 'TRY',
        category: _category,
        subcategory: _shownGroup,
        installment: installment,
        subscriptionId: _subscriptionId,
        accountId: _accountId,
        createdAt: ref.read(clockProvider)(),
        updatedAt: now,
        isSynced: false,
      );
      await repo.addExpense(expense);
    }
    if (subscriptionId != null &&
        subscriptionId != widget.initialExpense?.subscriptionId) {
      await linker.settle({subscriptionId});
    }
  }

  /// Offers to give older records of the same shop the new name and category.
  Future<void> _offerSameShop(Expense before, Expense after) async {
    final bankText = after.bankDescription;
    final isUnchanged =
        before.description == after.description &&
        before.category == after.category &&
        before.group == after.group;
    if (bankText == null || isUnchanged) return;

    final repo = ref.read(expenseRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final key = MerchantMemory.keyOf(bankText);
    final others = [
      for (final other in await repo.getExpenses())
        if (other.id != after.id &&
            MerchantMemory.keyOf(other.bankDescription ?? '') == key &&
            (other.description != after.description ||
                other.category != after.category ||
                other.group != after.group))
          other,
    ];
    if (key.isEmpty || others.isEmpty) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Aynı yerden ${others.length} kayıt daha var.'),
        persist: false,
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Hepsini Değiştir',
          onPressed: () async {
            AppHaptics.light();
            for (final other in others) {
              await repo.updateExpense(
                other.copyWith(
                  description: after.description,
                  category: after.category,
                  subcategory: after.subcategory,
                  clearSubcategory: after.subcategory == null,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final target = widget.initialExpense;
    if (target == null || _saving) {
      return;
    }
    AppHaptics.heavy();
    setState(() {
      _saving = true;
      _error = null;
    });

    final repo = ref.read(expenseRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await repo.softDeleteExpense(target.id);
    } catch (error) {
      debugPrint('Harcama silinemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Harcama silinemedi. Tekrar dene.';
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
    final subscriptions =
        ref.watch(subscriptionsStreamProvider).value ?? const [];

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
                focusNode: _descFocusNode,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Açıklama',
                  hintText: 'Örn: Migros Haftalık Market',
                  prefixIcon: _descController.text.trim().isEmpty
                      ? const Icon(Icons.edit_outlined)
                      : SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: MerchantLogoAvatar(
                              description: _descController.text,
                              isTyping: _isTypingName,
                              category: _category,
                              isPerson: _isPerson,
                              size: 28,
                              borderRadius: 8,
                              domainHint: _selectedSuggestion?.domain,
                              logoUrlHint: _selectedSuggestion?.logoUrl,
                            ),
                          ),
                        ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Lütfen bir açıklama girin.';
                  }
                  return null;
                },
              ),
              if (_descFocusNode.hasFocus && _suggestions.isNotEmpty) ...[
                const SizedBox(height: 6),
                _BrandSuggestionsPanel(
                  suggestions: _suggestions,
                  loadingRemote: _loadingRemoteSuggestions,
                  fallbackCategory: _category,
                  onSelected: _applySuggestion,
                ),
              ],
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
              CategoryPicker(
                categories: ExpenseCategories.all,
                category: _category,
                group: _shownGroup,
                onChanged: (category, group) => setState(() {
                  _userPickedCategory = true;
                  _category = category;
                  _group = group;
                }),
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
              // A statement brings the balance along with its records.
              if (widget.initialExpense?.bankDescription == null)
                AccountField(
                  label: 'Ödenen Hesap (Opsiyonel)',
                  accountId: _accountId,
                  onChanged: (id) => setState(() => _accountId = id),
                ),
              if (subscriptions.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue:
                      subscriptions.any((sub) => sub.id == _subscriptionId)
                      ? _subscriptionId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Abonelik Ödemesi (Opsiyonel)',
                    prefixIcon: Icon(Icons.autorenew_rounded),
                  ),
                  items: [
                    const DropdownMenuItem(child: Text('Abonelik değil')),
                    for (final sub in subscriptions)
                      DropdownMenuItem(
                        value: sub.id,
                        child: Text(sub.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) {
                    AppHaptics.selection();
                    setState(() => _subscriptionId = value);
                  },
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

class _BrandSuggestionsPanel extends StatelessWidget {
  const _BrandSuggestionsPanel({
    required this.suggestions,
    required this.loadingRemote,
    required this.fallbackCategory,
    required this.onSelected,
  });

  final List<BrandSuggestion> suggestions;
  final bool loadingRemote;
  final String fallbackCategory;
  final ValueChanged<BrandSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = context.semanticColors;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: semantic.cardBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < suggestions.length; i++) ...[
            if (i > 0) Divider(height: 1, color: semantic.cardBorder),
            InkWell(
              onTap: () => onSelected(suggestions[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    MerchantLogoAvatar(
                      description: suggestions[i].displayName,
                      category:
                          suggestions[i].suggestedCategory ?? fallbackCategory,
                      size: 30,
                      borderRadius: 8,
                      domainHint: suggestions[i].domain,
                      logoUrlHint: suggestions[i].logoUrl,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            suggestions[i].displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            suggestions[i].domain,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: semantic.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (suggestions[i].suggestedCategory != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        flex: 0,
                        child: Text(
                          suggestions[i].suggestedCategory!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (loadingRemote)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.travel_explore_rounded,
                    size: 13,
                    color: semantic.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Ek marka önerileri aranıyor...',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
