import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/categories.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/utils/category_guesser.dart';
import '../../core/utils/formatters.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import '../merchants/merchant_logo_providers.dart';
import '../merchants/widgets/merchant_logo_avatar.dart';
import '../subscriptions/subscription_link_providers.dart';
import '../../domain/models/account.dart';
import '../accounts/account_balances.dart';
import 'statement_draft.dart';
import 'statement_file_picker.dart';
import 'statement_reader/duplicate_finder.dart';
import 'statement_reader/local_statement_reader.dart';
import 'statement_reader/merchant_memory.dart';
import 'widgets/draft_edit_sheet.dart';
import 'widgets/statement_sample_offer.dart';

class StatementImportScreen extends ConsumerStatefulWidget {
  const StatementImportScreen({super.key});

  @override
  ConsumerState<StatementImportScreen> createState() =>
      _StatementImportScreenState();
}

class _StatementImportScreenState extends ConsumerState<StatementImportScreen> {
  static const Uuid _uuid = Uuid();

  PickedStatementFile? _selectedFile;
  bool _reading = false;
  bool _saving = false;
  String? _errorMessage;

  StatementReadResult? _result;

  /// Accounts whose balance this statement changes.
  List<Account> _accountUpdates = const [];

  /// Used when this statement's account is not known yet.
  String _newAccountId = '';

  /// Records saved earlier that get this statement's account.
  _SavedRecords _unlinked = (expenses: const [], incomes: const []);
  List<StatementDraft> _drafts = const [];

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
      setState(() {
        _selectedFile = file;
        _reading = true;
      });
      await _read(file);
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _reading = false);
      }
    }
  }

  /// Marks what is saved already and links subscription payments.
  StatementDraft _annotate(
    StatementDraft draft, {
    required String? savedRecordId,
  }) {
    final subscription = draft.isIncome
        ? null
        : ref
              .read(subscriptionMatcherProvider)
              .match(
                description: draft.bankDescription ?? draft.description,
                amount: draft.amount,
                date: draft.date,
              );
    // The subscription says what an unknown name is for.
    final known = draft.category == 'Diğer'
        ? _subscriptionCategories[subscription?.category]
        : null;
    return draft.copyWith(
      savedRecordId: savedRecordId,
      isSelected: draft.isSelected && savedRecordId == null,
      matchedSubscriptionId: subscription?.id,
      category: known?.$1,
      subcategory: known == null
          ? null
          : known.$2 ??
                guessGroup(
                  known.$1,
                  draft.bankDescription ?? draft.description,
                ),
    );
  }

  static const Map<String, (String, String?)> _subscriptionCategories = {
    'Yapay Zeka (AI)': ('Teknoloji', 'Yapay Zeka'),
    'SaaS & Hizmet': ('Teknoloji', 'Yazılım & Bulut'),
    'Bulut & Sunucu': ('Teknoloji', 'Yazılım & Bulut'),
    'Alan Adı': ('Teknoloji', 'Yazılım & Bulut'),
    'Medya & Eğlence': ('Eğlence', null),
    'Oyun': ('Eğlence', 'Oyun'),
    'Eğitim': ('Eğitim', null),
  };

  Future<void> _read(PickedStatementFile file) async {
    final expenses = await ref.read(expenseRepositoryProvider).getExpenses();
    final incomes = await ref.read(incomeRepositoryProvider).getIncomes();
    final result = await ref
        .read(localStatementReaderProvider)
        .read(file, expenses: expenses, incomes: incomes);
    final accounts = await ref.read(accountRepositoryProvider).getAccounts();
    final balance = result.balance;
    final accountId = balance == null
        ? null
        : findStatementAccount(accounts, balance)?.id;
    final duplicates = findDuplicates(
      result.drafts,
      expenses: expenses,
      incomes: incomes,
      transfers: await ref.read(transferRepositoryProvider).getTransfers(),
      accountId: accountId,
      otherAccountIds: {
        // Without a bank, it may be this one under another name.
        if (balance != null)
          for (final account in accounts)
            if (account.id != accountId && account.bank != null) account.id,
      },
    );
    final annotated = [
      for (final (index, draft) in result.drafts.indexed)
        _annotate(draft, savedRecordId: duplicates[index]),
    ];

    // Only shops are looked up, all at once instead of one by one while
    // scrolling. Names of people stay on the device.
    final logos = ref.read(merchantLogoServiceProvider);
    await logos.keepPrivate([
      for (final draft in annotated)
        if (draft.isPerson) ...[draft.description, ?draft.bankDescription],
    ]);
    unawaited(
      logos.resolveBatch([
        for (final draft in annotated)
          if (!draft.isIncome && !draft.isPerson && draft.note == null)
            draft.description,
      ]),
    );

    _newAccountId = _uuid.v4();
    final accountUpdates = await _planAccountUpdates(result.balance);
    final unlinked = await _findShown(annotated, result.balance);

    if (mounted) {
      setState(() {
        _result = result;
        _accountUpdates = accountUpdates;
        _unlinked = unlinked;
        // New records first; the rest is only there to double-check.
        _drafts = [
          ...annotated.where((d) => !d.isPossibleDuplicate),
          ...annotated.where((d) => d.isPossibleDuplicate),
        ];
      });
    }
  }

  Future<List<Account>> _planAccountUpdates(StatementBalance? balance) async {
    if (balance == null) return const [];
    return planAccountUpdates(
      accounts: await ref.read(accountRepositoryProvider).getAccounts(),
      statement: balance,
      transfers: await ref.read(transferRepositoryProvider).getTransfers(),
      now: ref.read(clockProvider)(),
      newId: _newAccountId,
    );
  }

  /// Saved records that [drafts] show again and that belong to the account
  /// [linkedTo], by default to none yet.
  Future<_SavedRecords> _findShown(
    List<StatementDraft> drafts,
    StatementBalance? balance, {
    String? linkedTo,
  }) async {
    if (balance == null) {
      return (expenses: const <Expense>[], incomes: const <Income>[]);
    }
    final ids = {
      for (final draft in drafts)
        // A selected one is something else that only looks the same.
        if (!draft.isSelected) ?draft.savedRecordId,
    };
    // Newer than the statement, it would change the balance once linked.
    bool isShown(String id, String? accountId, DateTime date) =>
        ids.contains(id) &&
        accountId == linkedTo &&
        !date.isAfter(balance.lastDate);
    final expenses = await ref.read(expenseRepositoryProvider).getExpenses();
    final incomes = await ref.read(incomeRepositoryProvider).getIncomes();
    return (
      expenses: [
        for (final e in expenses)
          if (isShown(e.id, e.accountId, e.date)) e,
      ],
      incomes: [
        for (final i in incomes)
          if (isShown(i.id, i.accountId, i.date)) i,
      ],
    );
  }

  /// The account the records of this statement were paid from.
  Future<String?> _statementAccountId() async {
    final balance = _result?.balance;
    if (balance == null) return null;
    final accounts = await ref.read(accountRepositoryProvider).getAccounts();
    return findStatementAccount(accounts, balance)?.id ?? _newAccountId;
  }

  /// Records the bank wrote the same way, in the same direction.
  bool _isSameShop(StatementDraft a, StatementDraft b) {
    String keyOf(StatementDraft draft) =>
        MerchantMemory.keyOf(draft.bankDescription ?? draft.description);
    return a.isIncome == b.isIncome && keyOf(a) == keyOf(b);
  }

  Future<void> _editDraft(int index) async {
    final target = _drafts[index];
    final edit = await showDraftEditSheet(
      context,
      draft: target,
      siblingCount: _drafts.where((d) => _isSameShop(d, target)).length - 1,
    );
    if (edit == null || !mounted) return;
    setState(() {
      _drafts = [
        for (final (i, draft) in _drafts.indexed)
          if (i == index || (edit.applyToAll && _isSameShop(draft, target)))
            draft.copyWith(
              description: edit.name,
              category: edit.category,
              subcategory: edit.group,
              clearSubcategory: edit.group == null,
            )
          else
            draft,
      ];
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
    if ((selected.isEmpty && !_changesOnlyAccounts) || _saving) {
      return;
    }
    AppHaptics.medium();
    setState(() => _saving = true);

    final repository = ref.read(statementRepositoryProvider);
    final linker = ref.read(subscriptionLinkerProvider);
    final logos = ref.read(merchantLogoServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    final now = ref.read(nowProvider);
    final balance = _result?.balance;

    final _SavedRecords unlinked;
    final List<Account> accountUpdates;
    try {
      final accountId = await _statementAccountId();
      unlinked = await _findShown(_drafts, balance);
      final linked = accountId == null
          ? (expenses: const <Expense>[], incomes: const <Income>[])
          : await _findShown(_drafts, balance, linkedTo: accountId);
      accountUpdates = await _planAccountUpdates(balance);
      // The new balance contains everything the statement shows, so none of it
      // may look newer.
      final balanceSetAt = accountUpdates
          .where((account) => account.id == accountId)
          .firstOrNull
          ?.balanceSetAt;
      bool isLater(DateTime time) =>
          balanceSetAt != null && time.isAfter(balanceSetAt);
      final importedAt = isLater(now) ? balanceSetAt! : now;
      // However they are filed, names of people are not looked up later.
      await logos.keepPrivate([
        for (final draft in selected)
          if (draft.isPerson) draft.description,
      ]);
      await repository.saveStatement(
        expenses: [
          for (final e in [...unlinked.expenses, ...linked.expenses])
            if (e.accountId == null || isLater(e.createdAt))
              e.copyWith(
                accountId: accountId,
                createdAt: isLater(e.createdAt) ? balanceSetAt : null,
              ),
          for (final draft in selected.where((d) => !d.isIncome))
            Expense(
              id: _uuid.v4(),
              date: DateTime(draft.date.year, draft.date.month, draft.date.day),
              description: draft.description,
              amount: draft.amount,
              currency: 'TRY',
              category: draft.category,
              subcategory: draft.subcategory,
              bankDescription: draft.bankDescription,
              subscriptionId: draft.subscriptionId,
              accountId: accountId,
              createdAt: importedAt,
              updatedAt: now,
            ),
        ],
        incomes: [
          for (final i in [...unlinked.incomes, ...linked.incomes])
            if (i.accountId == null || isLater(i.createdAt))
              i.copyWith(
                accountId: accountId,
                createdAt: isLater(i.createdAt) ? balanceSetAt : null,
              ),
          for (final draft in selected.where((d) => d.isIncome))
            Income(
              id: _uuid.v4(),
              date: DateTime(draft.date.year, draft.date.month, draft.date.day),
              description: draft.description,
              amount: draft.amount,
              category: draft.category,
              bankDescription: draft.bankDescription,
              accountId: accountId,
              createdAt: importedAt,

              updatedAt: now,
            ),
        ],
        accounts: accountUpdates,
      );
    } catch (error) {
      debugPrint('Ekstre kaydedilemedi: $error');
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Kaydedilemedi, hiçbir kayıt eklenmedi. Tekrar dene.'),
          ),
        );
      }
      return;
    }

    final linkedIds = {for (final draft in selected) ?draft.subscriptionId};
    var isSettled = true;
    try {
      await linker.settle(linkedIds);
    } catch (error) {
      // The records are in, so saving again would only double them.
      debugPrint('Abonelik tarihleri güncellenemedi: $error');
      isSettled = false;
    }

    if (mounted) {
      final linked = unlinked.expenses.length + unlinked.incomes.length;
      final imported = [
        if (selected.isNotEmpty)
          '${_countText(selected)} içe aktarıldı.'
        else if (accountUpdates.isNotEmpty)
          'Bakiye güncellendi.',
        if (linked > 0) '$linked eski kayıt hesaba bağlandı.',
      ].join(' ');
      final message = linkedIds.isEmpty
          ? imported
          : isSettled
          ? '$imported ${linkedIds.length} abonelik ödendi olarak işlendi.'
          : '$imported Abonelik tarihleri güncellenemedi.';
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// `12 harcama`, `3 gelir` or `12 harcama, 3 gelir`.
  String _countText(List<StatementDraft> drafts) {
    final incomes = drafts.where((d) => d.isIncome).length;
    final expenses = drafts.length - incomes;
    return [
      if (expenses > 0 || incomes == 0)
        AppFormatters.itemCount(expenses, 'harcama'),
      if (incomes > 0) AppFormatters.itemCount(incomes, 'gelir'),
    ].join(', ');
  }

  int get _unlinkedCount =>
      _unlinked.expenses.length + _unlinked.incomes.length;

  /// Whether saving is useful without selecting any record.
  bool get _changesOnlyAccounts =>
      _accountUpdates.isNotEmpty || _unlinkedCount > 0;

  void _reset() {
    setState(() {
      _unlinked = (expenses: const [], incomes: const []);
      _selectedFile = null;
      _result = null;
      _accountUpdates = const [];
      _drafts = const [];
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_saving, child: _buildScreen(context));

  Widget _buildScreen(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = context.semanticColors;

    final hasResults = _result != null;
    final canSave =
        hasResults && (_drafts.isNotEmpty || _accountUpdates.isNotEmpty);
    final selectedCount = _drafts.where((d) => d.isSelected).length;
    double selectedTotal(bool Function(StatementDraft draft) test) => _drafts
        .where((d) => d.isSelected && test(d))
        .fold<double>(0, (sum, d) => sum + d.amount);
    bool isRefund(StatementDraft d) =>
        d.isIncome && d.category == IncomeCategories.refund;
    final refundTotal = selectedTotal(isRefund);
    final incomeTotal = selectedTotal((d) => d.isIncome && !isRefund(d));
    final hasIncomes = incomeTotal + refundTotal > 0;
    final expenseTotal = AppFormatters.currency(
      selectedTotal((d) => !d.isIncome),
    );

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: _saving
              ? null
              : () =>
                    context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: const Text('Ekstre Yükle'),
      ),
      bottomNavigationBar: canSave
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                color: scheme.surfaceContainerLow,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hasIncomes) ...[
                      Text(
                        [
                          'Gider $expenseTotal',
                          if (incomeTotal > 0)
                            'Gelir ${AppFormatters.currency(incomeTotal)}',
                          if (refundTotal > 0)
                            'İade ${AppFormatters.currency(refundTotal)}',
                        ].join(' • '),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantic.mutedText,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FilledButton(
                      onPressed:
                          (selectedCount == 0 && !_changesOnlyAccounts) ||
                              _saving
                          ? null
                          : _saveSelected,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: Text(
                        _saving
                            ? 'Kaydediliyor...'
                            : selectedCount == 0 && _accountUpdates.isNotEmpty
                            ? 'Yalnızca Bakiyeyi Güncelle'
                            : selectedCount == 0 && _unlinkedCount > 0
                            ? 'Kayıtları Hesaba Bağla ($_unlinkedCount)'
                            : hasIncomes
                            ? 'Seçilenleri Kaydet ($selectedCount)'
                            : 'Seçilenleri Kaydet ($selectedCount • $expenseTotal)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          canSave ? 24 : 96,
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
      // Outlined dropzone card (border allowed on empty/upload target)
      InkWell(
        onTap: _reading ? null : _pickFile,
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
                    ? 'PDF, XLS veya XLSX (maks. 20 MB)'
                    : _formatBytes(file.bytes.length),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
              if (_reading) ...[
                const SizedBox(height: 16),
                const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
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
      if (_errorMessage != null) ...[
        const SizedBox(height: 12),
        StatementSampleOffer(file: _selectedFile),
      ],
      const SizedBox(height: 16),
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
                      'Ekstren telefonunda okunur',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: semantic.income,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Dosyan telefonundan çıkmaz. '
                      'Yalnızca logo bulmak için işyeri adları sorulur.\n\n'
                      'Denenen bankalar\n'
                      '• İş Bankası: PDF, Excel\n'
                      '• Enpara: PDF, Excel\n'
                      '• Papara: Excel\n\n'
                      'Diğer bankaların hesap hareketleri de denenir. '
                      'PDF okunmazsa Excel dosyasını dene.',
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
      if (_errorMessage == null) ...[
        const SizedBox(height: 12),
        const StatementSampleOffer(),
      ],
    ];
  }

  List<Widget> _buildReviewContent(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) {
    final result = _result!;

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
                      '${_countText(_drafts)} bulundu',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (result.period.isNotEmpty)
                    Text(
                      result.period,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: semantic.mutedText,
                      ),
                    ),
                ],
              ),
              ..._buildReadSummary(result, theme, semantic),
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
              'İçe aktarılacak bir işlem bulunamadı.',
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

  List<Widget> _buildReadSummary(
    StatementReadResult result,
    ThemeData theme,
    AppSemanticColors semantic,
  ) {
    final bank = result.bankName ?? 'Banka adı bulunamadı';
    return [
      for (final (text, color) in [
        if (result.brokenBalances == 0)
          (
            '$bank • ${result.entryCount} işlemin bakiyesi tuttu',
            semantic.income,
          )
        else
          (
            '$bank • ${result.brokenBalances} satırda bakiye tutmadı, '
                'eksik işlem olabilir',
            semantic.warning,
          ),
        if (result.skippedCount > 0)
          (
            '${result.skippedCount} işlem atlandı: kendi hesapların arasındaki '
                'transferler, iptaller ve 0 TL\'lik kayıtlar',
            semantic.mutedText,
          ),
        ..._balanceNotes(result.balance, semantic),
        if (result.foreignCurrencyRows > 0)
          (
            '${result.foreignCurrencyRows} döviz işlemi alınmadı',
            semantic.warning,
          ),
        if (_drafts.where((d) => d.isPossibleDuplicate).length case final count
            when count > 0)
          (
            '$count işlem zaten kayıtlı görünüyor, listenin sonunda',
            semantic.mutedText,
          ),
        if (_drafts.any((d) => d.note != null))
          (
            'Kişilerle transferler ve nakit çekimler seçilmedi. '
                'Harcama ya da gelir olanları işaretle.',
            semantic.mutedText,
          ),
      ]) ...[
        const SizedBox(height: 8),
        Text(text, style: theme.textTheme.bodySmall?.copyWith(color: color)),
      ],
    ];
  }

  /// What saving this statement does to the account balances.
  List<(String, Color)> _balanceNotes(
    StatementBalance? balance,
    AppSemanticColors semantic,
  ) {
    if (balance == null) return const [];
    final accounts = ref.watch(accountsStreamProvider).value ?? const [];
    final lots = ref.watch(fundLotsStreamProvider).value ?? const [];
    final bankUpdate = _accountUpdates
        .where((a) => a.kind == AccountKind.bank)
        .firstOrNull;
    return [
      if (bankUpdate != null)
        (
          '${bankUpdate.name} bakiyesi '
              '${AppFormatters.currency(bankUpdate.balance)} olacak',
          semantic.income,
        )
      else
        (
          'Hesap bakiyen bu ekstreden daha yeni, değişmeyecek',
          semantic.mutedText,
        ),
      if (_unlinkedCount > 0)
        (
          'Daha önce kaydettiğin $_unlinkedCount kayıt '
              '${bankUpdate?.name ?? balance.bank} hesabına bağlanacak',
          semantic.mutedText,
        ),
      for (final kind in const [AccountKind.savings, AccountKind.investment])
        if (balance.hasMoves(kind))
          if (_accountUpdates.where((a) => a.kind == kind).firstOrNull
              case final update?)
            (
              lots.any((lot) => lot.accountId == update.id)
                  ? '${update.name} hesabındaki TL '
                        '${AppFormatters.currency(update.balance - spentOnFunds(lots, update.id))} olacak'
                  : '${update.name} bakiyesi '
                        '${AppFormatters.currency(update.balance)} olacak',
              semantic.income,
            )
          else if (!accounts.any(
            (a) => a.kind == kind && a.bank == balance.bank,
          ))
            (
              '${kind.labelTr} hesabına aktarım var. Takip etmek için '
                  'Bütçeler\'den ${balance.bank} ${kind.labelTr.toLowerCase()} '
                  'hesabını ekle.',
              semantic.mutedText,
            ),
    ];
  }

  Widget _buildDraftCard(
    int index,
    StatementDraft draft,
    ThemeData theme,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) {
    final meta = draft.isIncome
        ? IncomeCategories.fromKey(draft.category)
        : ExpenseCategories.fromKey(draft.category);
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
            final copy = List<StatementDraft>.from(_drafts);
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
                    final copy = List<StatementDraft>.from(_drafts);
                    copy[index] = copy[index].copyWith(
                      isSelected: value ?? false,
                    );
                    _drafts = copy;
                  });
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: draft.isIncome
                    ? SizedBox.square(
                        dimension: 36,
                        child: Icon(meta.icon, color: meta.color),
                      )
                    : MerchantLogoAvatar(
                        description: draft.description,
                        category: draft.category,
                        isPerson: draft.isPerson,
                        size: 36,
                        borderRadius: 10,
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
                          '${draft.isIncome ? '+' : ''}'
                          '${AppFormatters.currency(draft.amount)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: draft.isIncome
                                ? semantic.income
                                : semantic.expense,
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
                          onTap: () => _editDraft(index),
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
                                  draft.subcategory ?? meta.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: meta.color,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.edit_rounded,
                                  size: 11,
                                  color: meta.color,
                                  semanticLabel: 'Düzenle',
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
                                final copy = List<StatementDraft>.from(
                                  _drafts,
                                );
                                copy[index] = copy[index].copyWith(
                                  linkToSubscription: value,
                                );
                                _drafts = copy;
                              });
                            },
                          ),
                        if (draft.note case final note?)
                          Text(
                            note,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: semantic.warning,
                              fontWeight: FontWeight.w600,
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

typedef _SavedRecords = ({List<Expense> expenses, List<Income> incomes});
