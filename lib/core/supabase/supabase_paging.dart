/// Default page size matching Supabase/PostgREST `max_rows` (1,000).
const int kSupabasePageSize = 1000;

/// Fetches every row across all PostgREST pages using inclusive `[from, to]`
/// offsets until a short (or empty) page arrives.
///
/// Callers MUST apply a stable, unique tie-breaker order (such as
/// `expense_date DESC, id DESC`) in [fetchPage]. Passing [idOf] additionally
/// deduplicates rows if concurrent writes shift page offsets mid-scan.
Future<List<T>> fetchAllPaged<T>({
  required Future<List<T>> Function(int from, int to) fetchPage,
  int pageSize = kSupabasePageSize,
  String Function(T item)? idOf,
}) async {
  if (pageSize <= 0) {
    throw ArgumentError.value(pageSize, 'pageSize', 'Must be positive');
  }

  final results = <T>[];
  final seenIds = idOf != null ? <String>{} : null;
  var offset = 0;

  while (true) {
    final page = await fetchPage(offset, offset + pageSize - 1);
    if (page.isEmpty) break;

    for (final item in page) {
      if (seenIds == null || seenIds.add(idOf!(item))) {
        results.add(item);
      }
    }

    if (page.length < pageSize) break;
    offset += pageSize;
  }

  return results;
}
