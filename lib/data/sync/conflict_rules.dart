import '../../domain/models/income.dart';
import '../../domain/models/sync_record.dart';

/// What the latest change alone does not settle when a record was changed both
/// here and on the server.
class ConflictRules<T extends SyncRecord> {
  const ConflictRules();

  /// Whether the app wrote [local] on its own, so that any change by a person
  /// goes before it.
  bool isAutomatic(T local) => false;

  /// [local] as it is sent although the server has changed to [remote].
  T merge(T local, T remote) => local;

  /// Id of the record the app may have added because of [record].
  String? successorIdOf(T record) => null;

  /// Whether [remote] no longer has a successor.
  bool isEnded(T remote) => false;

  /// [successor], which a person has changed, without successors of its own.
  T ended(T successor) => successor;
}

/// A monthly income that was stopped or deleted elsewhere must not go on
/// because this device had not heard of it.
class IncomeConflictRules extends ConflictRules<Income> {
  const IncomeConflictRules();

  @override
  bool isAutomatic(Income local) => local.isUntouchedRepeat;

  @override
  Income merge(Income local, Income remote) =>
      // Undoing a deletion brings the record back as it was.
      !remote.isDeleted && isEnded(remote) ? ended(local) : local;

  @override
  String? successorIdOf(Income record) => record.nextOccurrenceId;

  @override
  bool isEnded(Income remote) => remote.isDeleted || remote.repeatDay == null;

  @override
  Income ended(Income successor) => successor.copyWith(clearRepeatDay: true);
}
