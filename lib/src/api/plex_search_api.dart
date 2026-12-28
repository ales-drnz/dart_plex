// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_models.dart';
import '../plex_urls.dart';

/// Search endpoints.
///
/// {@category Search}
class PlexSearchApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.search].
  PlexSearchApi(this._http);

  /// Modern hub-based search (`/hubs/search`). Returns one [PlexHub] per
  /// result category — albums, artists, tracks, movies, …
  ///
  /// Scope the query to a single library by passing [sectionId]. The server
  /// answers from the second letter on: one letter finds nothing.
  Future<List<PlexHub>> hubs({
    required String query,
    String? sectionId,
    int limit = 10,
    bool includeCollections = true,
  }) => _http.requestJson(
    '/hubs/search',
    queryParameters: {
      'query': query,
      'limit': limit,
      'includeCollections': includeCollections ? 1 : 0,
      'sectionId': ?sectionId,
    },
    itemsOf('Hub', PlexHub.fromJson),
  );

  /// Search every library, best match first (`/library/search`): one list of
  /// items of every kind, each with how well it matches.
  ///
  /// [types] keeps some kinds of result: `movies`, `tv`, `music`, `people`,
  /// `otherVideos`. [limit] is how many of them to answer.
  Future<List<PlexSearchResult>> library({
    required String query,
    List<String> types = const [],
    int? limit,
  }) => _http.requestJson(
    '/library/search',
    queryParameters: {
      'query': query,
      if (types.isNotEmpty) 'searchTypes': types.join(','),
      'limit': ?limit,
    },
    entriesOf('SearchResult', PlexSearchResult.fromJson),
  );

  /// Legacy flat search (`/search?query=…`).
  Future<List<PlexMetadata>> flat({required String query, int limit = 30}) =>
      _http.requestJson(
        '/search',
        queryParameters: {'query': query, 'limit': limit},
        itemsOf('Metadata', PlexMetadata.fromJson),
      );

  /// Search one section for one kind of item
  /// (`/library/sections/{sectionId}/search?query=…&type=…`).
  ///
  /// [type] is required: PMS 1.43.2 answers 400 without it (verified).
  /// Unlike [hubs] the answer is a flat list of [type] only, so it suits
  /// a "tracks matching…" list.
  Future<List<PlexMetadata>> section({
    required String sectionId,
    required String query,
    required PlexMetadataType type,
    int? limit,
  }) async {
    return _http.requestJson(
      '/library/sections/${seg(sectionId)}/search',
      queryParameters: {'query': query, 'type': type.value, 'limit': ?limit},
      itemsOf('Metadata', PlexMetadata.fromJson),
    );
  }

  /// `GET /hubs/search/voice` — voice-search variant of [hubs].
  /// Same response shape as `hubs()`; the server treats the query
  /// as a free-form natural-language phrase rather than a token
  /// match.
  ///
  /// Because this endpoint uses a slow Levenshtein-distance heuristic,
  /// the server recommends scoping the search to a single media [type]
  /// (e.g. [PlexMetadataType.track]) whenever possible.
  Future<List<PlexHub>> voice({
    required String query,
    PlexMetadataType? type,
    int limit = 10,
  }) => _http.requestJson(
    '/hubs/search/voice',
    queryParameters: {'query': query, 'limit': limit, 'type': ?type?.value},
    itemsOf('Hub', PlexHub.fromJson),
  );
}
