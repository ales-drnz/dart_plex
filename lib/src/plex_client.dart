// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api/plex_account_api.dart';
import 'api/plex_activities_api.dart';
import 'api/plex_butler_api.dart';
import 'api/plex_collections_api.dart';
import 'api/plex_devices_api.dart';
import 'api/plex_download_queue_api.dart';
import 'api/plex_dvrs_api.dart';
import 'api/plex_epg_api.dart';
import 'api/plex_hubs_api.dart';
import 'api/plex_images_api.dart';
import 'api/plex_library_api.dart';
import 'api/plex_live_tv_api.dart';
import 'api/plex_log_api.dart';
import 'api/plex_notifications_api.dart';
import 'api/plex_play_queues_api.dart';
import 'api/plex_playback_api.dart';
import 'api/plex_players_api.dart';
import 'api/plex_playlists_api.dart';
import 'api/plex_preferences_api.dart';
import 'api/plex_providers_api.dart';
import 'api/plex_search_api.dart';
import 'api/plex_server_api.dart';
import 'api/plex_sessions_api.dart';
import 'api/plex_streaming_api.dart';
import 'api/plex_subscriptions_api.dart';
import 'api/plex_transcoder_api.dart';
import 'api/plex_ultra_blur_api.dart';
import 'api/plex_updater_api.dart';
import 'plex_connecting.dart';
import 'plex_connection.dart';
import 'plex_credentials.dart';
import 'plex_error_type.dart';
import 'plex_exception.dart';
import 'plex_header_value.dart';
import 'plex_jwt.dart';
import 'plex_models.dart';
import 'plex_session_state.dart';
import 'plex_token_renewal.dart';
import 'shared/cancel_token.dart';
import 'shared/client_session.dart';
import 'shared/raw_json.dart';
import 'shared/response.dart';
import 'shared/retry_policy.dart';

/// Stateful façade over the Plex API.
///
/// One [PlexClient] = one identity (set of `X-Plex-*` headers). After
/// signing in to plex.tv and choosing a server, connect to it and the
/// same client serves every endpoint:
///
/// ```dart
/// final plex = PlexClient(credentials: myCredentials);
///
/// await plex.useJwt(session); // a PlexJwtSession, see account.createJwtPin
///
/// final servers = await plex.account.fetchResources();
/// if (servers.isEmpty) return; // this account reaches no server
/// final server = servers.firstWhere(
///   (s) => s.owned,
///   orElse: () => servers.first, // shared by somebody else
/// );
/// await plex.connectToResource(server);
///
/// final sections = await plex.library.sections();
/// ```
///
/// Two tokens are in play: the account token ([accountToken]) for
/// plex.tv, and the server's ([token]), which [connectToResource] takes
/// from the resource. Neither is assumed to last: a JWT expires after 7
/// days, and [useJwt] has the client refresh it, ahead of time and after
/// a server or plex.tv refuses it.
///
/// The client and its sub-API classes are deliberately not `final`, so an
/// app's tests can stand in for them (`class FakeClient implements
/// PlexClient`, or a mocking library). The models are `final`: they are
/// data, built by the library.
///
/// {@category Client and sign-in}
/// {@category Raw requests}
/// {@category In a browser}
class PlexClient {
  /// Whether the models built from here on keep the JSON they were read
  /// from in their `raw` field. Off by default, and `raw` is then `null`.
  ///
  /// The typed fields cover what an app reads; `raw` is for a field the
  /// models do not lift yet, or for looking at an answer while debugging.
  /// Keeping it costs memory: a page of [PlexMetadata] holds the whole decoded
  /// body beside its typed fields, about seven times what the fields alone
  /// take. Turn it on before the request whose models you want it on, and
  /// change it between requests, not while one is in flight.
  ///
  /// It applies to every client on this isolate, and to the background
  /// isolate a large answer is parsed on. Events keep `raw` whatever it
  /// says, and so do the models whose map goes back to the server as it
  /// came: [PlexTranscodeDecision].
  ///
  /// ```dart
  /// PlexClient.keepRaw = true;
  /// ```
  static bool get keepRaw => keepRawJson;
  static set keepRaw(bool value) => keepRawJson = value;

  final PlexConnection _http;
  final PlexSessionState _state;

  /// `https://plex.tv/api/v2` operations — sign-in, servers, user info, Home, the watchlist.
  late final PlexAccountApi account = PlexAccountApi(_http, state: _state);

  /// Top-level PMS endpoints — `/`, `/identity`, `/capabilities`.
  late final PlexServerApi server = PlexServerApi(_http);

  /// `/library/sections` and `/library/metadata/{id}` browsing.
  late final PlexLibraryApi library = PlexLibraryApi(_http);

  /// `/playlists` and `/playlists/{id}/items` — create, list, mutate playlists.
  late final PlexPlaylistsApi playlists = PlexPlaylistsApi(_http);

  /// `/hubs/search` and legacy `/search` — global and per-section search.
  late final PlexSearchApi search = PlexSearchApi(_http);

  /// `/:/timeline`, `/:/scrobble`, `/:/rate` — playback reporting and ratings.
  late final PlexPlaybackApi playback = PlexPlaybackApi(_http);

  /// Build signed `/music/:/transcode/universal/*` streaming URLs.
  late final PlexStreamingApi streaming = PlexStreamingApi(_http);

  /// `/photo/:/transcode` — resized artwork URLs.
  late final PlexImagesApi images = PlexImagesApi(_http);

  /// `/status/sessions` — currently active playback sessions.
  late final PlexSessionsApi sessions = PlexSessionsApi(_http);

  /// `/hubs` — home-screen rails (Recently Added, Continue Listening, …).
  late final PlexHubsApi hubs = PlexHubsApi(_http);

  /// `/playQueues` — server-side queues for cast / multi-device playback.
  late final PlexPlayQueuesApi playQueues = PlexPlayQueuesApi(_http);

  /// The players on the server's network, and the remote control of one.
  late final PlexPlayersApi players = PlexPlayersApi(_http);

  /// `/livetv/sessions` and related Live TV consumer endpoints.
  late final PlexLiveTvApi liveTv = PlexLiveTvApi(_http);

  /// `/services/ultrablur/colors` — corner-colour artwork gradients.
  late final PlexUltraBlurApi ultraBlur = PlexUltraBlurApi(_http);

  /// `/library/collections` — create / add / remove / reorder collections.
  late final PlexCollectionsApi collections = PlexCollectionsApi(_http);

  /// `/media/grabbers` and related tuner / grabber device endpoints.
  late final PlexDevicesApi devices = PlexDevicesApi(_http);

  /// `/livetv/dvrs` — DVR configuration (admin).
  late final PlexDvrsApi dvrs = PlexDvrsApi(_http);

  /// `/media/subscriptions` — DVR recording rules.
  late final PlexSubscriptionsApi subscriptions = PlexSubscriptionsApi(_http);

  /// `/downloadQueue` — legacy mobile sync surface.
  late final PlexDownloadQueueApi downloadQueue = PlexDownloadQueueApi(_http);

  /// `/livetv/epg/*` — electronic program guide.
  late final PlexEpgApi epg = PlexEpgApi(_http);

  /// `/butler` — scheduled maintenance tasks (thumbnails, intro detection, …).
  late final PlexButlerApi butler = PlexButlerApi(_http);

  /// `/:/transcode/*` — subtitle/image transcode endpoints not covered by [streaming].
  late final PlexTranscoderApi transcoder = PlexTranscoderApi(_http);

  /// `/media/providers` — registered media providers.
  late final PlexProvidersApi providers = PlexProvidersApi(_http);

  /// `/:/prefs` — server preferences (settings).
  late final PlexPreferencesApi preferences = PlexPreferencesApi(_http);

  /// `/log` — write entries into the server log stream.
  late final PlexLogApi log = PlexLogApi(_http);

  /// `/updater/*` — server software update lifecycle (admin).
  late final PlexUpdaterApi updater = PlexUpdaterApi(_http);

  /// `/activities` — list and cancel running background activities.
  late final PlexActivitiesApi activities = PlexActivitiesApi(_http);

  /// `/:/websockets/notifications` and `/:/eventsource/notifications` — server-push events.
  late final PlexNotificationsApi notifications;

  /// Build a client carrying [credentials].
  ///
  /// [baseUrl] and [accessToken] are the server and the token to start
  /// with, for an app that has saved them: the same as calling [connect]
  /// on the new client, or [setToken] for a token alone.
  ///
  /// Pass an [httpClient] to choose the HTTP stack — for example a
  /// `CupertinoClient` (`package:cupertino_http`) or a `CronetClient`
  /// (`package:cronet_http`) for HTTP/2 and the system proxy, or a
  /// `MockClient` in tests. An injected client is yours to close; the one
  /// created when you pass none is closed by [close]. The notifications
  /// WebSocket does not go through it: see [webSocketConnector].
  ///
  /// [connectTimeout] bounds the handshake (on the default client) and,
  /// together with [receiveTimeout], the wait for the response headers.
  /// That wait includes sending the body: an upload that takes longer
  /// fails with a timeout. [receiveTimeout] also bounds every pause in a
  /// response body.
  ///
  /// [maxConnectionsPerHost] caps the sockets the default client opens to
  /// one server; `null`, the default, sets no cap. About 16 spares a grid
  /// of artwork over HTTPS a TLS handshake per image.
  ///
  /// With [coalesceGets], on by default, a GET that is already in flight
  /// with the same URL, headers and token is not sent again: the second
  /// caller waits for the first answer and gets its own copy of it.
  /// Cancelling one caller does not cancel the others. Pass `false` to
  /// send every GET on its own.
  ///
  /// Responses of [jsonIsolateThreshold] bytes or more are decoded, and
  /// for the typed calls parsed into models, on a background isolate.
  ///
  /// [retryPolicy] resends idempotent requests after transient failures;
  /// it is off ([PlexRetryPolicy.none]) unless you pass one.
  ///
  /// [tokenRenewer] is called when a request is refused with `401` or
  /// `498`; see the setter of the same name.
  ///
  /// [webSocketConnector] opens the WebSocket of [notifications]. Pass one
  /// when the default cannot reach the server: a certificate of your own,
  /// a client certificate, a proxy. With `package:web_socket_channel`, on
  /// `dart:io`:
  ///
  /// ```dart
  /// webSocketConnector: (uri, connectTimeout) => IOWebSocketChannel.connect(
  ///   uri,
  ///   customClient: HttpClient(context: mySecurityContext),
  ///   connectTimeout: connectTimeout,
  /// ),
  /// ```
  PlexClient({
    required PlexCredentials credentials,
    String? baseUrl,
    String? accessToken,
    http.Client? httpClient,
    Duration connectTimeout = const Duration(seconds: 15),
    int? maxConnectionsPerHost,
    bool coalesceGets = true,
    Duration receiveTimeout = const Duration(seconds: 30),
    int jsonIsolateThreshold = PlexConnection.defaultJsonIsolateThreshold,
    PlexRetryPolicy retryPolicy = PlexRetryPolicy.none,
    PlexTokenRenewer? tokenRenewer,
    PlexWebSocketConnector? webSocketConnector,
  }) : _http = PlexConnection(
         credentials: credentials,
         httpClient: httpClient,
         connectTimeout: connectTimeout,
         maxConnectionsPerHost: maxConnectionsPerHost,
         coalesceGets: coalesceGets,
         receiveTimeout: receiveTimeout,
         jsonIsolateThreshold: jsonIsolateThreshold,
         retryPolicy: retryPolicy,
       ),
       _state = PlexSessionState() {
    registerConnection(this, _http);
    _http.renewal.renewer = tokenRenewer;
    notifications = PlexNotificationsApi(_http, connector: webSocketConnector);
    if (baseUrl != null) {
      connect(baseUrl, accessToken: accessToken);
    } else if (accessToken != null) {
      setToken(accessToken);
    }
  }

  PlexClient._scoped(PlexClient parent, PlexCancelToken token)
    : _http = PlexConnection.scoped(parent._http, token),
      _state = parent._state {
    registerConnection(this, _http);
    notifications = parent.notifications;
  }

  /// A view of this client whose every request is cancelled by
  /// [cancelToken].
  ///
  /// The view shares this client's HTTP connection pool, server and token
  /// — `connect`, `setToken` and `close` on either affect both — and costs
  /// nothing to create, so make one per page, filter or search term and
  /// cancel it when that is abandoned:
  ///
  /// ```dart
  /// _pageToken?.cancel();
  /// final token = _pageToken = PlexCancelToken();
  /// final page = await plex.withCancelToken(token).library.allByType(
  ///       sectionId: sectionId,
  ///       type: PlexMetadataType.album,
  ///     );
  /// ```
  ///
  /// A cancelled call throws a [PlexException] of type
  /// [PlexErrorType.cancelled]. [notifications] is the same object as on
  /// this client: a WebSocket or event stream is not a request and is not
  /// cancelled.
  PlexClient withCancelToken(PlexCancelToken cancelToken) =>
      PlexClient._scoped(this, cancelToken);

  /// The credentials this client was created with.
  PlexCredentials get credentials => _http.credentials;

  /// Active PMS base URL, or null if [connect] has not been called.
  String? get baseUrl => _http.baseUrl;

  /// The `X-Plex-Token` sent to the server, or null if not authenticated.
  /// Also sent to plex.tv while there is no separate [accountToken].
  String? get token => _http.token;

  /// The token for plex.tv calls ([account]). `null` until it differs
  /// from [token]: [connect] with an `accessToken` keeps the token it
  /// replaces here, and [useJwt] puts the JWT here.
  String? get accountToken => _state.accountToken ?? _http.token;

  /// `true` after both [setToken] and [connect] have been called.
  bool get isAuthenticated => _http.isAuthenticated;

  /// Update the token sent to the server. The next request will carry it.
  ///
  /// Throws a [PlexException] of type [PlexErrorType.state] for a token
  /// that cannot be sent, such as one read from a file with its line
  /// break.
  ///
  /// Another token counts as another user, since the client cannot tell:
  /// a request in flight that is then refused fails with its own error
  /// instead of going out again with the new token. To replace a token of
  /// the same user, answer the new one from [tokenRenewer]. Calling this
  /// inside the renewer is a renewal too.
  ///
  /// A [connectToResource] still in progress ends with
  /// [PlexErrorType.cancelled]: its token is the previous user's.
  void setToken(String? value) {
    checkToken(value);
    if (value != null && _renewsAttempt) {
      _state.connecting!.candidate!.renewToken(value);
      return;
    }
    if (PlexTokenRenewal.renewing == null) {
      if (value != _http.token) _endConnecting();
      // With an account token apart, this one is only the server's.
      if (_state.accountToken == null) _state.signIn = Object();
    }
    _moveToken(value);
  }

  /// Sets the token for the server: a newer one of the same user inside
  /// the renewer of this client, another user's anywhere else.
  void _moveToken(String? value) {
    final renewal = PlexTokenRenewal.renewing?.renewal;
    if (value != null && identical(renewal, _http.renewal)) {
      _http.renewToken(value);
    } else {
      _http.token = value;
    }
  }

  /// Whether this code runs inside the [tokenRenewer] that the
  /// [connectToResource] in progress has called.
  bool get _renewsAttempt {
    final renewing = PlexTokenRenewal.renewing;
    return renewing != null &&
        identical(renewing, _state.connecting?.candidate);
  }

  /// Set the token for plex.tv calls apart from [token] — after
  /// [PlexAccountApi.switchHomeUser], say. `null` goes back to sending
  /// [token]. Refuses what [setToken] refuses, and like it ends a
  /// [connectToResource] still in progress.
  void setAccountToken(String? value) {
    checkToken(value);
    if (PlexTokenRenewal.renewing == null) {
      if ((value ?? _http.token) != accountToken) _endConnecting();
      _state.signIn = Object();
    }
    _state.accountToken = value;
  }

  /// Called with the refused token when a request is answered `401`, or
  /// `498` (an expired plex.tv JWT); the request is retried once with the
  /// token it returns, or fails when it returns `null` or throws.
  /// Concurrent refusals share one call.
  ///
  /// It may also set the token itself, with [setToken], [connect] or
  /// [connectToResource], and must return it all the same. Only returning
  /// it is safer: when the user has changed meanwhile, a token returned is
  /// dropped, while one that is set replaces the new user's. A sign-out
  /// inside it ([clearSession], [disconnect]) is a change of user: the
  /// refused request is not retried.
  ///
  /// A request that sets `X-Plex-Token` in its `extraHeaders` (another
  /// token, or `''` for none) is not renewed, and neither are the
  /// requests the renewer makes.
  ///
  /// [useJwt] installs one that refreshes the session's JWT. Set your own
  /// to renew tokens some other way — for example to ask the user to sign
  /// in again.
  PlexTokenRenewer? get tokenRenewer => _http.renewal.renewer;

  /// Sets or clears [tokenRenewer].
  set tokenRenewer(PlexTokenRenewer? value) => _http.renewal.renewer = value;

  /// Sign in with a plex.tv JWT [session] and keep it fresh.
  ///
  /// The session's token is refreshed now when it is missing or expires
  /// within [PlexJwtSession.refreshBefore], becomes [accountToken] (and
  /// [token] when there is none yet), and from then on is refreshed when
  /// it nears expiry before a plex.tv call, and when plex.tv or a server
  /// refuses it with `401` / `498` ([tokenRenewer]). Each new token goes
  /// to [PlexJwtSession.onChanged], for the app to persist.
  ///
  /// A server token from [PlexAccountApi.fetchResources] that is not the
  /// session's JWT is not renewed this way: see [connectToResource].
  ///
  /// When the first refresh fails, the client is left as it was. So it is
  /// when the user signs out or changes before it ends: the call then
  /// throws a [PlexException] of type [PlexErrorType.cancelled]. A server
  /// connected meanwhile, with a token of its own, is no change of user.
  ///
  /// Another token than [accountToken] ends a [connectToResource] still
  /// in progress, as [setAccountToken] does.
  Future<void> useJwt(PlexJwtSession session) async {
    // Inside a renewer it is the same user, not a new sign-in.
    if (PlexTokenRenewal.renewing == null) _state.signIn = session;
    final signIn = _state.signIn;
    final jwt = await session.freshToken(account);
    checkToken(jwt.token);
    // [PlexJwtSession.onChanged] may have set the new token already.
    final last = _state.signIn;
    if (!identical(last, signIn) &&
        (last is PlexJwtSession || accountToken != jwt.token)) {
      throw const PlexException(
        'The user signed out or changed while the token was refreshed',
        type: PlexErrorType.cancelled,
      );
    }
    if (jwt.token != accountToken && PlexTokenRenewal.renewing == null) {
      _endConnecting();
    }
    _state.jwt = session;
    _state.accountToken = jwt.token;
    _http.token ??= jwt.token;
    _http.renewal.renewer = _renewJwt;
  }

  Future<String?> _renewJwt(String? rejected) async {
    final session = _state.jwt;
    if (session == null || rejected == null) return null;
    final current = session.token?.token;
    if (current != rejected) {
      // A resource fetched before the last refresh still has that token.
      return session.replaced(rejected) ? current : null;
    }
    final fresh = await session.refresh(account);
    if (_state.accountToken == rejected) _state.accountToken = fresh.token;
    return fresh.token;
  }

  /// The connection picked by [connectTo] or [connectToResource]; `null`
  /// after a plain [connect] to a URL.
  PlexServerConnection? get connection => _state.connection;

  /// Whether the server is reached locally, remotely or through Plex
  /// Relay; `null` when unknown (a plain [connect] to a URL). Remote and
  /// relay playback of video can need a Plex Pass or Remote Watch Pass
  /// ([PlexErrorType.passRequired]).
  PlexConnectionKind? get connectionKind => _state.connection?.kind;

  /// Point the client at a specific PMS.
  ///
  /// Prefer [connectToResource], which picks a connection that answers.
  /// The optional [accessToken] replaces [token] — the server's own token
  /// for a shared server; the token it replaces stays the
  /// [accountToken] for plex.tv calls, when none was set apart.
  ///
  /// [baseUrl] may hold an IPv6 literal in brackets
  /// (`http://[2001:db8::2]:32400`).
  ///
  /// A [connectToResource] still in progress ends with
  /// [PlexErrorType.cancelled]. Throws a [PlexException] of type
  /// [PlexErrorType.state], and changes nothing, when [baseUrl] is not an
  /// `http` or `https` URL or [accessToken] cannot be sent (see
  /// [setToken]).
  void connect(String baseUrl, {String? accessToken}) {
    _connect(baseUrl, accessToken, null);
  }

  /// [connect] to [connection] (from [PlexResource.connections]),
  /// remembering how it reaches the server ([connectionKind]).
  void connectTo(PlexServerConnection connection, {String? accessToken}) {
    _connect(connection.uri, accessToken, connection);
  }

  /// [accepted] is the newer token of the same user that the server took
  /// in place of [accessToken], if any.
  void _connect(
    String baseUrl,
    String? accessToken,
    PlexServerConnection? connection, {
    String? accepted,
  }) {
    checkToken(accessToken);
    _http.baseUrl = PlexServerConnection.bracketIpv6(baseUrl);
    if (!_renewsAttempt) _endConnecting();
    _state.connection = connection;
    final next = accepted ?? accessToken;
    final previous = _http.token;
    if (next == null || next == previous) return;
    if (accessToken == null || accessToken == previous) {
      _http.renewToken(next);
      return;
    }
    if (_state.accountToken == null && previous != null) {
      _state.accountToken = previous;
    }
    _moveToken(next);
  }

  /// Connect to [resource] (from [PlexAccountApi.fetchResources]) through
  /// the best of its connections that answers within [timeout]
  /// ([PlexAccountApi.findConnection], which waits up to [grace] for a
  /// better one after the first answer), with its access token, and
  /// return the connection picked.
  ///
  /// With [verifyToken] (the default) the token is then tried on the
  /// server (`GET /`, which needs one). When the server refuses it with
  /// `401`, the token [PlexAccountApi.devices] lists for the server, if
  /// any, is tried instead.
  ///
  /// If plex.tv lists the account's JWT as the token of an owned server,
  /// [useJwt] renews it on the server too. A resource without a token
  /// is tried with [accountToken] when it is [PlexResource.owned]; one of
  /// somebody else ends with a [PlexErrorType.auth] error, so that they never
  /// receive the token of your account.
  ///
  /// The client moves to the server only at the end: until then, and
  /// after a failure, it keeps its previous server, connection and
  /// tokens.
  ///
  /// Calls that overlap: one for the server already being connected, with
  /// the same addresses, token and [timeout], shares that attempt and its
  /// result. Any other takes its place, and so do [connect], [connectTo],
  /// [setToken], [setAccountToken] and [useJwt] with another token,
  /// [clearSession], [disconnect] and [close]: the earlier call then ends
  /// with [PlexErrorType.cancelled], which is safe to ignore.
  ///
  /// Throws a [PlexException] of type [PlexErrorType.connection] when no
  /// connection answers, and the server's error when no token works.
  Future<PlexServerConnection> connectToResource(
    PlexResource resource, {
    Duration timeout = const Duration(seconds: 10),
    Duration? grace = const Duration(milliseconds: 400),
    bool verifyToken = true,
  }) async {
    checkToken(resource.accessToken);
    final caller = _http.scopeToken;
    if (caller != null && caller.isCancelled) {
      throw const PlexException(
        'Request cancelled',
        type: PlexErrorType.cancelled,
      );
    }
    final running = _state.connecting;
    // A token renewer that connects must not wait for the attempt that
    // waits for it.
    if (running != null &&
        !PlexTokenRenewal.isRenewing &&
        running.serves(resource, verifyToken: verifyToken, timeout: timeout)) {
      return running.join(caller);
    }
    final outer = _renewsAttempt ? _state.connecting : null;
    if (outer == null) _endConnecting();
    final started = PlexConnecting(
      resource,
      (attempt) => _reach(attempt, grace),
      verifiesToken: verifyToken,
      timeout: timeout,
    );
    if (outer == null) {
      _state.connecting = started;
    } else {
      // Called by the renewer of the attempt in progress, which goes on
      // with the answer: part of it, and ended with it.
      outer.token.register(started.token.cancel);
    }
    return started.join(caller);
  }

  /// Ends the [connectToResource] in progress, if any.
  void _endConnecting() {
    final running = _state.connecting;
    _state.connecting = null;
    running?.token.cancel();
  }

  /// The work of [connectToResource]: finds a connection, tries the token
  /// and only then moves the client.
  Future<PlexServerConnection> _reach(
    PlexConnecting attempt,
    Duration? grace,
  ) async {
    final resource = attempt.resource;
    if (resource.accessToken.isEmpty && !resource.owned) {
      throw PlexException(
        'plex.tv gave no token for "${resource.name}", a server of someone '
        'else: read the resources again',
        type: PlexErrorType.auth,
      );
    }
    final http = PlexConnection.scoped(_http, attempt.token);
    try {
      final picked = await PlexAccountApi(
        http,
        state: _state,
      ).findConnection(resource, timeout: attempt.timeout, grace: grace);
      if (picked == null) {
        throw PlexException(
          'No connection of "${resource.name}" answered within '
          '${attempt.timeout}',
          type: PlexErrorType.connection,
        );
      }
      // Without a token of its own the server gets the account's, and not
      // the one of the server the client is on.
      final given = resource.accessToken.isEmpty
          ? _state.accountToken
          : resource.accessToken;
      final tried = given ?? _http.token;
      final (:renewed, :fallback) = attempt.verifiesToken
          ? await _acceptedToken(http, attempt, picked, tried)
          : (renewed: tried, fallback: null);
      attempt.check();
      if (identical(_state.connecting, attempt)) _state.connecting = null;
      _connect(
        picked.uri,
        given,
        picked,
        accepted: renewed == tried ? null : renewed,
      );
      if (fallback != null) {
        // The refused token is still good for plex.tv, which has just
        // answered it.
        _state.accountToken ??= _http.token;
        _moveToken(fallback);
      }
      return picked;
    } finally {
      if (identical(_state.connecting, attempt)) _state.connecting = null;
    }
  }

  /// The token the server at [picked] accepts: [token] or what the
  /// [tokenRenewer] makes of it, `renewed`; or, when that is refused, the
  /// one plex.tv lists for the server, `fallback`. Changes nothing on the
  /// client.
  Future<({String? renewed, String? fallback})> _acceptedToken(
    PlexConnection http,
    PlexConnecting attempt,
    PlexServerConnection picked,
    String? token,
  ) async {
    // The connection the client may move to. Its renewal is its own, so
    // that it never waits for, and takes, the token renewed for a request
    // of the client's user.
    final candidate = attempt.candidate = PlexConnection.apart(
      http,
      attempt.token,
      baseUrl: picked.uri,
      token: token,
    );
    try {
      await candidate.request<Object>('/');
    } on PlexException catch (e) {
      if (e.statusCode != 401) rethrow;
      // With no token of its own the client asks plex.tv with the one
      // under test.
      final state = accountToken == null
          ? (PlexSessionState()..accountToken = candidate.token)
          : _state;
      final fallback = await PlexAccountApi(
        http,
        state: state,
      ).serverTokenFromDevices(attempt.resource.clientIdentifier);
      final renewed = candidate.token;
      if (fallback == null || fallback == renewed) rethrow;
      candidate.token = fallback;
      await candidate.request<Object>('/');
      return (renewed: renewed, fallback: candidate.token);
    }
    return (renewed: candidate.token, fallback: null);
  }

  /// Clear the server token, the account token and any JWT session while
  /// keeping the base URL, so the client stays pointed at the same PMS but
  /// unauthenticated.
  ///
  /// A [connectToResource] still in progress ends with
  /// [PlexErrorType.cancelled].
  ///
  /// Mirrors `JellyfinClient.clearSession()`.
  void clearSession() {
    _state.signIn = Object();
    _endConnecting();
    _http.token = null;
    _state.accountToken = null;
    if (_state.jwt != null) _http.renewal.renewer = null;
    _state.jwt = null;
  }

  /// Drop the tokens and the base URL. A [connectToResource] still in
  /// progress ends with [PlexErrorType.cancelled].
  void disconnect() {
    clearSession();
    _http.baseUrl = null;
    _state.connection = null;
  }

  /// Closes the HTTP client this client created. Requests made afterwards
  /// — through this client or any [withCancelToken] view — fail with
  /// [PlexErrorType.state]. Does nothing to an injected `httpClient`.
  ///
  /// Also closes the notification WebSocket and event source, if open or
  /// still connecting: their streams end, and neither opens again. The closes are not awaited; use
  /// `notifications.closeWebSocket()` / `closeEventSource()` to wait. A
  /// [connectToResource] still in progress ends with
  /// [PlexErrorType.cancelled].
  void close() {
    _endConnecting();
    unawaited(notifications.closeWebSocket());
    unawaited(notifications.closeEventSource());
    _http.close();
  }

  /// Escape hatch: issue an arbitrary request through the same HTTP client
  /// and headers as the sub-APIs.
  ///
  /// Use this for endpoints not yet covered by the typed sub-APIs (e.g.
  /// `/music/:/transcode/universal/decision`, custom HLS variants, …).
  /// Throws [PlexException] on failure (same as every other call).
  ///
  /// Prefer the typed sub-APIs when one fits — they handle envelope
  /// unwrapping and DTO parsing for you.
  ///
  /// A GET joins an identical one in flight unless [coalesce] is `false`
  /// (or the client was built with `coalesceGets: false`). Pass `false`
  /// for a GET that changes state on the server, or whose answer is good
  /// for one use only: it is sent alone, and a GET asked for after it
  /// does not join one from before it.
  Future<PlexResponse<T>> request<T>(
    String path, {
    String method = 'GET',
    Map<String, Object?>? queryParameters,
    Object? data,
    Map<String, String>? extraHeaders,
    bool absoluteUrl = false,
    PlexResponseType? responseType,
    PlexCancelToken? cancelToken,
    bool coalesce = true,
  }) => _http.request<T>(
    path,
    method: method,
    queryParameters: queryParameters,
    data: data,
    extraHeaders: extraHeaders,
    absoluteUrl: absoluteUrl,
    responseType: responseType,
    cancelToken: cancelToken,
    coalesce: coalesce,
  );

  /// Convenience for byte GETs (artwork, small files). The whole body is
  /// held in memory; use [requestStream] for media downloads.
  Future<PlexResponse<Uint8List>> requestBytes(
    String url, {
    Map<String, Object?>? queryParameters,
    bool absoluteUrl = true,
    PlexCancelToken? cancelToken,
  }) => _http.requestBytes(
    url,
    queryParameters: queryParameters,
    absoluteUrl: absoluteUrl,
    cancelToken: cancelToken,
  );

  /// Streams a GET body as it arrives — for downloads, so a whole track
  /// never sits in memory. Write [PlexStreamedResponse.stream] to a file
  /// sink; cancelling the subscription closes the connection.
  ///
  /// A pause in the body longer than the receive timeout fails the stream
  /// unless [stallTimeout] is `false`.
  Future<PlexStreamedResponse> requestStream(
    String url, {
    Map<String, Object?>? queryParameters,
    Map<String, String>? extraHeaders,
    bool absoluteUrl = true,
    bool stallTimeout = true,
    PlexCancelToken? cancelToken,
  }) => _http.requestStream(
    url,
    queryParameters: queryParameters,
    extraHeaders: extraHeaders,
    absoluteUrl: absoluteUrl,
    stallTimeout: stallTimeout,
    cancelToken: cancelToken,
  );

  // ─── Lightweight method aliases ────────────────────────────────────
  //
  // Prefer the typed sub-APIs (account, library, …) when possible — these
  // are the escape hatch for endpoints not yet covered.

  /// Issue a `GET` via [request].
  Future<PlexResponse<T>> get<T>(
    String path, {
    Map<String, Object?>? queryParameters,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
  }) => request<T>(
    path,
    queryParameters: queryParameters,
    extraHeaders: extraHeaders,
    cancelToken: cancelToken,
  );

  /// Issue a `POST` via [request].
  Future<PlexResponse<T>> post<T>(
    String path, {
    Object? data,
    Map<String, Object?>? queryParameters,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
  }) => request<T>(
    path,
    method: 'POST',
    data: data,
    queryParameters: queryParameters,
    extraHeaders: extraHeaders,
    cancelToken: cancelToken,
  );

  /// Issue a `PUT` via [request].
  Future<PlexResponse<T>> put<T>(
    String path, {
    Object? data,
    Map<String, Object?>? queryParameters,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
  }) => request<T>(
    path,
    method: 'PUT',
    data: data,
    queryParameters: queryParameters,
    extraHeaders: extraHeaders,
    cancelToken: cancelToken,
  );

  /// Issue a `DELETE` via [request].
  Future<PlexResponse<T>> delete<T>(
    String path, {
    Map<String, Object?>? queryParameters,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
  }) => request<T>(
    path,
    method: 'DELETE',
    queryParameters: queryParameters,
    extraHeaders: extraHeaders,
    cancelToken: cancelToken,
  );
}
