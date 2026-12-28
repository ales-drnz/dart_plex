// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import 'dart:convert';

import '../parsing/plex_json.dart';
import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import '../plex_models.dart';
import '../plex_urls.dart';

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
  Future<PlexMyPlexStatus> myPlexStatus() =>
      _http.requestJson('/myplex/account', _myPlex);

  static PlexMyPlexStatus _myPlex(Object? json) => PlexMyPlexStatus.fromJson(
    json is Map<String, Object?>
        ? asObject(json['MyPlex']) ?? json
        : const <String, Object?>{},
  );

  /// `POST /myplex/claim` — sign an unclaimed server in to the plex.tv account
  /// that [token] was issued to, which makes that account its owner. The token
  /// comes from <https://plex.tv/claim> and lasts a few minutes. The server
  /// answers only to a request from its own network.
  Future<PlexMyPlexStatus> claim({required String token}) => _http.requestJson(
    '/myplex/claim',
    _myPlex,
    method: 'POST',
    queryParameters: {'token': token},
  );

  /// `DELETE /myplex/account` — sign the server out of plex.tv.
  ///
  /// **It forgets its owner, its certificate and everyone it is shared with**,
  /// until somebody claims it again. The tokens of this client stop working on
  /// it.
  Future<void> unclaim() async {
    await _http.request<void>('/myplex/account', method: 'DELETE');
  }

  /// `POST /myplex/pin` — the PIN that claims this server on plex.tv, or
  /// `null` while plex.tv has not given it one: ask again a moment later.
  ///
  /// Only where the `EnablePinAuth` setting is on; elsewhere it stays `null`.
  Future<PlexClaimPin?> claimPin() async {
    try {
      return await _http.requestJson(
        '/myplex/pin',
        (json) => PlexClaimPin.fromJson(
          json is Map<String, Object?>
              ? asObject(json['PIN']) ?? json
              : const <String, Object?>{},
        ),
        method: 'POST',
      );
    } on PlexException catch (e) {
      if (e.statusCode == 503 && e.maintenance == null) return null;
      rethrow;
    }
  }

  /// `GET /myplex/pinRedirect` — an address to open in a browser, which goes
  /// on to the plex.tv page that claims this server with its PIN (see
  /// [claimPin]).
  ///
  /// The URL carries the token, when there is one: do not log it. Throws a
  /// `state` [PlexException] before [PlexClient.connect].
  String claimPageUrl() => _http.signedUrl('/myplex/pinRedirect');

  /// `GET /myplex/launch` — an address to open in a browser, which goes on to
  /// the web app of the server, or to [claimPageUrl] when nobody owns it yet.
  ///
  /// The URL carries the token, when there is one: do not log it. Throws a
  /// `state` [PlexException] before [PlexClient.connect].
  String webAppUrl() => _http.signedUrl('/myplex/launch');

  /// `PUT /myplex/refreshFeatures` — have the server ask plex.tv again what
  /// its owner may use, after buying a Plex Pass. It answers when that is
  /// done, or 503 when plex.tv did not answer.
  Future<void> refreshFeatures() async {
    await _http.request<void>('/myplex/refreshFeatures', method: 'PUT');
  }

  /// `PUT /myplex/refreshReachability` — have plex.tv check again whether the
  /// server can be reached from outside. It goes on after the answer: read
  /// [myPlexStatus] until [PlexMyPlexStatus.reachabilityPending] is `false`.
  Future<void> refreshReachability() async {
    await _http.request<void>('/myplex/refreshReachability', method: 'PUT');
  }

  /// `GET /accounts` — who has used the server: the names behind
  /// [PlexHistoryEntry.accountId]. Admin only.
  Future<List<PlexServerAccount>> accounts() => _http.requestJson(
    '/accounts',
    entriesOf('Account', PlexServerAccount.fromJson),
  );

  /// `GET /devices` — the devices that have used the server: the names behind
  /// [PlexHistoryEntry.deviceId]. Admin only. Tuners are in `plex.devices`.
  Future<List<PlexServerDevice>> knownDevices() => _http.requestJson(
    '/devices',
    entriesOf('Device', PlexServerDevice.fromJson),
  );

  /// `GET /system/agents` — the agents a new library can use. [type] keeps
  /// those that know that kind of item. Without it the list also has the ones
  /// that only help another agent, with [PlexAgent.isPrimary] `false`: a
  /// library cannot use those.
  Future<List<PlexAgent>> agents({PlexMetadataType? type}) => _http.requestJson(
    '/system/agents',
    queryParameters: {'mediaType': ?type?.value},
    entriesOf('Agent', PlexAgent.fromJson),
  );

  /// `GET /services/browse` — the folders on the computer of the server, to
  /// choose where a new library is. Without [path] it lists where to start.
  /// Admin only.
  ///
  /// [includeFiles] lists the files too ([PlexServerPath.isFile]).
  Future<List<PlexServerPath>> browse({
    String? path,
    bool includeFiles = false,
  }) => _http.requestJson(
    path == null
        ? '/services/browse'
        : '/services/browse/${seg(base64.encode(utf8.encode(path)))}',
    // Always sent: for a path, PMS 1.43.6 answers 400 without it.
    queryParameters: {'includeFiles': includeFiles ? 1 : 0},
    _paths,
  );

  static List<PlexServerPath> _paths(Object? json) => [
    ...entriesOf('Path', PlexServerPath.fromJson)(json),
    ...entriesOf('File', (e) => PlexServerPath.fromJson({...e, 'file': 1}))(
      json,
    ),
  ];

  /// `GET /diagnostics/databases` — the URL of a ZIP file with the databases of
  /// the server, for a backup or for support. Admin only.
  ///
  /// The server makes it while it answers, and it can be large: hand the URL to
  /// `downloadToFile`. It carries the token, when there is one: do not log it.
  String diagnosticsDatabasesUrl() => _http.signedUrl('/diagnostics/databases');

  /// `GET /diagnostics/logs` — the URL of a ZIP file with the logs of the
  /// server. As [diagnosticsDatabasesUrl].
  String diagnosticsLogsUrl() => _http.signedUrl('/diagnostics/logs');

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
