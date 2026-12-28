// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
/// @docImport 'plex_play_queues_api.dart';
/// @docImport 'plex_streaming_api.dart';
library;

import '../parsing/plex_json.dart';
import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import '../plex_models.dart';
import '../plex_transcode_options.dart';
import '../plex_urls.dart';
import 'plex_lookup_helpers.dart';

/// `/downloadQueue/*` — legacy mobile-sync download queue.
///
/// Wraps the `Download Queue` OpenAPI tag (9 operations). Plex's
/// mobile apps historically used this surface to maintain an
/// offline copy of media on the device. New clients should prefer
/// the [PlexStreamingApi] / [PlexPlayQueuesApi] flow; this sub-API
/// exists so older mobile workflows can still be driven from Dart.
///
/// {@category Events and downloads}
class PlexDownloadQueueApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.downloadQueue].
  PlexDownloadQueueApi(this._http);

  /// `POST /downloadQueue` — this client's download queue, created when
  /// it has none (one per client and user; verified on PMS 1.43.2).
  ///
  /// Throws a [PlexException] of type [PlexErrorType.parse] when the
  /// answer holds no queue.
  Future<PlexDownloadQueue> create() =>
      _http.requestJson('/downloadQueue', _created, method: 'POST');

  static PlexDownloadQueue _created(Object? json) {
    final queue = firstOf('DownloadQueue', PlexDownloadQueue.fromJson)(json);
    if (queue != null) return queue;
    throw const PlexException(
      'The answer holds no DownloadQueue',
      type: PlexErrorType.parse,
    );
  }

  /// `GET /downloadQueue/{queueId}` — a queue's status, or `null` when the
  /// server has no such queue (404).
  Future<PlexDownloadQueue?> get({required int queueId}) =>
      _http.requestJsonOrNull(
        '/downloadQueue/$queueId',
        firstOf('DownloadQueue', PlexDownloadQueue.fromJson),
      );

  /// `POST /downloadQueue/{queueId}/add?keys={ratingKeysJoinedByComma}` —
  /// queue items for offline sync. [keys] are paths such as
  /// `/library/metadata/123`.
  ///
  /// [options] says how to convert them, for example to a size that fits the
  /// device. [mediaIndex] and [partIndex] choose the version and the file of
  /// an item that has more than one.
  ///
  /// The server also needs to know what the device plays: without a profile
  /// every item ends in the `error` status. Set
  /// `PlexCredentials.clientProfileExtra` to one such as
  /// `add-transcode-target(type=videoProfile&context=static&protocol=http&container=mp4&videoCodec=h264&audioCodec=aac)`.
  /// The server adds it to the profile of `PlexCredentials.platform`, which it
  /// has for `iOS`, `Android` and `Windows` but not for `macOS`, `Linux` or
  /// `Web` (PMS 1.43.2): there, send `Generic` as [clientProfileName].
  Future<void> add({
    required int queueId,
    required List<String> keys,
    int? mediaIndex,
    int? partIndex,
    String? clientProfileName,
    PlexTranscodeOptions options = const PlexTranscodeOptions(),
  }) async {
    await _http.request<void>(
      '/downloadQueue/$queueId/add',
      method: 'POST',
      queryParameters: {
        'keys': keys.join(','),
        'mediaIndex': ?mediaIndex,
        'partIndex': ?partIndex,
        ...options.query,
        'X-Plex-Client-Profile-Name': ?clientProfileName,
      },
    );
  }

  /// `GET /downloadQueue/{queueId}/items` — every item in the queue, with
  /// its status and decision.
  Future<List<PlexDownloadQueueItem>> items({required int queueId}) =>
      _http.requestJson(
        '/downloadQueue/$queueId/items',
        entriesOf('DownloadQueueItem', PlexDownloadQueueItem.fromJson),
      );

  /// `GET /downloadQueue/{queueId}/items/{itemId}` — one queued item, or
  /// `null` when the server has no such queue or item (404).
  Future<PlexDownloadQueueItem?> item({
    required int queueId,
    required int itemId,
  }) => _http.requestJsonOrNull(
    '/downloadQueue/$queueId/items/$itemId',
    firstOf('DownloadQueueItem', PlexDownloadQueueItem.fromJson),
  );

  /// `DELETE /downloadQueue/{queueId}/items/{itemId}` — remove an
  /// item from the queue.
  Future<void> remove({required int queueId, required int itemId}) async {
    await _http.request<void>(
      '/downloadQueue/$queueId/items/$itemId',
      method: 'DELETE',
    );
  }

  /// `POST /downloadQueue/{queueId}/items/{itemId}/restart` —
  /// re-run the decision step (re-evaluate which version of the
  /// item to grab).
  Future<void> restart({required int queueId, required int itemId}) async {
    await _http.request<void>(
      '/downloadQueue/$queueId/items/$itemId/restart',
      method: 'POST',
    );
  }

  /// `GET /downloadQueue/{queueId}/item/{itemId}/decision` — the
  /// decision for a queued item (which media source, what transcode
  /// profile); [PlexTranscodeDecision.raw] holds the item's metadata.
  Future<PlexTranscodeDecision> itemDecision({
    required int queueId,
    required int itemId,
  }) => _http.requestJson(
    '/downloadQueue/$queueId/item/$itemId/decision',
    _decision,
  );

  static PlexTranscodeDecision _decision(Object? json) =>
      PlexTranscodeDecision.fromJson(mediaContainer(json));

  /// `GET /downloadQueue/{queueId}/item/{itemId}/media` — the URL of the
  /// item's file, once it is `available`: the media itself, not JSON, so
  /// it is a URL to hand to `downloadToFile` or [PlexClient.requestStream].
  ///
  /// The URL carries the token, when there is one: do not log it. Throws
  /// a [PlexException] of type [PlexErrorType.state] before
  /// [PlexClient.connect].
  String itemMediaUrl({required int queueId, required int itemId}) =>
      _http.signedUrl('/downloadQueue/$queueId/item/$itemId/media');
}
