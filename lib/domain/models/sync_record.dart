/// What every record kept both on the device and on the server has.
abstract interface class SyncRecord {
  String get id;
  DateTime get updatedAt;

  /// Set instead of removing the record, so other devices learn about it.
  DateTime? get deletedAt;

  /// False while a local change still has to reach the server.
  bool get isSynced;
}
