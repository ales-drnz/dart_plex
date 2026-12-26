// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import '../parsing/plex_json.dart';
import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import '../plex_models.dart';

/// Top-level server endpoints — `/`, `/identity`, `/capabilities`.
///
/// {@category Server}
class PlexServerApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.server].
  PlexServerApi(this._http);

  /// Cheapest possible reachability check — `/identity` doesn't require
  /// authentication, so this works even with an expired token (you can
  /// use it to verify the server URL is reachable before re-authenticating).
  ///
  Future<PlexServerIdentity> identity() => _http.requestJson(
    '/identity',
    (json) => PlexServerIdentity.fromJson(mediaContainer(json)),
  );

  /// Full server root — same shape as [identity] but with more fields
  /// (`platform`, `platformVersion`, `myPlex`, `transcoderAudio`, etc.).
  Future<PlexServerInfo> info() => _http.requestJson(
    '/',
    (json) => PlexServerInfo.fromJson(mediaContainer(json)),
  );

  /// `true` when a server replies to `/identity` with its machine
  /// identifier, `false` when it cannot be reached, times out, or
  /// something else answers there, such as another service on the same
  /// port. Use [identity] directly to inspect errors.
  ///
  /// Not every failure is an answer about the server: a cancelled call
  /// and a `state` [PlexException] (no [PlexClient.connect] yet, a closed
  /// client) are rethrown.
  Future<bool> ping() async {
    try {
      return (await identity()).machineIdentifier.isNotEmpty;
    } on PlexException catch (e) {
      if (e.isCancelled || e.type == PlexErrorType.state) rethrow;
      return false;
    }
  }

  /// `GET /myplex/account` — the server's own view of its plex.tv
  /// sign-in and remote access mapping. Admin only.
  ///
  /// From PMS 1.43.6, [PlexMyPlexStatus.reachabilityPending] says that a
  /// reachability check is still running, so [PlexMyPlexStatus.mappingState]
  /// is not final yet.
  Future<PlexMyPlexStatus> myPlexStatus() => _http.requestJson(
    '/myplex/account',
    (json) => PlexMyPlexStatus.fromJson(
      json is Map<String, Object?>
          ? asObject(json['MyPlex']) ?? json
          : const <String, Object?>{},
    ),
  );

  /// `GET /security/resources?source={s}` — fetch connection info
  /// for a source (used during cross-server playback negotiation).
  ///
  /// [source] is required by the server: omitting it (or passing an empty
  /// string) always yields a 400. [refresh] is sent as the BoolInt `1`/`0`
  /// the API expects.
  ///
  /// Throws an [ArgumentError] when [source] is empty.
  Future<PlexSecurityResource> securityResources({
    required String source,
    bool? refresh,
  }) async {
    if (source.isEmpty) {
      throw ArgumentError.value(source, 'source', 'source must not be empty');
    }
    return _http.requestJson(
      '/security/resources',
      queryParameters: {
        'source': source,
        if (refresh != null) 'refresh': refresh ? 1 : 0,
      },
      (json) => PlexSecurityResource.fromJson(mediaContainer(json)),
    );
  }

  /// `POST /security/token?type=delegation&scope=all` — request a transient
  /// access token (used to delegate playback to a Chromecast or to embed a
  /// viewer link in a webhook).
  ///
  /// The server only accepts `type=delegation` and `scope=all`, so both are
  /// hardcoded; any other value is rejected with a 400. Returns the
  /// transient token string from `MediaContainer.token` (the token is valid
  /// for up to 48 hours), or `null` if the response carries no token.
  Future<String?> transientToken() async {
    final res = await _http.request<Map<String, Object?>>(
      '/security/token',
      method: 'POST',
      queryParameters: const {'type': 'delegation', 'scope': 'all'},
    );
    final token = mediaContainer(res.data)['token'];
    return token is String ? token : null;
  }

  /// `GET /status/sessions/background` — background transcode jobs
  /// running on the server (optimizing, converting for download).
  Future<List<PlexTranscodeJob>> backgroundTasks() => _http.requestJson(
    '/status/sessions/background',
    itemsOf('TranscodeJob', PlexTranscodeJob.fromJson),
  );
}
