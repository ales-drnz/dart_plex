// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'dart:collection';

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
  ///
  /// [atOnce] is how many pages travel together, 1 to 3. With 2 or 3 a
  /// whole library arrives sooner, also when the listener only collects the
  /// rows, and the server works harder meanwhile. The pages still come in
  /// order. The end shows only in a page that is not full, so up to
  /// `atOnce - 1` requests past it come back empty. A subscription
  /// cancelled meanwhile leaves the requests on their way to finish. The
  /// next page starts where this one should end, so [fetch] must not bring
  /// more rows than it is asked for.
  static Stream<List<T>> pages<T>(
    Future<List<T>> Function(int start, int size) fetch, {
    int pageSize = 100,
    int start = 0,
    int? limit,
    bool prefetch = false,
    int atOnce = 1,
  }) async* {
    if (pageSize <= 0) {
      throw ArgumentError.value(pageSize, 'pageSize', 'must be positive');
    }
    if (atOnce < 1 || atOnce > 3) {
      throw ArgumentError.value(atOnce, 'atOnce', 'must be 1, 2 or 3');
    }
    if (limit != null && limit <= 0) return;
    final coming = Queue<(int, Future<List<T>>)>();
    var delivered = 0;
    var asked = 0;
    void ask() {
      while (coming.length < atOnce) {
        // From what came, not from what was asked for, when nothing is on
        // its way: a page can hold more than its size.
        if (coming.isEmpty) asked = delivered;
        final left = limit == null ? pageSize : limit - asked;
        if (left <= 0) return;
        final size = left < pageSize ? left : pageSize;
        // Its error is read when the page is awaited; until then, or if
        // nobody listens any more, it is not an uncaught one.
        coming.add((size, fetch(start + asked, size)..ignore()));
        asked += size;
      }
    }

    while (true) {
      ask();
      final (size, next) = coming.removeFirst();
      final page = await next;
      if (page.isEmpty) return;
      delivered += page.length;
      final last = page.length < size || (limit != null && delivered >= limit);
      if (!last && (prefetch || atOnce > 1)) ask();
      yield page;
      if (last) return;
    }
  }

  /// Every row of a list endpoint, one by one; see [pages].
  static Stream<T> items<T>(
    Future<List<T>> Function(int start, int size) fetch, {
    int pageSize = 100,
    int start = 0,
    int? limit,
    bool prefetch = false,
    int atOnce = 1,
  }) => pages(
    fetch,
    pageSize: pageSize,
    start: start,
    limit: limit,
    prefetch: prefetch,
    atOnce: atOnce,
  ).expand((page) => page);
}
