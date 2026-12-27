// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Walk a paged endpoint page by page.
///
/// ```dart
/// final tracks = PlexPaging.items(
///   (start, size) => plex.library.grandchildren(
///     ratingKey: artistKey,
///     start: start,
///     size: size,
///   ),
/// );
/// ```
///
/// {@category Errors and paging}
abstract final class PlexPaging {
  /// Pages of a list endpoint, fetched one after the other as the stream
  /// is listened to.
  ///
  /// [fetch] reads one page: the rows from [start], at most `size` of
  /// them. Paging stops at the first page shorter than [pageSize] (the
  /// server has no more), or once [limit] rows have been delivered.
  /// Cancelling the subscription stops it before the next request; pair
  /// it with a cancel token to drop the request in flight too.
  ///
  /// Each page costs one request. When the total is an exact multiple of
  /// [pageSize] the last request comes back empty: a page cannot tell
  /// that it was the last one.
  ///
  /// With [prefetch] the request for the next page is sent before a page
  /// is handed over, so it travels while the listener works on this one:
  /// a walk that stores each page costs the slower of the two per page,
  /// not their sum. A subscription cancelled meanwhile leaves that one
  /// request to finish, unless a cancel token drops it.
  static Stream<List<T>> pages<T>(
    Future<List<T>> Function(int start, int size) fetch, {
    int pageSize = 100,
    int start = 0,
    int? limit,
    bool prefetch = false,
  }) async* {
    if (pageSize <= 0) {
      throw ArgumentError.value(pageSize, 'pageSize', 'must be positive');
    }
    if (limit != null && limit <= 0) return;
    int sizeAfter(int delivered) =>
        limit == null || limit - delivered >= pageSize
        ? pageSize
        : limit - delivered;
    var offset = start;
    var delivered = 0;
    var want = sizeAfter(0);
    var next = fetch(offset, want);
    while (true) {
      final page = await next;
      if (page.isEmpty) return;
      delivered += page.length;
      offset += page.length;
      final last = page.length < want || (limit != null && delivered >= limit);
      if (!last && prefetch) {
        want = sizeAfter(delivered);
        // Its error is read when the page is awaited; until then, or if
        // nobody listens any more, it is not an uncaught one.
        next = fetch(offset, want)..ignore();
      }
      yield page;
      if (last) return;
      if (!prefetch) {
        want = sizeAfter(delivered);
        next = fetch(offset, want);
      }
    }
  }

  /// Every row of a list endpoint, one by one; see [pages].
  static Stream<T> items<T>(
    Future<List<T>> Function(int start, int size) fetch, {
    int pageSize = 100,
    int start = 0,
    int? limit,
    bool prefetch = false,
  }) => pages(
    fetch,
    pageSize: pageSize,
    start: start,
    limit: limit,
    prefetch: prefetch,
  ).expand((page) => page);
}
