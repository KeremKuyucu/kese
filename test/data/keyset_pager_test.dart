import 'package:flutter_finance_tracker/data/remote/keyset_pager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads every row even when the server caps pages', () async {
    final ids = [
      for (var i = 0; i < 2350; i++) i.toString().padLeft(5, '0'),
    ];
    var requests = 0;

    final rows = await fetchAllPages(
      key: 'id',
      fetchPage: (after) async {
        requests++;
        return ids
            .where((id) => after == null || id.compareTo(after) > 0)
            .take(1000)
            .map((id) => <String, dynamic>{'id': id})
            .toList();
      },
    );

    expect(rows.map((row) => row['id']), ids);
    expect(requests, 4);
  });

  test('a failing page fails the whole read instead of returning part', () {
    expect(
      fetchAllPages(
        key: 'id',
        fetchPage: (after) async {
          if (after != null) throw Exception('offline');
          return [
            {'id': 'a'},
          ];
        },
      ),
      throwsException,
    );
  });
}
