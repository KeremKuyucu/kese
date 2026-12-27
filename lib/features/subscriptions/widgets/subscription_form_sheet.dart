import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../config/brand_logo_config.dart';
import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/merchant_normalizer.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/merchant_logo.dart';
import '../../../domain/models/subscription.dart';
import '../../merchants/merchant_logo_providers.dart';
import '../../merchants/widgets/merchant_logo_avatar.dart';

/// Opens the create/edit subscription modal bottom sheet.
Future<void> showSubscriptionFormSheet(
  BuildContext context, {
  Subscription? initialSubscription,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) =>
        SubscriptionFormSheet(initialSubscription: initialSubscription),
  );
}

class SubscriptionFormSheet extends ConsumerStatefulWidget {
  const SubscriptionFormSheet({super.key, this.initialSubscription});

  final Subscription? initialSubscription;

  @override
  ConsumerState<SubscriptionFormSheet> createState() =>
      _SubscriptionFormSheetState();
}

class _SubscriptionFormSheetState extends ConsumerState<SubscriptionFormSheet> {
  static const Uuid _uuid = Uuid();

  final _formKey = GlobalKey<FormState>();
  final _nameFocusNode = FocusNode();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _paymentMethodController;
  late final TextEditingController _urlController;
  late final TextEditingController _notesController;
  late BillingCycle _cycle;
  late SubscriptionStatus _status;
  late String _category;
  late DateTime _renewalDate;
  late bool _autoRenew;
  late bool _userPickedCategory;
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
      _selectedSuggestion == null && _nameController.text != _typedName;

  bool get _isEditing => widget.initialSubscription != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSubscription;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _priceController = TextEditingController(
      text: initial != null
          ? initial.price.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _paymentMethodController = TextEditingController(
      text: initial?.paymentMethod ?? '',
    );
    _urlController = TextEditingController(text: initial?.url ?? '');
    _notesController = TextEditingController(text: initial?.notes ?? '');
    _cycle = initial?.billingCycle ?? BillingCycle.monthly;
    _status = initial?.status ?? SubscriptionStatus.active;
    _category = initial?.category ?? SubscriptionCategories.all.first.key;
    _renewalDate = initial?.renewalDate ?? DateTime.now();
    _autoRenew = initial?.autoRenew ?? true;
    _userPickedCategory = _isEditing;

    _typedName = _nameController.text;
    _nameController.addListener(_onNameChanged);
    _nameFocusNode.addListener(_onNameFocusChanged);
  }

  @override
  void dispose() {
    _autocompleteDebounce?.cancel();
    _nameController.removeListener(_onNameChanged);
    _nameFocusNode.removeListener(_onNameFocusChanged);
    _nameFocusNode.dispose();
    _nameController.dispose();
    _priceController.dispose();
    _paymentMethodController.dispose();
    _urlController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onNameFocusChanged() {
    if (!mounted) return;
    // Closing the form takes the focus away too, with the name half typed.
    final isDone =
        !_nameFocusNode.hasFocus && (ModalRoute.of(context)?.isCurrent ?? true);
    setState(() {
      if (isDone) _typedName = _nameController.text;
    });
  }

  void _onNameChanged() {
    if (_suppressNextLookup) {
      _suppressNextLookup = false;
      return;
    }

    final trimmed = _nameController.text.trim();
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
    final clientId = ref.read(brandfetchClientIdProvider);

    if (mounted) {
      setState(() {
        _loadingRemoteSuggestions = BrandLogoConfig.hasClientId(clientId);
      });
    }

    unawaited(() async {
      final local = await service.searchLocalAutocomplete(trimmed, limit: 4);
      if (!mounted || seq != _autocompleteSeq) return;
      setState(() {
        _suggestions = local;
      });
    }());

    if (!BrandLogoConfig.hasClientId(clientId)) {
      return;
    }

    _autocompleteDebounce = Timer(const Duration(milliseconds: 250), () async {
      final remote = await service.searchRemoteAutocomplete(trimmed, limit: 4);
      if (!mounted || seq != _autocompleteSeq) return;
      final seenDomains = <String>{for (final item in _suggestions) item.domain};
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
    final previousRaw = _nameController.text.trim();
    _autocompleteDebounce?.cancel();
    _autocompleteSeq++;
    _suppressNextLookup = true;

    AppHaptics.selection();
    setState(() {
      _selectedSuggestion = suggestion;
      _suggestions = const [];
      _loadingRemoteSuggestions = false;
      _nameController.value = TextEditingValue(
        text: suggestion.displayName,
        selection: TextSelection.collapsed(
          offset: suggestion.displayName.length,
        ),
      );
      if (_urlController.text.trim().isEmpty) {
        _urlController.text = 'https://${suggestion.domain}';
      }
      if (!_isEditing && !_userPickedCategory) {
        _category = SubscriptionCategories.resolve(
          category: 'other',
          serviceName: suggestion.displayName,
        ).key;
      }
    });

    unawaited(
      ref
          .read(merchantLogoServiceProvider)
          .cacheSuggestion(suggestion, rawInput: previousRaw),
    );
  }

  Future<void> _pickRenewalDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _renewalDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) {
      setState(() => _renewalDate = picked);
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

    final name = _nameController.text.trim();
    final price = AppFormatters.parseAmount(_priceController.text)!;
    final paymentMethod = _paymentMethodController.text.trim();
    final url = _urlController.text.trim();
    final notes = _notesController.text.trim();
    final now = ref.read(nowProvider);
    final repo = ref.read(subscriptionRepositoryProvider);
    final logoService = ref.read(merchantLogoServiceProvider);
    final pickedSuggestion = _selectedSuggestion;

    try {
      if (_isEditing) {
        final updated = widget.initialSubscription!.copyWith(
          name: name,
          category: _category,
          price: price,
          billingCycle: _cycle,
          renewalDate: _renewalDate,
          status: _status,
          paymentMethod: paymentMethod.isEmpty ? null : paymentMethod,
          clearPaymentMethod: paymentMethod.isEmpty,
          autoRenew: _autoRenew,
          url: url.isEmpty ? null : url,
          clearUrl: url.isEmpty,
          notes: notes.isEmpty ? null : notes,
          clearNotes: notes.isEmpty,
          updatedAt: now,
          isSynced: false,
        );
        await repo.updateSubscription(updated);
      } else {
        final subscription = Subscription(
          id: _uuid.v4(),
          name: name,
          category: _category,
          price: price,
          currency: 'TRY',
          billingCycle: _cycle,
          renewalDate: _renewalDate,
          status: _status,
          paymentMethod: paymentMethod.isEmpty ? null : paymentMethod,
          autoRenew: _autoRenew,
          url: url.isEmpty ? null : url,
          notes: notes.isEmpty ? null : notes,
          createdAt: now,
          updatedAt: now,
          isSynced: false,
        );
        await repo.addSubscription(subscription);
      }
    } catch (error) {
      debugPrint('Abonelik kaydedilemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Abonelik kaydedilemedi. Tekrar dene.';
        });
      }
      return;
    }

    if (pickedSuggestion != null) {
      unawaited(
        logoService.cacheSuggestion(pickedSuggestion, rawInput: name),
      );
    } else {
      unawaited(
        logoService.resolve(
          name,
          domainHint: url.isEmpty ? null : url,
        ),
      );
    }

    if (mounted) {
      Navigator.of(context).pop();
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
                      _isEditing ? 'Aboneliği Düzenle' : 'Yeni Abonelik',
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
                controller: _nameController,
                focusNode: _nameFocusNode,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Servis Adı',
                  hintText: 'Örn: Spotify',
                  prefixIcon: _nameController.text.trim().isEmpty
                      ? const Icon(Icons.subscriptions_outlined)
                      : SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: MerchantLogoAvatar(
                              description: _nameController.text,
                              isTyping: _isTypingName,
                              category: _category,
                              fallbackMeta: SubscriptionCategories.resolve(
                                category: _category,
                                serviceName: _nameController.text,
                              ),
                              size: 28,
                              borderRadius: 8,
                              domainHint: _urlController.text.trim().isNotEmpty
                                  ? _urlController.text.trim()
                                  : _selectedSuggestion?.domain,
                              logoUrlHint: _selectedSuggestion?.logoUrl,
                            ),
                          ),
                        ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Lütfen servis adını girin.';
                  }
                  return null;
                },
              ),
              if (_nameFocusNode.hasFocus && _suggestions.isNotEmpty) ...[
                const SizedBox(height: 6),
                _SubscriptionSuggestionsPanel(
                  suggestions: _suggestions,
                  loadingRemote: _loadingRemoteSuggestions,
                  onSelected: _applySuggestion,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Ücret (₺)',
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
              const SizedBox(height: 14),
              Text('Ödeme Periyodu', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<BillingCycle>(
                showSelectedIcon: false,
                segments: [
                  for (final cycle in BillingCycle.values)
                    ButtonSegment(
                      value: cycle,
                      label: Text(
                        cycle.labelTr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                selected: {_cycle},
                onSelectionChanged: (values) {
                  AppHaptics.selection();
                  setState(() => _cycle = values.first);
                },
              ),
              const SizedBox(height: 14),
              Text('Durum', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<SubscriptionStatus>(
                showSelectedIcon: false,
                segments: [
                  for (final status in SubscriptionStatus.values)
                    ButtonSegment(
                      value: status,
                      label: Text(
                        status.labelTr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                selected: {_status},
                onSelectionChanged: (values) {
                  AppHaptics.selection();
                  setState(() => _status = values.first);
                },
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: _pickRenewalDate,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Yenileme Tarihi',
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(AppFormatters.fullDate(_renewalDate)),
                ),
              ),
              const SizedBox(height: 14),
              Text('Kategori', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final meta in SubscriptionCategories.all)
                    ChoiceChip(
                      selected: _category == meta.key,
                      avatar: Icon(meta.icon, size: 16, color: meta.color),
                      label: Text(meta.label),
                      onSelected: (_) {
                        AppHaptics.selection();
                        setState(() {
                          _userPickedCategory = true;
                          _category = meta.key;
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _paymentMethodController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Ödeme Yöntemi (Opsiyonel)',
                  hintText: 'Örn: İş Bankası Dijital',
                  prefixIcon: Icon(Icons.credit_card_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Web Sitesi (Opsiyonel)',
                  hintText: 'https://...',
                  prefixIcon: Icon(Icons.link_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notlar (Opsiyonel)',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Otomatik Yenileme'),
                value: _autoRenew,
                onChanged: (value) {
                  AppHaptics.selection();
                  setState(() => _autoRenew = value);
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
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  _isEditing ? 'Değişiklikleri Kaydet' : 'Aboneliği Kaydet',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubscriptionSuggestionsPanel extends StatelessWidget {
  const _SubscriptionSuggestionsPanel({
    required this.suggestions,
    required this.loadingRemote,
    required this.onSelected,
  });

  final List<BrandSuggestion> suggestions;
  final bool loadingRemote;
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
                      category: 'other',
                      fallbackMeta: SubscriptionCategories.resolve(
                        category: 'other',
                        serviceName: suggestions[i].displayName,
                      ),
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
