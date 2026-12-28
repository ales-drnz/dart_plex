// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_models.dart';
import '../plex_urls.dart';
import 'plex_lookup_helpers.dart';

/// `/media/providers` — third-party media providers (TIDAL, internal
/// channels, external streaming sources).
///
/// Wraps the `Provider` OpenAPI tag (4 operations).
///
/// {@category Server}
class PlexProvidersApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.providers].
  PlexProvidersApi(this._http);

  /// `GET /media/providers` — every registered provider, with what it
  /// offers (verified on PMS 1.43.2: the library, with its features).
  Future<List<PlexMediaProvider>> list() => _http.requestJson(
    '/media/providers',
    entriesOf('MediaProvider', PlexMediaProvider.fromJson, altKey: 'Provider'),
  );

  /// `POST /media/providers?url={url}` — add a new provider; returns the
  /// providers the answer lists.
  Future<List<PlexMediaProvider>> add({required String url}) =>
      _http.requestJson(
        '/media/providers',
        entriesOf(
          'MediaProvider',
          PlexMediaProvider.fromJson,
          altKey: 'Provider',
        ),
        method: 'POST',
        queryParameters: {'url': url},
      );

  /// `POST /media/providers/refresh` — re-poll every provider to
  /// pick up new content.
  Future<void> refresh() async {
    await _http.request<void>('/media/providers/refresh', method: 'POST');
  }

  /// `DELETE /media/providers/{provider}` — drop a provider.
  Future<void> delete({required String provider}) async {
    await _http.request<void>(
      '/media/providers/${seg(provider)}',
      method: 'DELETE',
    );
  }

  // ---------------------------------------------------------------------------
  // Metadata providers
  // ---------------------------------------------------------------------------

  static List<PlexMetadataProvider> _providers(Object? json) =>
      entriesOf('MetadataAgentProvider', PlexMetadataProvider.fromJson)(json);

  static List<PlexMetadataProviderGroup> _groups(Object? json) => entriesOf(
    'MetadataAgentProviderGroup',
    PlexMetadataProviderGroup.fromJson,
  )(json);

  /// `GET /media/providers/metadata` — where the server can take metadata
  /// from. [types] keeps the providers that know one of those kinds of item.
  Future<List<PlexMetadataProvider>> metadataProviders({
    List<PlexMetadataType> types = const [],
  }) => _http.requestJson(
    '/media/providers/metadata',
    _providers,
    queryParameters: {
      if (types.isNotEmpty)
        'metadataTypes': types.map((t) => t.value).join(','),
    },
  );

  /// `GET /media/providers/metadata/{id}` — one of [metadataProviders], or
  /// `null` when there is none (404).
  Future<PlexMetadataProvider?> metadataProvider({required int id}) =>
      _http.requestJsonOrNull(
        '/media/providers/metadata/$id',
        firstOf('MetadataAgentProvider', PlexMetadataProvider.fromJson),
      );

  /// `POST /media/providers/metadata` — add a provider that answers at [uri].
  /// The server asks it who it is first, and answers 400 when it cannot.
  Future<List<PlexMetadataProvider>> addMetadataProvider({
    required String uri,
  }) => _http.requestJson(
    '/media/providers/metadata',
    _providers,
    method: 'POST',
    queryParameters: {'uri': uri},
  );

  /// `PUT /media/providers/metadata/{id}` — give a provider another address.
  Future<List<PlexMetadataProvider>> updateMetadataProvider({
    required int id,
    required String uri,
  }) => _http.requestJson(
    '/media/providers/metadata/$id',
    _providers,
    method: 'PUT',
    queryParameters: {'uri': uri},
  );

  /// `DELETE /media/providers/metadata/{id}` — remove a provider.
  Future<void> deleteMetadataProvider({required int id}) async {
    await _http.request<void>(
      '/media/providers/metadata/$id',
      method: 'DELETE',
    );
  }

  /// `GET /media/providers/metadata/group` — the groups of providers that a
  /// library can use.
  Future<List<PlexMetadataProviderGroup>> metadataGroups() =>
      _http.requestJson('/media/providers/metadata/group', _groups);

  /// `GET /media/providers/metadata/group/{groupId}` — one of
  /// [metadataGroups], or `null` when there is none (404).
  Future<PlexMetadataProviderGroup?> metadataGroup({required int groupId}) =>
      _http.requestJsonOrNull(
        '/media/providers/metadata/group/$groupId',
        firstOf(
          'MetadataAgentProviderGroup',
          PlexMetadataProviderGroup.fromJson,
        ),
      );

  /// `POST /media/providers/metadata/group` — make a group led by the
  /// provider whose [PlexMetadataProvider.identifier] is [primaryIdentifier].
  /// Add others with [setMetadataGroupItem].
  Future<List<PlexMetadataProviderGroup>> createMetadataGroup({
    required String title,
    required String primaryIdentifier,
  }) => _http.requestJson(
    '/media/providers/metadata/group',
    _groups,
    method: 'POST',
    queryParameters: {'title': title, 'primaryIdentifier': primaryIdentifier},
  );

  /// `PUT /media/providers/metadata/group/{groupId}` — rename a group.
  Future<void> renameMetadataGroup({
    required int groupId,
    required String title,
  }) async {
    await _http.request<void>(
      '/media/providers/metadata/group/$groupId',
      method: 'PUT',
      queryParameters: {'title': title},
    );
  }

  /// `DELETE /media/providers/metadata/group/{groupId}` — remove a group.
  Future<void> deleteMetadataGroup({required int groupId}) async {
    await _http.request<void>(
      '/media/providers/metadata/group/$groupId',
      method: 'DELETE',
    );
  }

  /// `PUT /media/providers/metadata/group/{groupId}/items/{providerId}` — add
  /// a provider to a group, or move it when it is there.
  ///
  /// [after] is the [PlexMetadataProviderGroupItem.id] to put it after, or
  /// `-1` for the first place. It counts only for one already in the group.
  /// The server answers 400 to one that does not go with the first of the
  /// group, such as another `primary` one ([PlexMetadataProvider.agentType]).
  Future<List<PlexMetadataProviderGroupItem>> setMetadataGroupItem({
    required int groupId,
    required int providerId,
    int? after,
  }) => _http.requestJson(
    '/media/providers/metadata/group/$groupId/items/$providerId',
    entriesOf(
      'MetadataAgentProviderGroupItem',
      PlexMetadataProviderGroupItem.fromJson,
    ),
    method: 'PUT',
    queryParameters: {'after': ?after},
  );

  /// `DELETE /media/providers/metadata/group/{groupId}/items/{providerId}` —
  /// take a provider out of a group.
  Future<void> removeMetadataGroupItem({
    required int groupId,
    required int providerId,
  }) async {
    await _http.request<void>(
      '/media/providers/metadata/group/$groupId/items/$providerId',
      method: 'DELETE',
    );
  }
}
