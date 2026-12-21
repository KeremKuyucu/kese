import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/categories.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/subscription.dart';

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
  bool _saving = false;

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
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _paymentMethodController.dispose();
    _urlController.dispose();
    _notesController.dispose();
    super.dispose();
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
    setState(() => _saving = true);

    final price = AppFormatters.parseAmount(_priceController.text)!;
    final paymentMethod = _paymentMethodController.text.trim();
    final url = _urlController.text.trim();
    final notes = _notesController.text.trim();
    final now = ref.read(nowProvider);
    final repo = ref.read(subscriptionRepositoryProvider);

    if (_isEditing) {
      final updated = widget.initialSubscription!.copyWith(
        name: _nameController.text.trim(),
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
        name: _nameController.text.trim(),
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

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Servis Adı',
                  hintText: 'Örn: Spotify',
                  prefixIcon: Icon(Icons.subscriptions_outlined),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Lütfen servis adını girin.';
                  }
                  return null;
                },
              ),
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
                        setState(() => _category = meta.key);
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
