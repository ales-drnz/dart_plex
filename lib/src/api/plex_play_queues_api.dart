// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
/// @docImport '../plex_exception.dart';
/// @docImport 'plex_server_api.dart';
library;

import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_models.dart';
import '../plex_vocabulary.dart';
import 'plex_lookup_helpers.dart';

/// `/playQueues/*` — Plex's canonical playback queue model.
///
/// A play queue is what survives across clients in a Plex session: it
/// holds the currently-playing item, what's next, and any shuffled
/// order. Casting from your phone to a TV reuses the same queue; the
/// queue ID also drives Plex's "Resume" behaviour across devices.
///
/// You don't strictly need queues for local-only playback (just use
/// `library` + `streaming`), but if you want cast-friendly state,
/// "Up Next" persistence, or party-mode add-to-queue from another
/// device, this is the API.
///
/// {@category Playback and play queues}
class PlexPlayQueuesApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.playQueues].
  PlexPlayQueuesApi(this._http);

  /// `POST /playQueues` — create a new queue from a single item, an
  /// album, an artist (with `allLeaves` semantics), or an arbitrary
  /// list of rating keys.
  ///
  /// [type] is [PlexMediaType.audio], `video` or `photo`.
  ///
  /// [uri] is the Plex queue URI to seed from. Build it from a list of
  /// rating keys with [seedFromItems], or pass `'server://{machineId}'
  /// '/com.plexapp.plugins.library/library/metadata/{id}'` to start
  /// from one item.
  ///
  /// [key] is the key of the first item to play (defaults server-side to
  /// the first item in the queue). Set it when seeding from an album or
  /// artist: per Plex, an album-seeded queue can only be shuffled if a
  /// `key` is supplied.
  ///
  /// [continuous] defaults to `true` here (Plex's API default is
  /// 0/false); we opt into auto-fill (e.g. continuing from an episode)
  /// because that is the common client expectation. Pass `false` for a
  /// fixed-length queue.
  ///
  /// Pass [playlistId] and no [uri] to play a playlist, and exactly one of
  /// the two: anything else throws an [ArgumentError].
  ///
  /// [extrasPrefixCount] puts that many trailers before a film, and the
  /// pre-roll of the server too, even with `0`; without it there is neither.
  /// [onDeck] starts a show or season at the episode to watch next. For
  /// photos, `recursive: false` leaves out the ones in the folders below.
  ///
  /// Returns a [PlexPlayQueue] carrying the server-assigned queue id
  /// (needed by every subsequent call: [get], [addItems],
  /// [removeItem], …) plus the queue's initial contents.
  Future<PlexPlayQueue> create({
    required PlexMediaType type,
    String? uri,
    String? playlistId,
    String? key,
    bool shuffle = false,
    bool repeat = false,
    bool continuous = true,
    bool includeChapters = false,
    int? playQueueItemId,
    int? extrasPrefixCount,
    bool onDeck = false,
    bool recursive = true,
  }) async {
    if ((uri == null) == (playlistId == null)) {
      throw ArgumentError('Pass exactly one of uri or playlistId.');
    }
    final res = await _http.request<Map<String, Object?>>(
      '/playQueues',
      method: 'POST',
      queryParameters: {
        'type': type,
        'uri': ?uri,
        'playlistID': ?playlistId,
        'shuffle': shuffle ? 1 : 0,
        'repeat': repeat ? 1 : 0,
        'continuous': continuous ? 1 : 0,
        // Not in the community document; sent as 0.1 did. Not verified on a
        // server: a music queue has no chapters.
        'includeChapters': includeChapters ? 1 : 0,
        'key': ?key,
        // Not in the community document; sent as 0.1 did (not verified).
        'playQueueItemID': ?playQueueItemId,
        'extrasPrefixCount': ?extrasPrefixCount,
        if (onDeck) 'onDeck': 1,
        if (!recursive) 'recursive': 0,
      },
    );
    return PlexPlayQueue.fromJson(res.data ?? const {});
  }

  /// `GET /playQueues/{id}` — the queue as it is now: its items, which
  /// one is selected, how many there are in all, whether it is shuffled
  /// and its version. `null` when the server has no such queue (404).
  ///
  /// A long queue comes in part: compare the number of items with
  /// [PlexPlayQueue.totalCount]. The server answers the items around
  /// [center], a play queue item id ([PlexMetadata.playQueueItemId]), or
  /// around the selected item without it. [window] is how many on each
  /// side; without it PMS 1.43.6 sends about 20.
  ///
  /// To read on, ask again with the id of the last item you have as
  /// [center], and drop the items you already have. PMS 1.43.6 cuts a
  /// window of several hundred short, so go in steps of 100:
  ///
  /// ```dart
  /// final next = await plex.playQueues.get(
  ///   playQueueId: queue.id,
  ///   center: queue.items.last.playQueueItemId,
  ///   window: 100,
  /// );
  /// ```
  ///
  /// Instead of dropping them, pass `includeBefore: false`: the answer then
  /// has only what comes after [center]. `includeAfter: false` gives only
  /// what comes before. Neither has [center] itself.
  ///
  /// [takeOver] makes the queue this client's own, or that of the client
  /// whose identifier is [owner]: to go on playing here what another device
  /// was playing.
  Future<PlexPlayQueue?> get({
    required int playQueueId,
    bool includeChapters = false,
    int? center,
    int? window,
    bool includeBefore = true,
    bool includeAfter = true,
    bool takeOver = false,
    String? owner,
  }) => _http.requestJsonOrNull(
    '/playQueues/$playQueueId',
    // Taking a queue over changes the server: never joined.
    coalesce: !takeOver,
    queryParameters: {
      'includeChapters': includeChapters ? 1 : 0,
      'center': ?center,
      'window': ?window,
      if (!includeBefore) 'includeBefore': 0,
      if (!includeAfter) 'includeAfter': 0,
      if (takeOver) 'own': 1,
      'owner': ?owner,
    },
    (json) =>
        PlexPlayQueue.fromJson(json is Map<String, Object?> ? json : const {}),
  );

  /// The items of [get] alone, from the same `GET /playQueues/{id}`: of a
  /// long queue, the part around [center] or the selected item. A
  /// queue the server does not have throws a `notFound` [PlexException].
  Future<List<PlexMetadata>> items({
    required int playQueueId,
    bool includeChapters = false,
    int? center,
    int? window,
    bool includeBefore = true,
    bool includeAfter = true,
    bool takeOver = false,
    String? owner,
  }) => _http.requestJson(
    '/playQueues/$playQueueId',
    // Taking a queue over changes the server: never joined.
    coalesce: !takeOver,
    queryParameters: {
      'includeChapters': includeChapters ? 1 : 0,
      'center': ?center,
      'window': ?window,
      if (!includeBefore) 'includeBefore': 0,
      if (!includeAfter) 'includeAfter': 0,
      if (takeOver) 'own': 1,
      'owner': ?owner,
    },
    itemsOf('Metadata', PlexMetadata.fromJson),
  );

  /// `PUT /playQueues/{id}?uri=...` (or `?playlistID=...`) — append
  /// items to the queue. Pass [playNext] = true to splice the items
  /// right after the currently-playing entry instead of at the end.
  ///
  /// Provide exactly one of [uri] or [playlistId]. They are mutually
  /// exclusive per the upstream spec: anything else throws an
  /// [ArgumentError].
  Future<void> addItems({
    required int playQueueId,
    String? uri,
    String? playlistId,
    bool playNext = false,
  }) async {
    if ((uri == null) == (playlistId == null)) {
      throw ArgumentError('Pass exactly one of uri or playlistId.');
    }
    await _http.request<void>(
      '/playQueues/$playQueueId',
      method: 'PUT',
      queryParameters: {
        'uri': ?uri,
        'playlistID': ?playlistId,
        if (playNext) 'next': 1,
      },
    );
  }

  /// `PUT /playQueues/{id}/items/{playQueueItemId}/move?after={otherId}`
  /// — reorder the queue. [afterPlaylistItemId] is, despite its name, a
  /// play queue item id (the `playQueueItemID` of an entry of [items]):
  /// the entry to move [playQueueItemId] after. Omit it (leave null) to
  /// move the item to the very start.
  Future<void> moveItem({
    required int playQueueId,
    required int playQueueItemId,
    int? afterPlaylistItemId,
  }) async {
    await _http.request<void>(
      '/playQueues/$playQueueId/items/$playQueueItemId/move',
      method: 'PUT',
      queryParameters: {'after': ?afterPlaylistItemId},
    );
  }

  /// `DELETE /playQueues/{id}/items/{playQueueItemId}` — remove one
  /// entry from the queue.
  Future<void> removeItem({
    required int playQueueId,
    required int playQueueItemId,
  }) async {
    await _http.request<void>(
      '/playQueues/$playQueueId/items/$playQueueItemId',
      method: 'DELETE',
    );
  }

  /// `PUT /playQueues/{id}/shuffle` — randomize the queue order.
  Future<void> shuffle({required int playQueueId}) async {
    await _http.request<void>(
      '/playQueues/$playQueueId/shuffle',
      method: 'PUT',
    );
  }

  /// `PUT /playQueues/{id}/unshuffle` — restore the original order.
  Future<void> unshuffle({required int playQueueId}) async {
    await _http.request<void>(
      '/playQueues/$playQueueId/unshuffle',
      method: 'PUT',
    );
  }

  /// `DELETE /playQueues/{id}/items` — clear every item from the
  /// queue. The queue itself stays alive (its id remains valid),
  /// only the contents are removed.
  Future<void> clear({required int playQueueId}) async {
    await _http.request<void>(
      '/playQueues/$playQueueId/items',
      method: 'DELETE',
    );
  }

  /// `PUT /playQueues/{id}/reset` — rewind the queue so the first
  /// item is the current item again. Does not change the queue
  /// contents.
  Future<void> reset({required int playQueueId}) async {
    await _http.request<void>('/playQueues/$playQueueId/reset', method: 'PUT');
  }

  /// Build a "seed from a list of items" URI suitable for [create] and
  /// [addItems]. The server identifier comes from
  /// [PlexServerApi.identity] (`machineIdentifier`).
  static String seedFromItems({
    required String machineIdentifier,
    required List<String> ratingKeys,
  }) =>
      'server://$machineIdentifier/com.plexapp.plugins.library'
      '/library/metadata/${ratingKeys.join(',')}';
}
