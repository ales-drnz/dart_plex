// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// What the sub-APIs share when they read one thing. Not exported.
library;

import '../plex_connection.dart';
import '../plex_exception.dart';

/// The answer of [call], or `null` when the server answers `404`: for a
/// read of one thing by its id, a confirmed absence is an answer, not a
/// failure. Every other error is thrown as it came.
Future<T?> nullOnNotFound<T>(Future<T?> Function() call) async {
  try {
    return await call();
  } on PlexException catch (e) {
    if (e.isNotFound) return null;
    rethrow;
  }
}

/// Requests that read one thing.
extension PlexLookups on PlexConnection {
  /// [PlexConnection.requestJson], answering `null` on a `404` (see
  /// [nullOnNotFound]) and when [parse] finds nothing in the answer.
  Future<R?> requestJsonOrNull<R>(
    String path,
    R? Function(Object? json) parse, {
    Map<String, Object?>? queryParameters,
    bool coalesce = true,
  }) => nullOnNotFound(
    () => requestJson(
      path,
      parse,
      queryParameters: queryParameters,
      coalesce: coalesce,
    ),
  );
}
