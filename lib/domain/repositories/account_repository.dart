import '../models/account.dart';

/// Abstract repository contract for accounts and their balances.
abstract class AccountRepository {
  /// Emits all non-deleted accounts (oldest first) whenever records change.
  Stream<List<Account>> watchAccounts();

  Future<List<Account>> getAccounts();

  /// Inserts [accounts], or restores/overwrites records with the same id.
  Future<void> saveAccounts(List<Account> accounts);

  Future<void> softDeleteAccount(String id);

  void dispose();
}
