import 'package:flutter/foundation.dart';

import '../accounts/account_balances.dart';

/// Editable record read from a statement, before it is saved.
@immutable
class StatementDraft {
  const StatementDraft({
    required this.date,
    required this.description,
    required this.amount,
    required this.category,
    this.subcategory,
    this.bankDescription,
    this.isSelected = true,
    this.savedRecordId,
    this.matchedSubscriptionId,
    this.linkToSubscription = true,
    this.isIncome = false,
    this.isPerson = false,
    this.note,
  });

  final DateTime date;
  final String description;
  final double amount;
  final String category;
  final String? subcategory;

  /// The bank's own text; [description] is the name to show and save.
  final String? bankDescription;
  final bool isSelected;

  /// The saved expense or income this probably is, if any.
  final String? savedRecordId;

  /// Subscription this charge appears to pay for, if any.
  final String? matchedSubscriptionId;

  /// Whether the user keeps the suggested subscription match.
  final bool linkToSubscription;

  /// Money that came in; [category] is then one of the income categories.
  final bool isIncome;

  /// The other side is a person as far as one can tell, not a shop.
  final bool isPerson;

  /// Why the user should look at this record before saving it, if at all.
  final String? note;

  bool get isPossibleDuplicate => savedRecordId != null;

  String? get subscriptionId =>
      linkToSubscription ? matchedSubscriptionId : null;

  StatementDraft copyWith({
    String? description,
    String? category,
    String? subcategory,
    bool clearSubcategory = false,
    bool? isSelected,
    String? savedRecordId,
    String? matchedSubscriptionId,
    bool? linkToSubscription,
  }) {
    return StatementDraft(
      date: date,
      description: description ?? this.description,
      amount: amount,
      category: category ?? this.category,
      subcategory: clearSubcategory ? null : (subcategory ?? this.subcategory),
      bankDescription: bankDescription,
      isSelected: isSelected ?? this.isSelected,
      savedRecordId: savedRecordId ?? this.savedRecordId,
      matchedSubscriptionId:
          matchedSubscriptionId ?? this.matchedSubscriptionId,
      linkToSubscription: linkToSubscription ?? this.linkToSubscription,
      isIncome: isIncome,
      isPerson: isPerson,
      note: note,
    );
  }
}

/// Everything the reader found in one statement file.
@immutable
class StatementReadResult {
  const StatementReadResult({
    required this.period,
    required this.drafts,
    required this.bankName,
    required this.entryCount,
    this.skippedCount = 0,
    this.brokenBalances = 0,
    this.foreignCurrencyRows = 0,
    this.balance,
  });

  final String period;
  final List<StatementDraft> drafts;
  final String? bankName;
  final int entryCount;
  final int skippedCount;
  final int brokenBalances;
  final int foreignCurrencyRows;

  /// `null` when the bank is not known.
  final StatementBalance? balance;
}
