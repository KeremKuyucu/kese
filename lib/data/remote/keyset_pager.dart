/// Reads every row of a remote table page by page.
///
/// PostgREST silently caps each response (1000 rows by default), and the sync
/// engine deletes local rows that are missing from the remote result. A capped
/// response would therefore delete valid local records. Pages are requested by
/// key ("after this id") instead of by offset, so rows inserted or removed while
/// paging cannot shift others out of the result.
///
/// Reading stops only at an empty page, because the server's cap may be lower
/// than the requested page size.
Future<List<Map<String, dynamic>>> fetchAllPages({
  required String key,
  required Future<List<Map<String, dynamic>>> Function(String? after) fetchPage,
}) async {
  final rows = <Map<String, dynamic>>[];
  String? after;
  while (true) {
    final page = await fetchPage(after);
    if (page.isEmpty) {
      return rows;
    }
    rows.addAll(page);
    after = page.last[key] as String;
  }
}
