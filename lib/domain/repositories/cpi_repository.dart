import '../models/cpi_index.dart';

/// Abstract repository contract for monthly TÜFE / CPI index data.
abstract class CpiRepository {
  Stream<List<CpiIndex>> watchCpiIndices();

  Future<List<CpiIndex>> getCpiIndices();

  void dispose();
}
