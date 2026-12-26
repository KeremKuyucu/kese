import '../models/transfer.dart';

/// Abstract repository contract for transfers between the user's accounts.
abstract class TransferRepository {
  /// Emits all non-deleted transfers (newest first) whenever records change.
  Stream<List<Transfer>> watchTransfers();

  Future<List<Transfer>> getTransfers();

  /// Inserts [transfer], or restores/overwrites the record with the same id.
  Future<void> saveTransfer(Transfer transfer);

  Future<void> softDeleteTransfer(String id);

  void dispose();
}
