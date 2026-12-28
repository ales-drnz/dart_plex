// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

part of 'plex_library_api.dart';

/// Creating, editing, scanning and deleting library sections, and the
/// housekeeping of the whole library. Mixed into [PlexLibraryApi].
mixin _PlexSectionAdmin {
  PlexConnection get _http;

  // -------------------------------------------------------------------------
  // Section management
  // -------------------------------------------------------------------------

  /// `PUT /library/sections/{sectionId}` — edit a section.
  ///
  /// Pass [prefs] using bare preference names (e.g.
  /// `{'enableCinemaTrailers': 0}`); they are auto-wrapped into the
  /// `prefs[<name>]=<value>` form the server requires.
  Future<void> editSection({
    required String sectionId,
    String? name,
    String? scanner,
    String? agent,
    String? metadataAgentProviderGroupId,
    String? language,
    List<String>? locations,
    Map<String, Object?>? prefs,
  }) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}',
      method: 'PUT',
      queryParameters: {
        'name': ?name,
        'scanner': ?scanner,
        'agent': ?agent,
        'metadataAgentProviderGroupId': ?metadataAgentProviderGroupId,
        'language': ?language,
        'location': ?locations,
        ...?prefs?.map((k, v) => MapEntry('prefs[$k]', v)),
      },
    );
  }

  /// `DELETE /library/sections/{sectionId}?async={bool}` — delete
  /// a section.
  Future<void> deleteSection({
    required String sectionId,
    bool asyncMode = false,
  }) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}',
      method: 'DELETE',
      queryParameters: {'async': asyncMode ? 1 : 0},
    );
  }

  /// `POST /library/sections/{sectionId}/refresh` — kick off a
  /// section refresh.
  Future<void> refreshSection({
    required String sectionId,
    bool force = false,
    String? path,
  }) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/refresh',
      method: 'POST',
      queryParameters: {'force': force ? 1 : 0, 'path': ?path},
    );
  }

  /// `DELETE /library/sections/{sectionId}/refresh` — abort a
  /// running refresh.
  Future<void> cancelSectionRefresh({required String sectionId}) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/refresh',
      method: 'DELETE',
    );
  }

  /// `PUT /library/sections/{sectionId}/analyze` — re-analyze every
  /// item in a section (loudness, intros, etc.).
  Future<void> analyzeSection({required String sectionId}) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/analyze',
      method: 'PUT',
    );
  }

  /// `PUT /library/sections/{sectionId}/emptyTrash` — empty the
  /// section's recycle bin.
  Future<void> emptyTrash({required String sectionId}) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/emptyTrash',
      method: 'PUT',
    );
  }

  /// `DELETE /library/sections/{sectionId}/indexes` — drop the
  /// section's indexes (forces a rebuild on next access).
  Future<void> deleteSectionIndexes({required String sectionId}) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/indexes',
      method: 'DELETE',
    );
  }

  /// `DELETE /library/sections/{sectionId}/intros` — drop intro
  /// markers in a section so they can be regenerated.
  Future<void> deleteSectionIntros({required String sectionId}) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/intros',
      method: 'DELETE',
    );
  }

  /// `PUT /library/sections/{sectionId}/prefs` — replace the
  /// section preferences.
  Future<void> setSectionPreferences({
    required String sectionId,
    required Map<String, Object?> prefs,
  }) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/prefs',
      method: 'PUT',
      queryParameters: prefs,
    );
  }

  /// `DELETE /library/sections/{sectionId}/collection/{collectionId}`
  /// — take every item out of a collection. The empty collection stays.
  ///
  /// To delete a collection use [PlexCollectionsApi.delete], which takes its
  /// [PlexMetadata.ratingKey]. The [collectionId] here is another number,
  /// the collection's [PlexMetadata.index]: PMS 1.43.6 answers 404 for a
  /// rating key, unless it happens to be the index of another collection,
  /// which is then emptied.
  @Deprecated(
    'It empties the collection and does not delete it. '
    'Use collections.delete, with the ratingKey of the collection',
  )
  Future<void> deleteSectionCollection({
    required String sectionId,
    required String collectionId,
  }) async {
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/collection/${seg(collectionId)}',
      method: 'DELETE',
    );
  }

  /// `PUT /library/sections/{sectionId}/all` — bulk-edit the fields
  /// and tags of every item matching a filter, in a single call
  /// (cheaper than N per-item [PlexLibraryApi.editItem] calls for batch tagging or
  /// curation).
  ///
  /// All mutations travel as query parameters (the endpoint has no
  /// request body). [type] is the item type integer.
  ///
  /// [ratingKeys] and [filters] select the items to change; [filters] works
  /// as in [PlexLibraryApi.allByType]. **Without either, every item of [type]
  /// in the section is changed.** An empty [ratingKeys] list changes nothing
  /// and sends nothing. The server takes about 3,000 keys at once and answers
  /// 400 to many more, with nothing changed.
  ///
  /// **The server ignores a condition on a field it does not know, and then
  /// changes every item.** Use the named constructors of [PlexFilter], such as
  /// [PlexFilter.genre], and try a filter of your own with
  /// [PlexLibraryApi.countByType] first. An empty value would have the same
  /// effect, so it throws an [ArgumentError].
  ///
  /// [filterExpression] is the older form of [filters], one text such as
  /// `'genre=6&year>>=2009'`. It throws an [ArgumentError] when it is not a
  /// list of `field=value`, or repeats what another argument says.
  ///
  /// [PlexItemChanges.toArgs] writes [changes] for you. It holds already-flattened Plex keys, e.g.
  /// `<field>.value` to set a value and `<field>.locked` (`1`/`0`) to
  /// lock it. Tags are added with `<tagtype>[<idx>].tag.tag` and
  /// removed with a trailing `-` on the key
  /// (`<tagtype>[<idx>].tag.tag-`); the `<idx>` must increment per tag.
  Future<void> updateSectionItems({
    required String sectionId,
    int? type,
    @Deprecated('Use filters') String? filterExpression,
    required Map<String, Object?> changes,
    List<String>? ratingKeys,
    List<PlexFilter> filters = const [],
  }) async {
    if (ratingKeys != null && ratingKeys.isEmpty) return;
    final qp = <String, Object?>{
      'type': ?type,
      'id': ?ratingKeys?.join(','),
      ...changes,
    };
    // PMS 1.43.6 ignores the `filters` parameter that the API document
    // lists here, and then changes the whole section. It reads the filters
    // as it does when it lists a section: one parameter for each.
    applyFilters(qp, filters);
    for (final filter in filters) {
      _checkCondition(filter.parameterName, filter.parameterValue);
    }
    _parseFilters(filterExpression).forEach((name, values) {
      for (final value in values) {
        _checkCondition(name, value);
      }
      if (qp.containsKey(name)) {
        throw ArgumentError.value(
          filterExpression,
          'filterExpression',
          'sends "$name", which another argument sends too',
        );
      }
      qp[name] = values;
    });
    await _http.request<void>(
      '/library/sections/${seg(sectionId)}/all',
      method: 'PUT',
      queryParameters: qp,
    );
  }

  /// Refuses a condition that PMS 1.43.2 drops without a word, and then
  /// changes every item of the section.
  static void _checkCondition(String name, String value) {
    if (value.split(',').any((v) => v.trim().isEmpty)) {
      throw ArgumentError.value(
        '$name=$value',
        'filters',
        'an empty value matches every item of the section',
      );
    }
    if (name.startsWith('ratingKey') || name.startsWith(firstCharacterField)) {
      throw ArgumentError.value(
        '$name=$value',
        'filters',
        'the server does not filter by it: use ratingKeys',
      );
    }
  }

  /// `genre=6&year>>=2009` as `{genre: 6, year>>: 2009}`.
  static Map<String, List<String>> _parseFilters(String? expression) {
    final out = <String, List<String>>{};
    for (final part in expression?.split('&') ?? const <String>[]) {
      final match = RegExp(
        r'^([\w.]+(?:!=|!|>>|<<|=|>|<)?)=(.*)$',
      ).firstMatch(part);
      if (match == null) {
        throw ArgumentError.value(
          expression,
          'filterExpression',
          'expected field=value, joined with &',
        );
      }
      (out[match[1]!] ??= []).add(Uri.decodeQueryComponent(match[2]!));
    }
    return out;
  }

  /// `POST /library/sections` — add a new section to the server.
  /// The spec lists this as `/library/sections/all`, but in practice
  /// the server only accepts POST at `/library/sections` (the `/all`
  /// suffix is for GET reads). Verified against PMS 1.43.x.
  ///
  /// Pass [prefs] using bare preference names (e.g.
  /// `{'enableCinemaTrailers': 0}`); they are auto-wrapped into the
  /// `prefs[<name>]=<value>` form the server requires.
  Future<void> addSection({
    required String name,
    required PlexLibraryType type,
    required String scanner,
    required String agent,
    required List<String> locations,
    String? metadataAgentProviderGroupId,
    String? language,
    Map<String, Object?>? prefs,
    bool? relative,
    bool? importFromiTunes,
  }) async {
    await _http.request<void>(
      '/library/sections',
      method: 'POST',
      queryParameters: {
        'name': name,
        'type': type.wire,
        'scanner': scanner,
        'agent': agent,
        'location': locations,
        'metadataAgentProviderGroupId': ?metadataAgentProviderGroupId,
        'language': ?language,
        'relative': ?_flag(relative),
        'importFromiTunes': ?_flag(importFromiTunes),
        ...?prefs?.map((k, v) => MapEntry('prefs[$k]', v)),
      },
    );
  }

  /// `POST /library/sections/refresh?force={bool}` — refresh every
  /// section.
  Future<void> refreshAllSections({bool force = false}) async {
    await _http.request<void>(
      '/library/sections/refresh',
      method: 'POST',
      queryParameters: {'force': force ? 1 : 0},
    );
  }

  /// `DELETE /library/sections/all/refresh` — stop every running
  /// section refresh.
  Future<void> stopAllRefreshes() async {
    await _http.request<void>(
      '/library/sections/all/refresh',
      method: 'DELETE',
    );
  }

  /// `DELETE /library/caches` — drop the library caches.
  Future<void> deleteCaches() async {
    await _http.request<void>('/library/caches', method: 'DELETE');
  }

  /// `PUT /library/clean/bundles` — clean orphaned metadata
  /// bundles on disk.
  Future<void> cleanBundles() async {
    await _http.request<void>('/library/clean/bundles', method: 'PUT');
  }

  /// `PUT /library/optimize?async={bool}` — re-optimize the SQLite
  /// database.
  Future<void> optimizeDatabase({bool asyncMode = false}) async {
    await _http.request<void>(
      '/library/optimize',
      method: 'PUT',
      queryParameters: {'async': asyncMode ? 1 : 0},
    );
  }
}
