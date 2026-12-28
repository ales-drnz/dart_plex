// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
/// @docImport '../plex_exception.dart';
library;

import '../models/plex_server_models.dart';
import '../parsing/plex_json.dart';
import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_urls.dart';
import 'plex_lookup_helpers.dart';

/// `/:/prefs` — server preferences (setting names and values).
///
/// Wraps the `Preferences` OpenAPI tag (3 operations). Admin only.
/// Each preference is a `Setting` map with `id`, `value`,
/// `default`, `summary`, `type` (`bool | int | text | enum`).
///
/// {@category Server}
class PlexPreferencesApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.preferences].
  PlexPreferencesApi(this._http);

  /// `GET /:/prefs` — every preference.
  Future<List<PlexSetting>> all() =>
      _http.requestJson('/:/prefs', itemsOf('Setting', PlexSetting.fromJson));

  /// `GET /:/settings` (PMS 1.43.6 and later) — the preferences as a
  /// settings screen shows them: each with its [PlexSetting.category],
  /// whether it needs a Plex Pass, what it depends on, its allowed
  /// values. A preference left at its default has no
  /// [PlexSetting.value]. An older server answers `404`, a `notFound`
  /// [PlexException].
  ///
  /// The list is read-only and is not [all] with more fields. On PMS
  /// 1.43.6 it lists preferences that [all] leaves out, and three of its
  /// own merge older ones, which [set] cannot write (`400`): write
  /// `ButlerStartHour` and `ButlerEndHour` for `ButlerSchedule`,
  /// `logDebug` and `LogVerbose` for `loggingLevel`, and
  /// `ScheduledLibraryUpdatesEnabled` with `ScheduledLibraryUpdateInterval`,
  /// whose `0` here means never.
  ///
  /// [groups] keeps the settings of those [PlexSetting.group]s. An empty list
  /// asks for the settings in no group, which no settings screen shows. For
  /// the labels of the groups too, use [settingsScreen].
  Future<List<PlexSetting>> settings({List<String>? groups}) =>
      _http.requestJson(
        '/:/settings',
        queryParameters: {'group': ?groups?.join(',')},
        itemsOf('Setting', PlexSetting.fromJson),
      );

  /// [settings], with the labels of the groups and categories to arrange them
  /// under (PMS 1.43.6 and later).
  Future<PlexSettingsScreen> settingsScreen({List<String>? groups}) =>
      _http.requestJson(
        '/:/settings',
        queryParameters: {'group': ?groups?.join(','), 'includeMeta': 1},
        (json) => PlexSettingsScreen.fromJson(mediaContainer(json)),
      );

  /// `GET /:/settings/{id}` — one of [settings], or `null` when the server
  /// has none with that id (404). PMS 1.43.6 and later; [byId] reads one of
  /// [all] on any server.
  Future<PlexSetting?> setting({required String id}) => _http.requestJsonOrNull(
    '/:/settings/${seg(id)}',
    firstOf('Setting', PlexSetting.fromJson),
  );

  /// `PATCH /:/settings` — change several of [settings] at once, all of them
  /// or none (PMS 1.43.6 and later). Answers the settings as they are now.
  ///
  /// [values] gives each setting its new value, of the type of the setting: a
  /// `bool`, a number or a text. A range takes `{'start': …, 'end': …}`.
  /// Times of day are in seconds from midnight.
  /// When one is refused the server answers 400, and
  /// [PlexException.body] says which and why (`unknownSetting`,
  /// `typeMismatch`, …).
  ///
  /// ```dart
  /// await plex.preferences.updateSettings({
  ///   'FriendlyName': 'Living room',
  ///   'ButlerSchedule': {'start': 2 * 3600, 'end': 5 * 3600},
  /// });
  /// ```
  Future<List<PlexSetting>> updateSettings(Map<String, Object?> values) =>
      _http.requestJson(
        '/:/settings',
        method: 'PATCH',
        data: values,
        itemsOf('Setting', PlexSetting.fromJson),
      );

  /// `GET /:/prefs/get?id={id}` — one preference, as in [all],
  /// or `null` when the server has none with that id (404). For one of
  /// [settings], use [setting].
  Future<PlexSetting?> byId({required String id}) => _http.requestJsonOrNull(
    '/:/prefs/get',
    queryParameters: {'id': id},
    (json) => itemsOf('Setting', PlexSetting.fromJson)(json).firstOrNull,
  );

  /// `PUT /:/prefs?{name}={value}&...` — set one or more
  /// preferences. The keys in [values] are preference ids; the
  /// values are the new values (string-coerced).
  Future<void> set(Map<String, Object?> values) async {
    await _http.request<void>(
      '/:/prefs',
      method: 'PUT',
      queryParameters: values,
    );
  }
}
