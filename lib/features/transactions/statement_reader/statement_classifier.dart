import '../../../core/constants/categories.dart';
import '../../../core/utils/bank_name_cleaner.dart';
import '../../../core/utils/merchant_normalizer.dart';
import '../../../domain/models/account.dart';
import '../statement_draft.dart';
import 'merchant_memory.dart';
import 'statement_parser.dart';

/// Names and IBANs that belong to the user, collected from their statements.
class StatementOwner {
  const StatementOwner({
    this.names = const {},
    this.ibans = const {},
    this.banks = const {},
  });

  final Set<String> names;
  final Set<String> ibans;

  /// Other banks where the user has an account. Papara writes only the bank's
  /// name when the user sends money to themselves.
  final Set<String> banks;
}

/// Decides which movements are spending, which are income and which are neither.
///
/// Transfers with other people may be a debt, a gift or a shared bill. They are
/// offered with a note and left unselected, unless [memory] knows that the user
/// saved the same name before.
({List<StatementDraft> drafts, int skipped}) classifyStatement(
  List<StatementEntry> entries, {
  required StatementOwner owner,
  required MerchantMemory memory,
}) {
  final cancelled = _cancelledPairs(entries);
  final names = [
    for (final name in owner.names)
      if (_fold(name).contains(' ')) RegExp('\\b${_fold(name)}\\b'),
  ];
  final surnames = {
    for (final name in owner.names)
      if (_fold(name).contains(' ')) _fold(name).split(' ').last,
  };

  final banks = owner.banks.map(_fold).toSet();

  final drafts = <StatementDraft>[];
  var skipped = 0;
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    final type = _fold(entry.type);
    final text = _fold(entry.description);
    final compact = entry.description.replaceAll(' ', '');
    final counterparty = _counterparty(entry.description);
    final foldedCounterparty = _fold(counterparty);
    final isTransfer = RegExp(
      r'\b(fast|eft|havale|transfer\w*|virman|para yatirma)\b',
    ).hasMatch(type);
    final isCash = !isTransfer && RegExp(r'\bpara cekme\b').hasMatch(type);
    final isOwn =
        entry.ownPot == AccountKind.savings ||
        (isTransfer &&
            // Only as the other side: salaries and rents often carry the
            // user's name in their note.
            (names.any((name) => name.hasMatch(foldedCounterparty)) ||
                RegExp(r'\bhesabim').hasMatch(text) ||
                owner.ibans.any(compact.contains) ||
                banks.contains(foldedCounterparty)));

    if (entry.amount == 0 || isOwn || cancelled.contains(i)) {
      skipped++;
      continue;
    }

    final isIncome = entry.amount > 0;
    var bankText = entry.description;
    String? name;
    var category = '';
    String? group;
    String? note;
    var isPerson = false;
    if (isTransfer && RegExp(r'^(ucret|bsmv)\b').hasMatch(text)) {
      name = '${entry.type} ücreti';
      category = 'Finans';
      group = 'Ücret & Vergi';
    } else if (entry.ownPot == AccountKind.investment) {
      name = 'Yatırım hesabı';
      category = isIncome ? 'Yatırım' : 'Finans';
      group = isIncome ? null : 'Yatırım';
      note = 'Yatırım aktarımı';
    } else if (isTransfer) {
      bankText = counterparty;
      name = bankText;
      final isCompany = RegExp(
        r'\b(a s|as|anonim|ltd|limited|sirketi|ticaret|san|tic)\b',
      ).hasMatch(foldedCounterparty);
      isPerson = !isCompany;
      if (isIncome) {
        if (RegExp(r'\b(maas|ucret odemesi)').hasMatch(text)) {
          category = 'Maaş';
        } else if (RegExp(r'\b(burs\w*|kyk|kredi ve yurtlar)\b')
            .hasMatch(text)) {
          category = 'Burs';
        } else {
          final isRelative = surnames.contains(
            foldedCounterparty.split(' ').last,
          );
          category = isRelative ? 'Aile Desteği' : 'Diğer';
          note = 'Gelen transfer';
        }
      } else if (!isCompany) {
        category = 'Finans';
        group = ExpenseCategories.toPerson;
        note = 'Giden transfer';
      }
    } else if (isCash) {
      name = 'Nakit çekim';
      category = isIncome ? 'Diğer' : 'Finans';
      group = isIncome ? null : 'Nakit Çekim';
      note = 'Nakit';
    } else if (isIncome) {
      category = 'İade';
    }
    if (bankText.isEmpty) bankText = entry.type;

    if (note != null) {
      final saved = memory.recall(bankText, isIncome: isIncome);
      if (saved != null) {
        name = saved.name ?? name;
        category = saved.category;
        group = saved.group;
        note = null;
      }
    } else if (category.isEmpty) {
      final suggestion = memory.suggest(bankText);
      name = suggestion.name;
      category = suggestion.category;
      group = suggestion.group;
    } else {
      name = memory.recall(bankText, isIncome: isIncome)?.name ?? name;
    }

    drafts.add(
      StatementDraft(
        date: entry.date,
        description: name ?? cleanBankName(bankText),
        bankDescription: bankText,
        amount: entry.amount.abs(),
        category: category,
        subcategory: group,
        isIncome: isIncome,
        isPerson: isPerson,
        note: note,
        isSelected: note == null,
      ),
    );
  }
  return (drafts: drafts, skipped: skipped);
}

String _fold(String value) =>
    MerchantNormalizer.foldTurkish(value)
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .trim();

/// A cancelled payment and its cancellation add up to nothing.
Set<int> _cancelledPairs(List<StatementEntry> entries) {
  final result = <int>{};
  for (var i = 0; i < entries.length; i++) {
    final name = RegExp(r'İptal \((.+)\)')
        .firstMatch(entries[i].description)
        ?.group(1);
    if (name == null) continue;
    for (var j = 0; j < entries.length; j++) {
      if (!result.contains(j) &&
          entries[j].amount == -entries[i].amount &&
          entries[j].description.contains(name)) {
        result.addAll([i, j]);
        break;
      }
    }
  }
  return result;
}

/// Name of the other side, without account numbers, references and phrases
/// repeated by the bank.
String _counterparty(String description) {
  // Papara hides names of other users: "B*** B*** K***-".
  if (RegExp(r'^\p{L}\*{2,}', unicode: true).hasMatch(description)) {
    return description.replaceFirst(RegExp(r'\s*-\s*$'), '');
  }
  var name = description.split(RegExp(r'[*,]')).first;
  final dash = name.indexOf('-');
  if (dash > 0) name = name.substring(0, dash);
  name = name.trim();
  return name.isEmpty ? description : name;
}
