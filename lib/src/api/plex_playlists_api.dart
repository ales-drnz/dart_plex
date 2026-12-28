// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
/// @docImport 'plex_collections_api.dart';
/// @docImport 'plex_library_api.dart';
/// @docImport 'plex_server_api.dart';
library;

import '../parsing/plex_parsing.dart';
import '../parsing/plex_query.dart';
import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import '../plex_filter.dart';
import '../plex_models.dart';
import '../plex_urls.dart';
import '../plex_vocabulary.dart';
import 'plex_lookup_helpers.dart';

/// Playlist endpoints — `/playlists` and `/playlists/{id}/items`.
///
/// {@category Playlists}
class PlexPlaylistsApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.playlists].
  PlexPlaylistsApi(this._http);

  /// List playlists (`/playlists`), one page of [size] at a time.
  ///
  /// It stops at 50 playlists unless [size] says otherwise, and the list
  /// does not tell whether there are more: [count] gives the total.
  ///
  /// [type] narrows to `'audio' | 'video' | 'photo'` playlists, [smart] to
  /// smart (`true`) or regular (`false`) ones. [filters] narrows on the
  /// server, like [PlexLibraryApi.allByType]: verified on PMS 1.43.2,
  /// `/playlists` takes the general filter syntax, so
  /// `[PlexFilter.titleContains('mix'), PlexFilter.rated()]` sends
  /// `?title=mix&userRating>>=0` and comes back already narrowed (title
  /// matching is a case-insensitive "contains"). There is no need to scan
  /// pages and filter on the client.
  ///
  /// [type] narrows to audio, video or photo playlists. [sort] takes the
  /// section sort syntax (`PlexSort.titleSort`, `PlexSort.addedAt.desc`,
  /// `PlexSort.lastViewedAt.desc`).
  ///
  /// With [flat] the playlists inside playlist folders are listed too, and
  /// the folders are not.
  Future<List<PlexMetadata>> list({
    PlexMediaType? type,
    bool? smart,
    PlexSort? sort,
    List<PlexFilter> filters = const [],
    int start = 0,
    int size = 50,
    bool flat = false,
  }) => _http.requestJson(
    '/playlists',
    queryParameters: _query(
      type: type,
      smart: smart,
      sort: sort,
      filters: filters,
      start: start,
      size: size,
      flat: flat,
    ),
    itemsOf('Metadata', PlexMetadata.fromJson),
  );

  /// One playlist (`/playlists/{id}`), without its items, or `null` when the
  /// server has none with that id (404).
  Future<PlexMetadata?> get({required String playlistId}) async =>
      _http.requestJsonOrNull(
        '/playlists/${seg(playlistId)}',
        firstOf('Metadata', PlexMetadata.fromJson),
      );

  /// Count playlists matching the same narrowing as [list], without
  /// transferring them.
  Future<int> count({
    PlexMediaType? type,
    bool? smart,
    List<PlexFilter> filters = const [],
    bool flat = false,
  }) async {
    final page = await _http.requestJson(
      '/playlists',
      queryParameters: _query(
        type: type,
        smart: smart,
        filters: filters,
        flat: flat,
        start: 0,
        size: 0,
      ),
      containerOf('Metadata', PlexMetadata.fromJson),
    );
    return page.totalSize;
  }

  Map<String, Object?> _query({
    required PlexMediaType? type,
    required bool? smart,
    PlexSort? sort,
    required List<PlexFilter> filters,
    required int start,
    required int size,
    bool flat = false,
  }) {
    final qp = <String, Object?>{
      ...containerPage(start: start, size: size),
      'playlistType': ?type,
      if (smart != null) 'smart': smart ? 1 : 0,
      'sort': ?sort,
      if (flat) 'type': PlexMetadataType.playlist.value,
    };
    applyFilters(qp, filters);
    return qp;
  }

  /// Items inside a playlist (`/playlists/{id}/items`).
  ///
  /// Without [size] the whole playlist comes back, which for a long one is
  /// hundreds of KB. Pass it (and [start], default 0) to read a page — for
  /// example the first few rows, when all you need is some cover art. Each
  /// entry carries its [PlexMetadata.playlistItemId].
  ///
  /// [excludeElements] and [excludeFields] leave child elements (`Media`,
  /// `Genre`) and attributes (`summary`) out of the answer, for a lighter
  /// page. An item without `Media` has no parts, streams or file details,
  /// so no stream URL can be built from it.
  ///
  /// [type] keeps only the items of that kind, in a playlist that mixes
  /// films and episodes.
  Future<List<PlexMetadata>> items({
    required String playlistId,
    PlexMetadataType? type,
    int? start,
    int? size,
    List<String> excludeElements = const [],
    List<String> excludeFields = const [],
  }) async => _http.requestJson(
    '/playlists/${seg(playlistId)}/items',
    queryParameters: {
      ...containerPage(start: start, size: size),
      'type': ?type?.value,
      ...excludeQuery(elements: excludeElements, fields: excludeFields),
    },
    itemsOf('Metadata', PlexMetadata.fromJson),
  );

  /// Create a new playlist.
  ///
  /// [type] is [PlexMediaType.audio], `video` or `photo`. [machineIdentifier] is the
  /// server's identifier — you can get it from [PlexServerApi.identity].
  ///
  /// The playlist starts with the items of [itemRatingKeys], in that order,
  /// or empty without any. A long list travels in groups, as in [addItems]:
  /// the first one creates the playlist. When a later one fails the call
  /// throws, and the playlist stays on the server with the groups before it.
  Future<PlexMetadata> create({
    required String title,
    required PlexMediaType type,
    required String machineIdentifier,
    List<String> itemRatingKeys = const [],
  }) async {
    final groups = _keyGroups(itemRatingKeys);
    final check = _http.sameSession();
    var playlist = await _create({
      'type': type,
      'title': title,
      'smart': 0,
      // Empty, not left out: PMS answers 400 to a playlist without it.
      'uri': groups.isEmpty ? '' : _itemsUri(machineIdentifier, groups.first),
    });
    for (final keys in groups.skip(1)) {
      check();
      // The answer has the playlist as it is now, with its new count.
      playlist =
          await _addGroup(playlist.ratingKey, machineIdentifier, keys) ??
          playlist;
    }
    return playlist;
  }

  Future<PlexMetadata> _create(Map<String, Object?> query) async {
    final created = await _http.requestJson(
      '/playlists',
      method: 'POST',
      queryParameters: query,
      itemsOf('Metadata', PlexMetadata.fromJson),
    );
    if (created.isEmpty) {
      throw const PlexException(
        'Plex returned no playlist after create',
        type: PlexErrorType.parse,
      );
    }
    return created.first;
  }

  /// Create a smart playlist, which the server fills from a search and keeps
  /// up to date. [uri] is the search: write it with [searchUri].
  ///
  /// ```dart
  /// final mix = await plex.playlists.createSmart(
  ///   title: 'Jazz not heard yet',
  ///   type: PlexMediaType.audio,
  ///   uri: PlexPlaylistsApi.searchUri(
  ///     machineIdentifier: machineIdentifier,
  ///     sectionId: sectionId,
  ///     type: PlexMetadataType.track,
  ///     filters: [PlexFilter.of(jazz), PlexFilter.unplayed()],
  ///     sort: PlexSort.random,
  ///     limit: 100,
  ///   ),
  /// );
  /// ```
  Future<PlexMetadata> createSmart({
    required String title,
    required PlexMediaType type,
    required String uri,
  }) => _create({'type': type, 'title': title, 'smart': 1, 'uri': uri});

  /// Give a smart playlist another search, from [searchUri].
  Future<void> updateSmart({
    required String playlistId,
    required String uri,
  }) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items',
      method: 'PUT',
      queryParameters: {'uri': uri},
    );
  }

  /// The search of a smart playlist or collection, for [createSmart],
  /// [updateSmart] and [PlexCollectionsApi.create]: the items of [type] in a
  /// section, with [filters] and [sort] as in [PlexLibraryApi.allByType],
  /// [limit] of them at most.
  static String searchUri({
    required String machineIdentifier,
    required String sectionId,
    required PlexMetadataType type,
    List<PlexFilter> filters = const [],
    PlexSort? sort,
    int? limit,
  }) {
    final qp = <String, Object?>{
      'type': type.value,
      'sort': ?sort,
      'limit': ?limit,
    };
    applyFilters(qp, filters);
    final query = [
      for (final MapEntry(:key, :value) in qp.entries)
        for (final v in value is List<Object?> ? value : [value])
          '${Uri.encodeQueryComponent(key)}=${Uri.encodeComponent('$v')}',
    ].join('&');
    return 'server://$machineIdentifier/com.plexapp.plugins.library'
        '/library/sections/${seg(sectionId)}/all?$query';
  }

  /// Save a play queue as a playlist: the items of [playQueueId], in order.
  Future<PlexMetadata> createFromPlayQueue({
    required String title,
    required PlexMediaType type,
    required int playQueueId,
  }) => _create({
    'type': type,
    'title': title,
    'smart': 0,
    'playQueueID': playQueueId,
  });

  /// Append the items of a play queue to a playlist. As in [addItems], one
  /// that is already there is left out.
  Future<void> addPlayQueue({
    required String playlistId,
    required int playQueueId,
  }) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items',
      method: 'PUT',
      queryParameters: {'playQueueID': playQueueId},
    );
  }

  /// Append items to an existing playlist, in the order of
  /// [itemRatingKeys].
  ///
  /// The server keeps an item once: one that is already in the playlist is
  /// left out, without an error (verified on PMS 1.43.2 and 1.43.6).
  ///
  /// The keys travel in groups of 2,000 at most, one request after the
  /// other. When a group fails, the groups before it are already in the
  /// playlist. When the user or the server changes between two of them the
  /// call stops with an error of type [PlexErrorType.state].
  Future<void> addItems({
    required String playlistId,
    required String machineIdentifier,
    required List<String> itemRatingKeys,
  }) async {
    final check = _http.sameSession();
    for (final keys in _keyGroups(itemRatingKeys)) {
      check();
      await _addGroup(playlistId, machineIdentifier, keys);
    }
  }

  /// Appends one group of keys; the playlist as the server answers it.
  Future<PlexMetadata?> _addGroup(
    String playlistId,
    String machineIdentifier,
    String keys,
  ) async {
    final res = await _http.request<Object?>(
      '/playlists/${seg(playlistId)}/items',
      method: 'PUT',
      queryParameters: {'uri': _itemsUri(machineIdentifier, keys)},
    );
    return firstOf('Metadata', PlexMetadata.fromJson)(res.data);
  }

  static String _itemsUri(String machineIdentifier, String keys) =>
      'server://$machineIdentifier/com.plexapp.plugins.library'
      '/library/metadata/$keys';

  /// [keys] joined by commas, in groups that fit in one address: PMS 1.43.6
  /// answers 400 to one of 32,768 characters or more. The rest of that is
  /// for the title and the path.
  static List<String> _keyGroups(List<String> keys) {
    const mostKeys = 2000;
    const mostCharacters = 24000;
    final groups = <String>[];
    var group = <String>[];
    var characters = 0;
    for (final key in keys) {
      // The comma is sent as `%2C`.
      final length = Uri.encodeQueryComponent(key).length + 3;
      if (group.length == mostKeys ||
          group.isNotEmpty && characters + length > mostCharacters) {
        groups.add(group.join(','));
        group = [];
        characters = 0;
      }
      group.add(key);
      characters += length;
    }
    if (group.isNotEmpty) groups.add(group.join(','));
    return groups;
  }

  /// Remove one entry by its [PlexMetadata.playlistItemId], which
  /// [items] reads — not by the track's ratingKey.
  Future<void> removeItem({
    required String playlistId,
    required String playlistItemId,
  }) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items/${seg(playlistItemId)}',
      method: 'DELETE',
    );
  }

  /// Take every item out of a playlist. The playlist stays.
  Future<void> clear({required String playlistId}) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items',
      method: 'DELETE',
    );
  }

  /// Delete a playlist.
  Future<void> delete({required String playlistId}) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}',
      method: 'DELETE',
    );
  }

  /// Rename a playlist.
  Future<void> rename({
    required String playlistId,
    required String title,
  }) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}',
      method: 'PUT',
      queryParameters: {'title': title},
    );
  }

  /// `PUT /playlists/{playlistId}/items/{playlistItemId}/move` —
  /// reorder one entry. Both ids are [PlexMetadata.playlistItemId]s. Omit
  /// [afterPlaylistItemId] (leave it null) to move the entry to the very
  /// start.
  Future<void> moveItem({
    required String playlistId,
    required String playlistItemId,
    String? afterPlaylistItemId,
  }) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items/${seg(playlistItemId)}/move',
      method: 'PUT',
      queryParameters: {'after': ?afterPlaylistItemId},
    );
  }

  /// `GET /playlists/{playlistId}/generators` — the generators feeding a
  /// smart playlist; [PlexPlayQueueGenerator.id] is what [generatorItems]
  /// takes.
  Future<List<PlexPlayQueueGenerator>> generators({
    required String playlistId,
  }) async => _http.requestJson(
    '/playlists/${seg(playlistId)}/generators',
    itemsOf('PlayQueueGenerator', PlexPlayQueueGenerator.fromJson),
  );

  /// `GET /playlists/{playlistId}/items/{generatorId}` — one generator, or
  /// `null` when there is none (404). Only the playlist of optimised versions
  /// has generators to read this way.
  Future<PlexPlayQueueGenerator?> generator({
    required String playlistId,
    required int generatorId,
  }) async => _http.requestJsonOrNull(
    '/playlists/${seg(playlistId)}/items/$generatorId',
    firstOf('Item', PlexPlayQueueGenerator.fromJson),
  );

  /// `PUT /playlists/{playlistId}/items/{generatorId}` — change a generator
  /// of the playlist of optimised versions. [item] holds what to change, such
  /// as `{'title': 'For the phone', 'target': 'mobile'}`; a map inside it
  /// (`Location`, `Policy`) goes along.
  Future<void> updateGenerator({
    required String playlistId,
    required int generatorId,
    required Map<String, Object?> item,
  }) async {
    Map<String, Object?> flat(String at, Map<String, Object?> map) => {
      for (final MapEntry(:key, :value) in map.entries)
        if (value is Map<String, Object?>)
          ...flat('$at[$key]', value)
        else
          '$at[$key]': value,
    };
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items/$generatorId',
      method: 'PUT',
      queryParameters: flat('Item', item),
    );
  }

  /// `GET /playlists/{playlistId}/items/{generatorId}/items` — items
  /// produced by one generator inside a smart playlist.
  Future<List<PlexMetadata>> generatorItems({
    required String playlistId,
    required int generatorId,
  }) async => _http.requestJson(
    '/playlists/${seg(playlistId)}/items/$generatorId/items',
    itemsOf('Metadata', PlexMetadata.fromJson),
  );

  /// `PUT /playlists/{playlistId}/items/{generatorId}/{metadataId}/{action}`
  /// — re-run a generator with an action (`reprocess`, `disable`, or
  /// `enable`).
  Future<void> reprocessGenerator({
    required String playlistId,
    required int generatorId,
    required String metadataId,
    required String action,
  }) async {
    await _http.request<void>(
      '/playlists/${seg(playlistId)}/items/$generatorId/${seg(metadataId)}/${seg(action)}',
      method: 'PUT',
    );
  }

  /// `POST /playlists/upload` — import m3u playlists from a server-side path.
  ///
  /// [path] is the absolute path on the server to either a directory of
  /// m3u files (each file becomes a separate playlist) or a single
  /// playlist file. A path that does not exist gives no error (PMS 1.43.6).
  ///
  /// [sectionId] is the library the tracks are in. Always pass it: without
  /// it PMS 1.43.2 and 1.43.6 refuse the call with 400.
  ///
  /// With [force], the default, importing the same path again replaces the
  /// playlist made from it. Pass `false` to add another one, with the same
  /// title on PMS 1.43.6.
  ///
  /// Returns the playlists the server names in its answer. PMS 1.43.6
  /// names none, so the list is empty: read them with [list].
  Future<List<PlexMetadata>> upload({
    required String path,
    bool force = true,
    String? sectionId,
  }) => _http.requestJson(
    '/playlists/upload',
    method: 'POST',
    queryParameters: {
      'path': path,
      'force': force ? 1 : 0,
      'sectionID': ?sectionId,
    },
    entriesOf('Metadata', PlexMetadata.fromJson),
  );
}
