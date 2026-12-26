/// Thrown when a file cannot be read reliably on the device.
class StatementUnreadableException implements Exception {
  const StatementUnreadableException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A table read from a statement file. Cells hold a [String], a [num] or
/// `null`; text around the table is kept as ordinary rows.
class StatementSheet {
  const StatementSheet(this.rows);

  final List<List<Object?>> rows;
}
