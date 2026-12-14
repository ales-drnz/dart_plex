// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
/// @docImport '../plex_exception.dart';
library;

import '../models/plex_server_models.dart';
import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';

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
  Future<List<PlexSetting>> settings() => _http.requestJson(
    '/:/settings',
    itemsOf('Setting', PlexSetting.fromJson),
  );

  /// `GET /:/prefs/get?id={id}` — fetch a single preference.
  ///
  /// Returns the matching `Setting` map (the same shape as an entry
  /// of [all]), unwrapped from the `MediaContainer`/`Setting`
  /// envelope. Returns an empty map when the id is unknown.
  Future<PlexSetting?> byId({required String id}) async {
    final settings = await _http.requestJson(
      '/:/prefs/get',
      queryParameters: {'id': id},
      itemsOf('Setting', PlexSetting.fromJson),
    );
    return settings.isEmpty ? null : settings.first;
  }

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
