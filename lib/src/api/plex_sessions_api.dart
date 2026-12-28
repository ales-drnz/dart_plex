// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import '../parsing/plex_json.dart';
import '../parsing/plex_parsing.dart';
import '../parsing/plex_query.dart';
import '../plex_connection.dart';
import '../plex_models.dart';
import '../plex_urls.dart';
import '../plex_vocabulary.dart';
import 'plex_lookup_helpers.dart';

/// `/status/sessions` and `/status/sessions/history/*` — "what's
/// playing on the server right now" and "what was played in the past".
///
/// Sessions include both the user's own playback and any other
/// concurrent client. Useful for showing a "now playing on server"
/// dashboard, or to detect when the user is already streaming
/// elsewhere before starting a new transcode.
///
/// {@category Playback and play queues}
class PlexSessionsApi {
  static const String _libraryIdentifier = 'com.plexapp.plugins.library';

  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.sessions].
  PlexSessionsApi(this._http);

  /// All active playback sessions on the server.
  Future<List<PlexSession>> active() => _http.requestJson(
    '/status/sessions',
    itemsOf('Metadata', PlexSession.fromJson),
  );

  /// Past sessions (scrobble history).
  ///
  /// [accountId] filters to one user (`1` is the owner). [mindate]
  /// uses `viewedAt >= unixtime` and [maxdate] uses `viewedAt <= unixtime`
  /// (both bounds inclusive). [ratingKey] keeps the plays of one item; for an
  /// item the server does not have it answers 404.
  ///
  /// [excludeElements] and [excludeFields] leave child elements and
  /// attributes out of each entry, for a lighter page.
  Future<PlexMediaContainer<PlexHistoryEntry>> history({
    int? accountId,
    int? mindate,
    int? maxdate,
    int? librarySectionId,
    int start = 0,
    int size = 50,
    PlexSort? sort,
    String? ratingKey,
    List<String> excludeElements = const [],
    List<String> excludeFields = const [],
  }) => _http.requestJson(
    '/status/sessions/history/all',
    queryParameters: {
      'X-Plex-Container-Start': start,
      'X-Plex-Container-Size': size,
      'accountID': ?accountId,
      // In the URL these read `viewedAt>=1000` and `viewedAt<=2000`. PMS
      // ignores the names with an `=` of their own.
      'viewedAt>': ?mindate,
      'viewedAt<': ?maxdate,
      'librarySectionID': ?librarySectionId,
      'metadataItemID': ?ratingKey,
      'sort': ?sort,
      ...excludeQuery(elements: excludeElements, fields: excludeFields),
    },
    containerOf('Metadata', PlexHistoryEntry.fromJson),
  );

  /// Forcibly stop a session. [sessionId] is the `Session.id` field
  /// (NOT the playback `session=` UUID).
  Future<void> terminate({
    required String sessionId,
    String reason = 'Stopped',
  }) async {
    await _http.request<void>(
      '/status/sessions/terminate',
      // It changes state on the server: never joined, and later GETs
      // do not join one sent before it.
      coalesce: false,
      queryParameters: {'sessionId': sessionId, 'reason': reason},
    );
  }

  /// A single history entry by its numeric history id.
  ///
  /// Wraps `GET /status/sessions/history/{historyId}`. [historyId] is the
  /// numeric history identifier (the `historyKey` field is its full key
  /// path); pass it as a [String] or [int] — Plex accepts the numeric id
  /// either way, mirroring how [deleteHistoryEntry] deals in keys. Returns
  /// the first `Metadata` entry, or `null` when the server has no such
  /// entry (404).
  Future<Map<String, Object?>?> historyItem({required Object historyId}) =>
      nullOnNotFound(() async {
        final res = await _http.request<Map<String, Object?>>(
          '/status/sessions/history/${seg(historyId)}',
        );
        return asObjectList(
          mediaContainer(res.data)['Metadata'],
          (m) => m,
        ).firstOrNull;
      });

  /// Delete a single history entry by its history `key`.
  Future<void> deleteHistoryEntry({required String historyKey}) async {
    await _http.request<void>(
      historyKey,
      method: 'DELETE',
      queryParameters: const {'identifier': _libraryIdentifier},
    );
  }
}
