import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/categories.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/utils/formatters.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../merchants/merchant_logo_providers.dart';
import '../merchants/merchant_logo_service.dart';
import '../merchants/widgets/merchant_logo_avatar.dart';
import '../subscriptions/subscription_link_providers.dart';
import 'statement_extract_providers.dart';
import 'statement_extract_service.dart';
import 'widgets/image_redactor_dialog.dart';

class StatementImportScreen extends ConsumerStatefulWidget {
  const StatementImportScreen({super.key});

  @override
  ConsumerState<StatementImportScreen> createState() =>
      _StatementImportScreenState();
}

class _StatementImportScreenState extends ConsumerState<StatementImportScreen> {
  static const Uuid _uuid = Uuid();

  final TextEditingController _customRedactController = TextEditingController();

  PickedStatementFile? _selectedFile;
  Uint8List? _originalImageBytes;
  int _redactedRegionsCount = 0;

  bool _extracting = false;
  bool _saving = false;
  String? _errorMessage;

  StatementExtractResponse? _response;
  List<ExtractedExpenseDraft> _drafts = const [];

  @override
  void dispose() {
    _customRedactController.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _pickFile() async {
    setState(() => _errorMessage = null);
    try {
      final file = await ref
          .read(statementFilePickerProvider)
          .pickStatementFile();
      if (file == null || !mounted) {
        return;
      }

      if (file.isImage) {
        final originalBytes = file.bytes;
        final redacted = await showImageRedactorDialog(context, originalBytes);
        if (!mounted || redacted == null) {
          return;
        }
        final baseName = file.fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
        setState(() {
          _originalImageBytes = originalBytes;
          _selectedFile = PickedStatementFile(
            bytes: redacted.pngBytes,
            fileName: '$baseName.png',
            mimeType: 'image/png',
          );
          _redactedRegionsCount = redacted.redactedRegionsCount;
          _response = null;
          _drafts = const [];
        });
      } else {
        setState(() {
          _originalImageBytes = null;
          _selectedFile = file;
          _redactedRegionsCount = 0;
          _response = null;
          _drafts = const [];
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.toString());
      }
    }
  }

  Future<void> _reopenRedactor() async {
    final original = _originalImageBytes;
    final current = _selectedFile;
    if (original == null || current == null) {
      return;
    }
    final redacted = await showImageRedactorDialog(context, original);
    if (!mounted || redacted == null) {
      return;
    }
    setState(() {
      _selectedFile = PickedStatementFile(
        bytes: redacted.pngBytes,
        fileName: current.fileName,
        mimeType: 'image/png',
      );
      _redactedRegionsCount = redacted.redactedRegionsCount;
    });
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _matchesExisting(ExtractedExpenseDraft draft, List<Expense> existing) {
    final draftDesc = draft.description.trim().toLowerCase();
    for (final exp in existing) {
      if (!_isSameDay(exp.date, draft.date)) continue;
      if ((exp.amount - draft.amount).abs() >= 0.01) continue;
      final existingDesc = exp.description.trim().toLowerCase();
      if (existingDesc == draftDesc ||
          existingDesc.contains(draftDesc) ||
          draftDesc.contains(existingDesc)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _extract() async {
    final file = _selectedFile;
    if (file == null || _extracting) {
      return;
    }
    setState(() {
      _extracting = true;
      _errorMessage = null;
    });

    try {
      final result = await ref
          .read(statementExtractServiceProvider)
          .extract(
            bytes: file.bytes,
            fileName: file.fileName,
            mimeType: file.mimeType,
            customRedactTerms: _customRedactController.text,
            redactedRegionsCount: _redactedRegionsCount,
          );
      final existing = ref.read(expensesStreamProvider).value ?? const [];
      final matcher = ref.read(subscriptionMatcherProvider);
      final annotated = [
        for (final draft in result.expenses)
          draft.copyWith(
            isPossibleDuplicate: _matchesExisting(draft, existing),
            isSelected: !_matchesExisting(draft, existing),
            matchedSubscriptionId: matcher
                .match(
                  description: draft.description,
                  amount: draft.amount,
                  date: draft.date,
                  installment: draft.installment,
                )
                ?.id,
          ),
      ];

      // Automatically resolve & cache logos for all extracted merchants.
      unawaited(
        ref.read(merchantLogoServiceProvider).resolveBatch([
          for (final draft in annotated)
            MerchantLookupRequest(
              description: draft.description,
              merchantNameHint: draft.merchantName,
              domainHint: draft.merchantDomain,
            ),
        ]),
      );

      if (mounted) {
        setState(() {
          _response = result;
          _drafts = annotated;
          _extracting = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _extracting = false;
          _errorMessage = error.toString();
        });
      }
    }
  }

  Future<void> _pickCategoryForDraft(int index) async {
    final current = _drafts[index].category;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kategori Seç',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                for (final meta in ExpenseCategories.all)
                  ListTile(
                    leading: Icon(meta.icon, color: meta.color),
                    title: Text(meta.label),
                    trailing: current == meta.key
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(meta.key),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen == null || !mounted) {
      return;
    }
    AppHaptics.selection();
    setState(() {
      final copy = List<ExtractedExpenseDraft>.from(_drafts);
      copy[index] = copy[index].copyWith(category: chosen);
      _drafts = copy;
    });
  }

  void _setAllSelected(bool value) {
    AppHaptics.selection();
    setState(() {
      _drafts = [for (final d in _drafts) d.copyWith(isSelected: value)];
    });
  }

  Future<void> _saveSelected() async {
    final selected = _drafts.where((d) => d.isSelected).toList();
    if (selected.isEmpty || _saving) {
      return;
    }
    AppHaptics.medium();
    setState(() => _saving = true);

    final repo = ref.read(expenseRepositoryProvider);
    final now = ref.read(nowProvider);

    for (final draft in selected) {
      await repo.addExpense(
        Expense(
          id: _uuid.v4(),
          date: DateTime(draft.date.year, draft.date.month, draft.date.day),
          description: draft.description,
          amount: draft.amount,
          currency: 'TRY',
          category: draft.category,
          installment: draft.installment,
          subscriptionId: draft.subscriptionId,
          createdAt: now,
          updatedAt: now,
          isSynced: false,
        ),
      );
    }

    final linkedIds = {for (final draft in selected) ?draft.subscriptionId};
    await ref.read(subscriptionLinkerProvider).settle(linkedIds);

    if (mounted) {
      final imported =
          '${AppFormatters.itemCount(selected.length, 'harcama')} içe aktarıldı.';
      final message = linkedIds.isEmpty
          ? imported
          : '$imported ${linkedIds.length} abonelik ödendi olarak işlendi.';
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _reset() {
    setState(() {
      _selectedFile = null;
      _originalImageBytes = null;
      _redactedRegionsCount = 0;
      _response = null;
      _drafts = const [];
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = context.semanticColors;

    final hasResults = _response != null;
    final selectedCount = _drafts.where((d) => d.isSelected).length;
    final selectedTotal = _drafts
        .where((d) => d.isSelected)
        .fold<double>(0, (sum, d) => sum + d.amount);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: const Text('Ekstre Yükle & Ayrıştır'),
      ),
      bottomNavigationBar: hasResults && _drafts.isNotEmpty
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                color: scheme.surfaceContainerLow,
                child: FilledButton(
                  onPressed: selectedCount == 0 || _saving
                      ? null
                      : _saveSelected,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  child: Text(
                    _saving
                        ? 'Kaydediliyor...'
                        : 'Seçilenleri Kaydet ($selectedCount • ${AppFormatters.currency(selectedTotal)})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          hasResults && _drafts.isNotEmpty ? 24 : 96,
        ),
        children: hasResults
            ? _buildReviewContent(context, theme, scheme, semantic)
            : _buildUploadContent(context, theme, scheme, semantic),
      ),
    );
  }

  List<Widget> _buildUploadContent(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) {
    final file = _selectedFile;

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 20,
                color: semantic.income,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Otomatik Kişisel Bilgi Sansürleme Aktif',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: semantic.income,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Excel ve PDF ekstrelerindeki IBAN, kart no, T.C. kimlik, telefon, e-posta ve adres bilgileri AI\'ya gönderilmeden önce sansürlenir. Görsellerde karartma aracı açılır ve EXIF bilgileri temizlenir.',
                      style: theme.textTheme.bodySmall?.copyWith(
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
      const SizedBox(height: 16),
      TextField(
        controller: _customRedactController,
        decoration: const InputDecoration(
          labelText: 'Ek sansürlenecek kelimeler (opsiyonel)',
          hintText: 'Örn: Ad Soyad, şirket, adres — virgülle ayırın',
          prefixIcon: Icon(Icons.visibility_off_outlined),
        ),
      ),
      const SizedBox(height: 16),
      // Outlined dropzone card (border allowed on empty/upload target)
      InkWell(
        onTap: _extracting ? null : _pickFile,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant, width: 1.5),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  file == null
                      ? Icons.cloud_upload_outlined
                      : Icons.description_outlined,
                  size: 28,
                  color: file == null ? semantic.mutedText : scheme.primary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                file == null ? 'Dosya seçmek için dokunun' : file.fileName,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                file == null
                    ? 'PNG, JPG, WEBP, PDF, XLS veya XLSX (maks. 20 MB)'
                    : '${_formatBytes(file.bytes.length)} • ${file.mimeType}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
              if (file != null && _originalImageBytes != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.income.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$_redactedRegionsCount alan karartıldı • EXIF temizlendi',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: semantic.income,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _extracting ? null : _reopenRedactor,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Tekrar Karart'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      if (_errorMessage != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: semantic.expense.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline_rounded, color: semantic.expense),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.expense,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: file == null || _extracting ? null : _extract,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 15),
        ),
        icon: _extracting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome_rounded),
        label: Text(
          _extracting ? 'AI ekstreyi analiz ediyor...' : 'Ekstreyi Ayrıştır',
        ),
      ),
    ];
  }

  List<Widget> _buildReviewContent(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) {
    final response = _response!;
    final redaction = response.redaction;
    final redactionText = redaction == null
        ? null
        : redaction.totalRedactions > 0
        ? '${redaction.totalRedactions} kişisel bilgi sansürlendi'
        : redaction.metadataStripped
        ? '${redaction.redactedRegionsCount} alan karartıldı • EXIF temizlendi'
        : 'Sansür kontrolü uygulandı';

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_outline, color: semantic.income),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppFormatters.itemCount(
                        _drafts.length,
                        'harcama bulundu',
                      ),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (response.period.isNotEmpty)
                    Text(
                      response.period,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: semantic.mutedText,
                      ),
                    ),
                ],
              ),
              if (redactionText != null) ...[
                const SizedBox(height: 8),
                Text(
                  redactionText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.income,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            TextButton(
              onPressed: () => _setAllSelected(true),
              child: const Text('Tümünü Seç'),
            ),
            TextButton(
              onPressed: () => _setAllSelected(false),
              child: const Text('Temizle'),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Yeni Dosya'),
            ),
          ],
        ),
      ),
      if (_drafts.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              'Ekstrede içe aktarılacak harcama bulunamadı.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: semantic.mutedText,
              ),
            ),
          ),
        )
      else
        for (var i = 0; i < _drafts.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _buildDraftCard(i, _drafts[i], theme, scheme, semantic),
        ],
    ];
  }

  Widget _buildDraftCard(
    int index,
    ExtractedExpenseDraft draft,
    ThemeData theme,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) {
    final meta = ExpenseCategories.fromKey(draft.category);
    final matchedSubscription = draft.matchedSubscriptionId == null
        ? null
        : ref
              .watch(subscriptionsStreamProvider)
              .value
              ?.where((sub) => sub.id == draft.matchedSubscriptionId)
              .firstOrNull;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          AppHaptics.selection();
          setState(() {
            final copy = List<ExtractedExpenseDraft>.from(_drafts);
            copy[index] = copy[index].copyWith(isSelected: !draft.isSelected);
            _drafts = copy;
          });
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                visualDensity: VisualDensity.compact,
                value: draft.isSelected,
                onChanged: (value) {
                  AppHaptics.selection();
                  setState(() {
                    final copy = List<ExtractedExpenseDraft>.from(_drafts);
                    copy[index] = copy[index].copyWith(
                      isSelected: value ?? false,
                    );
                    _drafts = copy;
                  });
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: MerchantLogoAvatar(
                  description: draft.description,
                  category: draft.category,
                  size: 36,
                  borderRadius: 10,
                  merchantNameHint: draft.merchantName,
                  domainHint: draft.merchantDomain,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            draft.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AppFormatters.currency(draft.amount),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: semantic.expense,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          AppFormatters.fullDate(draft.date),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantic.mutedText,
                          ),
                        ),
                        InkWell(
                          onTap: () => _pickCategoryForDraft(index),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: meta.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(meta.icon, size: 13, color: meta.color),
                                const SizedBox(width: 4),
                                Text(
                                  draft.category,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: meta.color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (matchedSubscription != null)
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            avatar: draft.linkToSubscription
                                ? null
                                : const Icon(Icons.autorenew_rounded, size: 14),
                            label: Text(
                              'Abonelik: ${matchedSubscription.name}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: draft.linkToSubscription,
                            onSelected: (value) {
                              AppHaptics.selection();
                              setState(() {
                                final copy = List<ExtractedExpenseDraft>.from(
                                  _drafts,
                                );
                                copy[index] = copy[index].copyWith(
                                  linkToSubscription: value,
                                );
                                _drafts = copy;
                              });
                            },
                          ),
                        if (draft.installment != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Taksit ${draft.installment}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        if (draft.isPossibleDuplicate)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.warning.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Mevcut olabilir',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: semantic.warning,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
