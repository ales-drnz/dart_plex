// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../plex_credentials.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import 'cancel_token.dart';
import 'platform_io.dart'
    if (dart.library.js_interop) 'platform_web.dart'
    as platform;
import 'raw_json.dart';
import 'response.dart';
import 'retry_policy.dart';

/// What a connection and every scoped view of it share (see
/// [PlexTransport.scoped]): the HTTP client, the server URL and the
/// session.
final class _Shared {
  final http.Client client;
  final bool ownsClient;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final int jsonIsolateThreshold;
  final PlexRetryPolicy retryPolicy;

  /// Whether bodies arrive still gzipped, for the connection to inflate
  /// (true only for the default `dart:io` client, see
  /// `platform.createDefaultClient`).
  final bool inflates;

  /// Whether a GET joins an identical one already in flight
  /// ([PlexTransport._joined]).
  final bool coalescesGets;

  /// The GETs in flight that a caller may join, by [PlexTransport._flightKey].
  final Map<String, _InFlight> inFlight = {};
  String? baseUrl;
  String? token;

  /// Counts the changes of user. A request that has to be sent again is
  /// not, when this moved since it was asked for: it would come back with
  /// the answer meant for another user.
  int session = 0;
  bool closed = false;

  _Shared({
    required this.client,
    required this.ownsClient,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.jsonIsolateThreshold,
    required this.inflates,
    required this.retryPolicy,
    required this.coalescesGets,
  });
}

/// The HTTP transport under every sub-API: what
/// this package and its twin do the same way. The connection adds what
/// belongs to the server: its headers, its hosts, its session. Not
/// exported.
///
/// Built on `package:http`, so the app can hand in any [http.Client] — a
/// native one (`cupertino_http`, `cronet_http`) for HTTP/2 and the system
/// proxy, or a `MockClient` in tests.
abstract base class PlexTransport {
  final _Shared _shared;

  /// Client identity sent on every request.
  final PlexCredentials credentials;

  /// Cancels every request issued through this connection that does not
  /// bring its own token. `null` on the root connection.
  final PlexCancelToken? scopeToken;

  // ─── What the server decides ───────────────────────────────────────

  /// The headers of every request, with [token], if any.
  @protected
  Map<String, String> headersWith(String? token);

  /// The headers that name a credential, in lower case: a redirect goes
  /// without them unless [keepsCredentialsOnRedirect].
  @protected
  Set<String> get credentialHeaders;

  /// Hosts that get the token besides the connected server, each with its
  /// subdomains.
  @protected
  List<String> get tokenHosts => const [];

  /// Whether a GET asked for now may join one in flight.
  @protected
  bool get mayJoin => true;

  /// Throws when one of [headers], all that a request is about to send,
  /// cannot be sent.
  @protected
  void checkHeaders(Map<String, String> headers) {}

  /// [attempt], wrapped in what the server asks for when it refuses it.
  @protected
  Future<T> Function() guard<T>(
    Uri uri,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
    Future<T> Function() attempt,
  ) => attempt;

  /// Creates a connection bound to [credentials] and an optional [baseUrl].
  /// The arguments are those of [PlexClient.new].
  ///
  /// The wait for the response headers is bounded by [connectTimeout] and
  /// [receiveTimeout] together: `package:http` does not say when the
  /// connection is up, so the two cannot be told apart there.
  PlexTransport({
    required this.credentials,
    required int jsonIsolateThreshold,
    String? baseUrl,
    http.Client? httpClient,
    Duration connectTimeout = const Duration(seconds: 15),
    int? maxConnectionsPerHost,
    bool coalesceGets = true,
    Duration receiveTimeout = const Duration(seconds: 30),
    PlexRetryPolicy retryPolicy = PlexRetryPolicy.none,
  }) : _shared = _Shared(
         client:
             httpClient ??
             platform.createDefaultClient(
               connectTimeout,
               maxConnectionsPerHost: maxConnectionsPerHost,
             ),
         ownsClient: httpClient == null,
         connectTimeout: connectTimeout,
         receiveTimeout: receiveTimeout,
         jsonIsolateThreshold: jsonIsolateThreshold,
         inflates: httpClient == null && platform.defaultClientLeavesGzip,
         retryPolicy: retryPolicy,
         coalescesGets: coalesceGets,
       ),
       scopeToken = null {
    if (baseUrl != null) this.baseUrl = baseUrl;
  }

  /// A view of [parent] whose requests are cancelled by [cancelToken].
  ///
  /// The view shares [parent]'s client, credentials, base URL and session:
  /// a change on either is seen by both. A token passed to an individual
  /// [request] still wins.
  PlexTransport.scoped(PlexTransport parent, PlexCancelToken cancelToken)
    : _shared = parent._shared,
      credentials = parent.credentials,
      scopeToken = cancelToken;

  /// A connection to another server through the same HTTP client as
  /// [parent], with [baseUrl], [token] and [session] of its own: to try a
  /// server before [parent] moves to it. [cancelToken] cancels its
  /// requests, and closing it leaves [parent] open.
  PlexTransport.apart(
    PlexTransport parent,
    PlexCancelToken cancelToken, {
    required String baseUrl,
    required String? token,
  }) : _shared = _Shared(
         client: parent._shared.client,
         ownsClient: false,
         connectTimeout: parent._shared.connectTimeout,
         receiveTimeout: parent._shared.receiveTimeout,
         jsonIsolateThreshold: parent._shared.jsonIsolateThreshold,
         inflates: parent._shared.inflates,
         retryPolicy: parent._shared.retryPolicy,
         coalescesGets: parent._shared.coalescesGets,
       ),
       credentials = parent.credentials,
       scopeToken = cancelToken {
    this.baseUrl = baseUrl;
    this.token = token;
  }

  /// Effective isolate threshold for this connection. For tests.
  @visibleForTesting
  int get effectiveJsonIsolateThreshold => _shared.jsonIsolateThreshold;

  /// Server root URL without a trailing slash, or `null` if not connected.
  String? get baseUrl => _shared.baseUrl;

  /// Sets the server root URL, stripping a trailing `/` if present.
  ///
  /// Throws a [PlexErrorType.state] [PlexException] for a URL that is
  /// not `http://` or `https://` with a host, or has a `?`, a `#`, or an `@`
  /// after the host: better now than at the first request. A password in it
  /// needs its `/`, `?`, `#` and `@` written as `%2F`, `%3F`, `%23` and `%40`.
  set baseUrl(String? value) {
    if (value == null) {
      _shared.baseUrl = null;
      return;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.isScheme('http') && !uri.isScheme('https')) {
      throw PlexException(
        'The server URL must start with http:// or https://: '
        '${_withoutPassword(value)}',
        type: PlexErrorType.state,
      );
    }
    if (uri.host.isEmpty) {
      throw PlexException(
        'The server URL has no host: ${_withoutPassword(value)}',
        type: PlexErrorType.state,
      );
    }
    if (uri.hasQuery || uri.hasFragment || uri.path.contains('@')) {
      throw PlexException(
        'The server URL cannot have a ?, a #, or an @ after the host. In a '
        'password write / as %2F, ? as %3F, # as %23 and @ as %40: '
        '${_withoutPassword(value)}',
        type: PlexErrorType.state,
      );
    }
    _shared.baseUrl = value.endsWith('/')
        ? value.substring(0, value.length - 1)
        : value;
  }

  /// [url], which may not be one, without what comes before its last `@`:
  /// a password with a `/` in it does not end where a URL's would.
  static String _withoutPassword(String url) => url.replaceFirstMapped(
    RegExp(r'^([a-z][a-z0-9+.-]*://)?.*@', caseSensitive: false, dotAll: true),
    (m) => '${m[1] ?? ''}REDACTED@',
  );

  /// Current access token, or `null` if there is none.
  String? get token => _shared.token;

  /// Sets the token sent on every request.
  set token(String? value) {
    if (value == _shared.token) return;
    _shared.token = value;
    userChanged();
  }

  /// Moves every time the user changes: a request asked for under one
  /// session is not sent again under the next.
  int get session => _shared.session;

  /// Starts another [session].
  @protected
  void userChanged() => _shared.session++;

  /// For a call that takes several requests: a check to run right before
  /// each of them. It throws a [PlexErrorType.state] error once there is
  /// another user or another server than now.
  void Function() sameSession() {
    final session = this.session;
    final server = baseUrl;
    return () {
      if (this.session == session && baseUrl == server) return;
      throw const PlexException(
        'The user or the server changed before the call was complete. What '
        'was already sent stays done.',
        type: PlexErrorType.state,
      );
    };
  }

  /// Replaces [token] with a newer one of the same user, which leaves
  /// [session] as it is.
  void renewToken(String value) => _shared.token = value;

  /// Closes the HTTP client if this connection created it. Requests made
  /// afterwards fail with [PlexErrorType.state].
  void close() {
    if (_shared.closed) return;
    _shared.closed = true;
    if (_shared.ownsClient) _shared.client.close();
  }

  /// Whether a request to [uri] carries the token: only the connected
  /// server (the host and port of [baseUrl], whatever the scheme) and
  /// [tokenHosts] do. A full URL to any other host — artwork on a CDN,
  /// say — goes without, so the token never reaches a third party; a
  /// request that must send it there names it in its `extraHeaders`.
  ///
  /// A redirect is held to the same rule: the connection follows it
  /// itself, and the token goes on only from the server to the server, or
  /// from one of [tokenHosts] to another (see
  /// [keepsCredentialsOnRedirect]). In a browser the redirect is the
  /// browser's to follow, and this does not apply.
  bool sendsTokenTo(Uri uri) => _isTokenHost(uri) || _isServer(uri);

  bool _isTokenHost(Uri uri) {
    final host = uri.host.toLowerCase();
    return tokenHosts.any((t) => host == t || host.endsWith('.$t'));
  }

  bool _isServer(Uri uri) {
    final base = baseUrl == null ? null : Uri.tryParse(baseUrl!);
    return base != null &&
        base.host.toLowerCase() == uri.host.toLowerCase() &&
        base.port == uri.port;
  }

  /// Whether a redirect from [first] to [hop] may carry the credentials
  /// [first] was sent: the same origin always; otherwise only from the
  /// connected server to itself, its default `https` port included when it
  /// was asked on the default `http` one, or among [tokenHosts], and never
  /// from `https` down to `http`.
  @visibleForTesting
  bool keepsCredentialsOnRedirect(Uri first, Uri hop) {
    if (first.scheme == hop.scheme &&
        first.host.toLowerCase() == hop.host.toLowerCase() &&
        first.port == hop.port) {
      return true;
    }
    if (first.scheme == 'https' && hop.scheme != 'https') return false;
    return (_isServer(first) && (_isServer(hop) || _isUpgrade(first, hop))) ||
        (_isTokenHost(first) && _isTokenHost(hop));
  }

  /// Whether [hop] is the host of [first] on the default port of `https`
  /// instead of the default port of `http`: a reverse proxy that sends
  /// everyone to the encrypted address.
  static bool _isUpgrade(Uri first, Uri hop) =>
      first.isScheme('http') &&
      first.port == 80 &&
      hop.isScheme('https') &&
      hop.port == 443 &&
      first.host.toLowerCase() == hop.host.toLowerCase();

  /// The redirects followed for one request, as `dart:io` does.
  static const int _maxRedirects = 5;

  /// Issues an HTTP request relative to [baseUrl] (or absolute when
  /// `absoluteUrl` is `true`) and decodes the body per [responseType].
  ///
  /// Throws a [PlexException] on any failure: transport, timeout,
  /// cancellation, a non-2xx status, or a body that is not a [T].
  ///
  /// A `List` value in [queryParameters] repeats its key once per element
  /// (`ids=a&ids=b`).
  ///
  /// [data] is sent as JSON when it is a `Map`, a `List` of maps or a
  /// `String`, and as raw bytes when it is a `List<int>`.
  ///
  /// A GET joins an identical one in flight (see the constructor's
  /// `coalesceGets`) unless [coalesce] is `false`: for a GET that changes
  /// state on the server, or whose answer is good for one use only, such
  /// as a nonce. Such a GET is sent alone, and, like a write, keeps a GET
  /// asked for after it from joining one from before it and is not sent
  /// again by the retry policy.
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
  }) async {
    final exchange = await _exchange(
      path,
      method: method,
      queryParameters: queryParameters,
      data: data,
      extraHeaders: extraHeaders,
      absoluteUrl: absoluteUrl,
      cancelToken: cancelToken,
      coalesce: coalesce,
    );
    final Object? decoded;
    try {
      decoded = await _decode(exchange, responseType ?? PlexResponseType.json);
    } on FormatException catch (e, st) {
      throw _parseError(e, st, exchange.uri, exchange.statusCode);
    }
    _throwIfCancelled(cancelToken, exchange.uri);
    if (decoded != null && decoded is! T) {
      throw PlexException(
        'Expected a $T body, got ${decoded.runtimeType}',
        type: PlexErrorType.parse,
        statusCode: exchange.statusCode,
        path: exchange.uri.toString(),
      );
    }
    return PlexResponse<T>(
      data: decoded as T?,
      statusCode: exchange.statusCode,
      headers: exchange.shared ? Map.of(exchange.headers) : exchange.headers,
      uri: exchange.uri,
      finalUri: exchange.finalUri,
    );
  }

  /// Like [request], but decodes the JSON body *and* runs [parse] over it —
  /// both on a background isolate when the body is at least
  /// [effectiveJsonIsolateThreshold] bytes.
  ///
  /// [parse] receives the decoded JSON (`null` for an empty body). It runs
  /// on another isolate, so it must not capture anything that cannot be
  /// sent there — pass a static `fromJson` tear-off or a closure over plain
  /// values, never one that reaches the connection or a sub-API.
  Future<R> requestJson<R>(
    String path,
    R Function(Object? json) parse, {
    String method = 'GET',
    Map<String, Object?>? queryParameters,
    Object? data,
    Map<String, String>? extraHeaders,
    bool absoluteUrl = false,
    PlexCancelToken? cancelToken,
    bool coalesce = true,
  }) async {
    final keepRaw = keepRawJson;
    final exchange = await _exchange(
      path,
      method: method,
      queryParameters: queryParameters,
      data: data,
      extraHeaders: extraHeaders,
      absoluteUrl: absoluteUrl,
      cancelToken: cancelToken,
      coalesce: coalesce,
    );
    final bytes = exchange.bytes;
    final gzipped = exchange.gzipped;
    R read() => parseKeeping(keepRaw, () => parse(_jsonOf(bytes, gzipped)));
    final R result;
    try {
      result = _offIsolate(exchange)
          ? await platform.runOffIsolate(read)
          : read();
    } on PlexException {
      rethrow;
      // Whatever else a parser throws — a FormatException, a TypeError from
      // `as Map` on a list, a RangeError — means the body was not what the
      // parser expects: a malformed response, reported as one.
      // ignore: avoid_catching_errors
    } catch (e, st) {
      throw _parseError(e, st, exchange.uri, exchange.statusCode);
    }
    _throwIfCancelled(cancelToken, exchange.uri);
    return result;
  }

  /// Convenience for byte GETs (artwork, small files). The whole body is
  /// held in memory; use [requestStream] for media.
  Future<PlexResponse<Uint8List>> requestBytes(
    String url, {
    Map<String, Object?>? queryParameters,
    bool absoluteUrl = true,
    PlexCancelToken? cancelToken,
  }) => request<Uint8List>(
    url,
    queryParameters: queryParameters,
    absoluteUrl: absoluteUrl,
    responseType: PlexResponseType.bytes,
    cancelToken: cancelToken,
  );

  /// Opens a GET whose body is delivered as it arrives, for downloads.
  ///
  /// The status is checked before this returns: a non-2xx answer throws
  /// like [request]. The returned stream fails with a [PlexException]
  /// on cancellation and, unless [stallTimeout] is `false`, on a pause in
  /// the body longer than the receive timeout. Turn it off for event
  /// streams that may stay quiet for minutes. Time the listener spends
  /// paused does not count as a stall.
  ///
  /// The connection stays open until the stream is listened to and
  /// drained or cancelled: listen to it, or cancel the subscription, even
  /// when the body is not wanted. A cancellation through the token closes
  /// it either way.
  Future<PlexStreamedResponse> requestStream(
    String url, {
    Map<String, Object?>? queryParameters,
    Map<String, String>? extraHeaders,
    bool absoluteUrl = true,
    bool stallTimeout = true,
    PlexCancelToken? cancelToken,
  }) async {
    final uri = _target(url, queryParameters, absoluteUrl: absoluteUrl);
    final opened = await _retrying(
      'GET',
      uri,
      cancelToken,
      extraHeaders,
      () => _open(
        uri,
        method: 'GET',
        data: null,
        extraHeaders: extraHeaders,
        cancelToken: cancelToken,
      ),
    );
    if (!stallTimeout) opened.receiveTimeout = null;
    final res = opened.response;
    final gzipped = _isGzipped(res.headers);
    final body = _guard(opened);
    // Only the default client leaves the header true: another one may have
    // decoded the body already.
    final encoding = res.headers['content-encoding']?.trim().toLowerCase();
    // Asking for `identity` is asking for none.
    final asked =
        extraHeaders?.entries.any(
          (h) =>
              h.key.toLowerCase() == 'accept-encoding' &&
              h.value.trim().toLowerCase() != 'identity',
        ) ??
        false;
    if (_shared.inflates &&
        !gzipped &&
        !asked &&
        const {'br', 'zstd', 'deflate', 'compress'}.contains(encoding)) {
      body.listen(null).cancel().ignore();
      throw _parseError(
        'the body is encoded as "$encoding", which was not asked for',
        StackTrace.current,
        opened.uri,
      );
    }
    return PlexStreamedResponse(
      stream: gzipped
          ? platform
                .gunzipStream(body)
                .handleError(
                  (Object e, StackTrace st) =>
                      throw _parseError(e, st, opened.uri),
                  test: (e) => e is FormatException,
                )
          : body,
      statusCode: res.statusCode,
      headers: res.headers,
      contentLength: gzipped ? null : res.contentLength,
      uri: opened.uri,
      finalUri: opened.finalUri,
    );
  }

  // ─── Internals ─────────────────────────────────────────────────────

  Future<_Exchange> _exchange(
    String path, {
    required String method,
    required Map<String, Object?>? queryParameters,
    required Object? data,
    required Map<String, String>? extraHeaders,
    required bool absoluteUrl,
    required PlexCancelToken? cancelToken,
    bool coalesce = true,
  }) async {
    final uri = _target(path, queryParameters, absoluteUrl: absoluteUrl);
    if (method == 'GET' &&
        coalesce &&
        data == null &&
        _shared.coalescesGets &&
        mayJoin) {
      return _joined(uri, extraHeaders, cancelToken);
    }
    if (method == 'HEAD') {
      return _sendAlone(uri, method, data, extraHeaders, cancelToken);
    }
    // A write, or a GET sent alone, which may change state on the server
    // too: a GET asked for from now on must not get an answer from before
    // it, so the GETs in flight take no one else, now and once it is done.
    _shared.inFlight.clear();
    try {
      return await _sendAlone(
        uri,
        method,
        data,
        extraHeaders,
        cancelToken,
        repeatable: coalesce,
      );
    } finally {
      _shared.inFlight.clear();
    }
  }

  /// [uri] sent under the retry policy, for this caller alone.
  Future<_Exchange> _sendAlone(
    Uri uri,
    String method,
    Object? data,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken, {
    bool repeatable = true,
  }) => _retrying(method, uri, cancelToken, extraHeaders, () async {
    final opened = await _open(
      uri,
      method: method,
      data: data,
      extraHeaders: extraHeaders,
      cancelToken: cancelToken,
    );
    final res = opened.response;
    final bytes = await _readAll(opened);
    return _Exchange(
      opened.uri,
      opened.finalUri,
      res.statusCode,
      res.headers,
      bytes,
      _isGzipped(res.headers),
    );
  }, repeatable: repeatable);

  /// Sends the GET for [uri] once for every caller that asks for it while
  /// it is in flight, with the same headers and token.
  ///
  /// The request runs under a token of its own, cancelled only when every
  /// caller waiting for it has cancelled: a caller that cancels gets its
  /// cancellation at once and leaves the others waiting. The retry policy
  /// runs once, for all of them. Each caller gets the same [_Exchange];
  /// when more than one shared it, [_Exchange.shared] tells [request] to
  /// hand out copies of what a caller could change.
  Future<_Exchange> _joined(
    Uri uri,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
  ) {
    final token = cancelToken ?? scopeToken;
    if (token != null && token.isCancelled) {
      return Future.error(cancelledError(uri));
    }
    final key = _flightKey(uri, extraHeaders);
    var flight = _shared.inFlight[key];
    if (flight == null || flight.token.isCancelled) {
      final own = PlexCancelToken();
      late final _InFlight started;
      started = flight = _InFlight(own, () {
        if (identical(_shared.inFlight[key], started)) {
          _shared.inFlight.remove(key);
        }
      });
      _shared.inFlight[key] = started;
      started.result = _sendAlone(
        uri,
        'GET',
        null,
        extraHeaders,
        own,
      ).whenComplete(started.leave);
      // Every caller listens through its own completer; this keeps an
      // error that no caller waits for any more from going unhandled.
      started.result.ignore();
    }
    return flight.join(token, () => cancelledError(uri));
  }

  /// What makes two GETs the same request: the URL, the headers a caller
  /// added, the token the request will carry and the session it is asked
  /// for in, since one from an earlier session is not sent again.
  String _flightKey(Uri uri, Map<String, String>? extraHeaders) {
    final buffer = StringBuffer()
      ..write(uri)
      ..write('\n')
      ..write(_shared.session)
      ..write('\n')
      ..write(sendsTokenTo(uri) ? _shared.token ?? '' : '');
    if (extraHeaders != null && extraHeaders.isNotEmpty) {
      final names = extraHeaders.keys.toList()..sort();
      for (final name in names) {
        buffer
          ..write('\n')
          ..write(name.toLowerCase())
          ..write(': ')
          ..write(extraHeaders[name]);
      }
    }
    return buffer.toString();
  }

  /// The URI of a request, or a [PlexErrorType.state] [PlexException]
  /// when the client is closed, not connected (for a relative [path]) or
  /// the URL is not one.
  Uri _target(
    String path,
    Map<String, Object?>? queryParameters, {
    required bool absoluteUrl,
  }) {
    requireOpen();
    try {
      return buildUri(absoluteUrl ? path : _resolve(path), queryParameters);
    } on FormatException catch (e, st) {
      throw PlexException(
        'Invalid request URL: ${e.message}',
        type: PlexErrorType.state,
        path: path,
        cause: e,
        stackTrace: st,
      );
    }
  }

  /// Throws a [PlexErrorType.state] [PlexException] after [close]: for
  /// every request, and for what opens a connection of its own.
  void requireOpen() {
    if (_shared.closed) {
      throw const PlexException(
        'PlexClient.close() has been called.',
        type: PlexErrorType.state,
      );
    }
  }

  /// Runs [attempt] under the client's [PlexRetryPolicy], and never again
  /// once the user has changed: the error of the last attempt is thrown.
  /// Without [repeatable] the policy is not asked.
  Future<T> _retrying<T>(
    String method,
    Uri uri,
    PlexCancelToken? cancelToken,
    Map<String, String>? extraHeaders,
    Future<T> Function() attempt, {
    bool repeatable = true,
  }) async {
    final session = _shared.session;
    final token = cancelToken ?? scopeToken;
    // The server may change while a wait or a renewal goes on: this must
    // not go out again, now without the token it was first sent with.
    final withToken = sendsTokenTo(uri);
    PlexException? refused;
    Future<T> once() async {
      final last = refused;
      if (last != null && sendsTokenTo(uri) != withToken) throw last;
      try {
        return await attempt();
      } on PlexException catch (e) {
        refused = e;
        rethrow;
      }
    }

    final guarded = guard(uri, extraHeaders, token, once);
    for (var n = 1; ; n++) {
      try {
        return await guarded();
      } on PlexException catch (e) {
        final wait = repeatable
            ? _shared.retryPolicy.delayAfter(e, attempt: n, method: method)
            : null;
        if (wait == null || _shared.session != session) rethrow;
        if (token != null && token.isCancelled) rethrow;
        final waited = Completer<void>();
        final timer = Timer(wait, waited.complete);
        final unregister = token?.register(() {
          timer.cancel();
          if (!waited.isCompleted) waited.complete();
        });
        await waited.future;
        unregister?.call();
        if (token != null && token.isCancelled) {
          throw cancelledError(uri);
        }
        if (_shared.session != session || sendsTokenTo(uri) != withToken) {
          rethrow;
        }
      }
    }
  }

  /// Sends the request and waits for the response headers. A status other
  /// than 2xx is thrown as its error.
  ///
  /// Follows redirects the way `dart:io` does — a `GET` or `HEAD` on `301`,
  /// `302`, `303`, `307` and `308`, a `POST` on `303` as a `GET`, at most
  /// [_maxRedirects], and an error for any other write — but chooses the
  /// headers of every hop itself: `dart:io` drops `Authorization` on the way
  /// to another origin and copies every other header a caller named. A hop
  /// to another origin loses the credentials unless
  /// [keepsCredentialsOnRedirect]. In a browser the redirect never gets here.
  Future<_Opened> _open(
    Uri uri, {
    required String method,
    required Object? data,
    required Map<String, String>? extraHeaders,
    required PlexCancelToken? cancelToken,
  }) async {
    var at = uri;
    var verb = method;
    var body = data;
    var extra = extraHeaders;
    // Read once: a hop after a change of user goes on as the user who
    // asked.
    var sessionToken = sendsTokenTo(uri) ? _shared.token : null;
    final visited = <Uri>[];
    for (;;) {
      final opened = await _send(
        uri,
        at,
        method: verb,
        data: body,
        extraHeaders: extra,
        sessionToken: sessionToken,
        cancelToken: cancelToken,
      );
      final status = opened.response.statusCode;
      final location = opened.response.headers['location'];
      if (platform.followsRedirects ||
          location == null ||
          !const {301, 302, 303, 307, 308}.contains(status)) {
        if (status >= 200 && status < 300) return opened;
        throw _statusError(verb, opened, await _readAll(opened));
      }
      // The body of a redirect is not wanted, and reading it frees the
      // connection for the next hop.
      await _readAll(opened);
      final Uri next;
      try {
        next = at.resolve(location);
      } on FormatException catch (e, st) {
        throw _redirectError('Invalid redirect location', uri, status, e, st);
      }
      final follows = switch (verb) {
        'GET' || 'HEAD' => true,
        'POST' => status == 303,
        _ => false,
      };
      if (!follows) {
        // Where it leads, but not its query or user info, which can hold
        // a secret.
        final target = Uri(
          scheme: next.scheme,
          host: next.host,
          port: next.hasPort ? next.port : null,
          path: next.path,
        );
        throw _redirectError(
          'HTTP $status: the server redirects this $verb to $target. A '
          'request that writes is not sent again: connect to the address '
          'the server names',
          uri,
          status,
        );
      }
      if (next.scheme != 'http' && next.scheme != 'https') {
        throw _redirectError('Redirect to a ${next.scheme} URL', uri, status);
      }
      if (visited.contains(next)) {
        throw _redirectError('Redirect loop detected', uri, status);
      }
      if (visited.length >= _maxRedirects) {
        throw _redirectError('Redirect limit exceeded', uri, status);
      }
      visited.add(next);
      if (!keepsCredentialsOnRedirect(uri, next) ||
          !keepsCredentialsOnRedirect(at, next)) {
        // For good: a later hop back to the server does not pick the
        // token up again, since another host chose where it leads. An
        // empty value stays: it says "send none", and names no secret.
        sessionToken = null;
        extra = {
          for (final MapEntry(:key, :value) in (extra ?? const {}).entries)
            if (value.isEmpty || !credentialHeaders.contains(key.toLowerCase()))
              key: value,
        };
      }
      if (verb == 'POST') verb = 'GET';
      body = null;
      at = next;
    }
  }

  PlexException _redirectError(
    String message,
    Uri uri,
    int status, [
    Object? cause,
    StackTrace? st,
  ]) => PlexException(
    message,
    statusCode: status,
    path: uri.toString(),
    cause: cause,
    stackTrace: st ?? StackTrace.current,
  );

  /// One hop of [_open]: the request for [uri] sent to [at] (the same
  /// URI, until a redirect).
  Future<_Opened> _send(
    Uri uri,
    Uri at, {
    required String method,
    required Object? data,
    required Map<String, String>? extraHeaders,
    required String? sessionToken,
    required PlexCancelToken? cancelToken,
  }) async {
    requireOpen();
    final token = cancelToken ?? scopeToken;
    if (token != null && token.isCancelled) throw cancelledError(uri);

    final abort = Completer<void>();
    final request = http.AbortableRequest(
      method,
      at,
      abortTrigger: abort.future,
    );
    // Redirects are followed by [_open]; a browser ignores this (it would
    // fail the request instead) and follows them itself.
    if (!platform.followsRedirects) request.followRedirects = false;
    // An empty extra header removes the header (`X-Name: ''`), whatever
    // the case of its name: HTTP header names are case-insensitive.
    final merged = <String, String>{
      ...headersWith(sessionToken),
      if (_shared.inflates) 'Accept-Encoding': 'gzip',
    };
    extraHeaders?.forEach((name, value) {
      final lower = name.toLowerCase();
      merged.removeWhere((key, _) => key.toLowerCase() == lower);
      if (value.isNotEmpty) merged[name] = value;
    });
    checkHeaders(merged);
    request.headers.addAll(merged);
    _encodeBody(request, data);

    final opened = _Opened(uri, at, abort, token, _shared.receiveTimeout);
    final headers = Completer<http.StreamedResponse>();
    void lose(PlexException e) {
      if (headers.isCompleted) return;
      opened.abort();
      headers.completeError(e, e.stackTrace);
    }

    final timer = Timer(
      _shared.connectTimeout + _shared.receiveTimeout,
      () async {
        final e = _timeout('No response within the timeout', uri);
        await platform.closeIdleConnections(_shared.client);
        lose(e);
      },
    );
    final unregister = token?.register(() => lose(cancelledError(uri)));
    try {
      final sent = _shared.client.send(request).then(
        (res) {
          if (headers.isCompleted) {
            // Lost the race to a timeout or a cancellation: drop the body.
            res.stream.listen(null).cancel().ignore();
          } else {
            headers.complete(res);
          }
        },
        onError: (Object e, StackTrace st) =>
            lose(_transportError(e, st, uri, token)),
      );
      unawaited(sent);
    } catch (e, st) {
      lose(_transportError(e, st, uri, token));
    }
    try {
      opened.response = await headers.future;
      return opened;
    } finally {
      timer.cancel();
      unregister?.call();
    }
  }

  /// Reads the whole body of [opened], honouring the inactivity timeout and
  /// the cancel token.
  Future<Uint8List> _readAll(_Opened opened) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in _guard(opened)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  /// The body of [opened] as a stream that fails with a [PlexException]
  /// on a stall, a cancellation or a transport error.
  Stream<List<int>> _guard(_Opened opened) {
    final uri = opened.uri;
    final token = opened.token;
    late final StreamController<List<int>> out;
    StreamSubscription<List<int>>? sub;
    Timer? stall;
    void Function()? unregister;
    var done = false;
    // One timer per body, not one per chunk: a chunk only stamps the time,
    // and the timer checks the stamp when it fires. The clock stops while
    // the listener is paused — a slow consumer is not a stalled server.
    final sinceChunk = Stopwatch();

    void finish() {
      done = true;
      stall?.cancel();
      unregister?.call();
    }

    void fail(PlexException e) {
      if (done) return;
      finish();
      opened.abort();
      // An aborted `IOClient` response closes its socket only once it is
      // listened to: drain it here when nobody has yet.
      (sub?.cancel() ?? opened.response.stream.listen(null).cancel()).ignore();
      if (!out.isClosed) {
        out.addError(e, e.stackTrace);
        unawaited(out.close());
      }
    }

    void arm() {
      final timeout = opened.receiveTimeout;
      if (timeout == null || done) return;
      sinceChunk.start();
      void check() {
        final idle = timeout - sinceChunk.elapsed;
        if (idle <= Duration.zero) {
          final e = _timeout('The body stalled', uri);
          unawaited(
            platform
                .closeIdleConnections(_shared.client)
                .whenComplete(() => fail(e)),
          );
        } else {
          stall = Timer(idle, check);
        }
      }

      stall = Timer(timeout - sinceChunk.elapsed, check);
    }

    out = StreamController<List<int>>(
      onListen: () {
        if (done) return;
        arm();
        sub = opened.response.stream.listen(
          (chunk) {
            sinceChunk.reset();
            out.add(chunk);
          },
          onError: (Object e, StackTrace st) =>
              fail(_transportError(e, st, uri, token)),
          onDone: () {
            finish();
            unawaited(out.close());
          },
        );
      },
      onPause: () {
        stall?.cancel();
        sinceChunk.stop();
        sub?.pause();
      },
      onResume: () {
        sub?.resume();
        arm();
      },
      onCancel: () {
        // Ended already, and its own subscription with it: waiting for that
        // one would keep an error from the caller for as long as the client
        // takes to let go of the body.
        if (done) return null;
        finish();
        opened.abort();
        // Nobody is left to hear that the body failed as it was closed.
        return sub?.cancel().catchError((Object _) {});
      },
    );
    // Wired now, not on listen: a cancellation must also close a body that
    // nobody has listened to yet.
    if (token != null) {
      if (token.isCancelled) {
        fail(cancelledError(uri));
      } else {
        unregister = token.register(() => fail(cancelledError(uri)));
      }
    }
    return out.stream;
  }

  /// Encodes [data] into [request]: raw bytes for a `List<int>`, a form
  /// body for a `Map` when the caller set a form `Content-Type`, JSON
  /// otherwise.
  void _encodeBody(http.Request request, Object? data) {
    if (data == null) return;
    if (data is List<int>) {
      request.bodyBytes = data;
      return;
    }
    final contentType = request.headers.entries
        .where((h) => h.key.toLowerCase() == 'content-type')
        .map((h) => h.value.toLowerCase())
        .firstOrNull;
    if (data is Map &&
        contentType != null &&
        contentType.startsWith('application/x-www-form-urlencoded')) {
      request.bodyBytes = utf8.encode(_encodePairs(data));
      return;
    }
    if (data is Map || data is List || data is String) {
      if (contentType == null) {
        request.headers['Content-Type'] = 'application/json';
      }
      request.bodyBytes = data is String
          ? utf8.encode(data)
          : JsonUtf8Encoder().convert(data);
      return;
    }
    throw PlexException(
      'Cannot send a ${data.runtimeType} body',
      type: PlexErrorType.state,
    );
  }

  Future<Object?> _decode(_Exchange exchange, PlexResponseType type) async {
    final gzipped = exchange.gzipped;
    final raw = exchange.bytes;
    if (type == PlexResponseType.json &&
        _isJson(exchange.headers['content-type'])) {
      Object? read() => _jsonOf(raw, gzipped);
      return _offIsolate(exchange)
          ? await platform.runOffIsolate(read)
          : read();
    }
    final bytes = gzipped ? platform.gunzip(raw) : raw;
    if (type == PlexResponseType.bytes) {
      // A body shared by joined GETs is copied: each caller may change its
      // own. An inflated one is already the caller's.
      return exchange.shared && !gzipped ? Uint8List.fromList(bytes) : bytes;
    }
    if (type == PlexResponseType.json && bytes.isEmpty) return null;
    return utf8.decode(bytes, allowMalformed: true);
  }

  /// Whether [exchange] is big enough to decode on another isolate. A gzip
  /// body is judged by a guess at its inflated size, eight times the
  /// compressed one. Lists compress 8:1 to 16:1, so the guess is low and a
  /// body of up to about 100 KB stays on the caller, where it decodes in
  /// well under a millisecond.
  bool _offIsolate(_Exchange exchange) {
    if (!platform.canUseIsolates) return false;
    final size = exchange.bytes.length * (exchange.gzipped ? 8 : 1);
    return size >= _shared.jsonIsolateThreshold;
  }

  /// Whether the body is still gzipped — only ever true on the default
  /// client, which leaves bodies compressed for this connection to inflate.
  bool _isGzipped(Map<String, String> headers) =>
      _shared.inflates &&
      (headers['content-encoding']?.toLowerCase().contains('gzip') ?? false);

  String _resolve(String path) {
    final base = baseUrl;
    if (base == null) {
      throw const PlexException(
        'PlexClient.connect() has not been called — no base URL is set.',
        type: PlexErrorType.state,
      );
    }
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (!path.startsWith('/')) return '$base/$path';
    return '$base$path';
  }

  static bool _isJson(String? contentType) {
    if (contentType == null) return false;
    final mime = contentType.split(';').first.trim().toLowerCase();
    return mime == 'application/json' ||
        mime == 'text/json' ||
        mime.endsWith('+json');
  }

  static bool _isHtml(String? contentType) =>
      contentType != null &&
      contentType.trimLeft().toLowerCase().startsWith('text/html');

  PlexException _statusError(String method, _Opened opened, Uint8List raw) {
    final http.StreamedResponse(:statusCode, :reasonPhrase, :headers) =
        opened.response;
    final bytes = _isGzipped(headers) ? _tryGunzip(raw) : raw;
    final body = utf8.decode(bytes, allowMalformed: true);
    final reason = reasonPhrase == null || reasonPhrase.isEmpty
        ? ''
        : ' $reasonPhrase';
    // An HTML page says nothing the status does not; it stays in `body`.
    final text = bytes.isEmpty || _isHtml(headers['content-type'])
        ? ''
        : ': ${utf8.decode(bytes.take(512).toList(), allowMalformed: true)}';
    final hint =
        statusCode == 401 &&
            (token ?? '').isEmpty &&
            method == 'GET' &&
            _isServer(opened.uri)
        ? '. The client has no token: sign in, or give it one, first'
        : '';
    return PlexException(
      'HTTP $statusCode$reason$text$hint',
      type: PlexErrorType.fromHttpStatus(statusCode),
      statusCode: statusCode,
      path: opened.uri.toString(),
      retryAfter: _retryAfter(headers['retry-after']),
      body: bytes.isEmpty ? null : body,
    );
  }

  /// `Retry-After` in seconds; `null` when absent or not a number (the
  /// HTTP-date form is not read — neither server sends it). Clamped to
  /// `[0, 1 day]` so an absurd value cannot overflow [Duration].
  static Duration? _retryAfter(String? value) {
    final seconds = value == null ? null : int.tryParse(value.trim());
    if (seconds == null) return null;
    return Duration(seconds: seconds.clamp(0, _maxRetryAfterSeconds));
  }

  static const int _maxRetryAfterSeconds = 24 * 60 * 60;

  /// Inflates an error body for its message; the raw bytes when it is not
  /// really gzip, so a lying header cannot hide the status.
  static Uint8List _tryGunzip(Uint8List bytes) {
    try {
      return platform.gunzip(bytes);
    } on FormatException {
      return bytes;
    }
  }

  PlexException _transportError(
    Object e,
    StackTrace st,
    Uri uri,
    PlexCancelToken? token,
  ) {
    if (e is PlexException) return e;
    if (e is http.RequestAbortedException || (token?.isCancelled ?? false)) {
      return cancelledError(uri);
    }
    if (_shared.closed) {
      return PlexException(
        'PlexClient.close() was called while the request was in flight.',
        type: PlexErrorType.state,
        path: uri.toString(),
        cause: e,
        stackTrace: st,
      );
    }
    if (e is TimeoutException) return _timeout('$e', uri, e, st);
    final text = '$e';
    // By type where the platform can tell; by the wording otherwise
    // (`package:http` wraps a `dart:io` `HttpException` into a bare
    // `ClientException`, and a browser reports only text). A redirect
    // loop is an answer, not a lost connection: not retried.
    final type = switch (platform.timedOut(e)) {
      true => PlexErrorType.timeout,
      false => PlexErrorType.connection,
      null when text.contains('timed out') => PlexErrorType.timeout,
      null when e is http.ClientException && text.contains('Redirect') =>
        PlexErrorType.unknown,
      null when e is http.ClientException => PlexErrorType.connection,
      null => PlexErrorType.unknown,
    };
    return PlexException(
      text,
      type: type,
      path: uri.toString(),
      cause: e,
      stackTrace: st,
    );
  }

  PlexException _parseError(
    Object e,
    StackTrace st,
    Uri uri, [
    int? statusCode,
  ]) => PlexException(
    'Could not decode the response: $e',
    type: PlexErrorType.parse,
    statusCode: statusCode,
    path: uri.toString(),
    cause: e,
    stackTrace: st,
  );

  static PlexException _timeout(
    String message,
    Uri uri, [
    Object? cause,
    StackTrace? st,
  ]) => PlexException(
    message,
    type: PlexErrorType.timeout,
    path: uri.toString(),
    cause: cause,
    stackTrace: st ?? StackTrace.current,
  );

  /// Throws a cancellation when the token for this request was cancelled
  /// while its body was being decoded.
  void _throwIfCancelled(PlexCancelToken? cancelToken, Uri uri) {
    final token = cancelToken ?? scopeToken;
    if (token != null && token.isCancelled) throw cancelledError(uri);
  }

  /// The error of a cancelled request for [uri].
  @protected
  static PlexException cancelledError(Uri uri) => PlexException(
    'Request cancelled',
    type: PlexErrorType.cancelled,
    path: uri.toString(),
  );
}

/// Appends [queryParameters] to [url]: keys and values are form-encoded
/// (a space is `+`), a list repeats its key once per element, a `null`
/// value sends the bare key, and a map nests as `key[sub]=value`.
@visibleForTesting
Uri buildUri(String url, Map<String, Object?>? queryParameters) {
  final qp = queryParameters;
  if (qp == null || qp.isEmpty) return Uri.parse(url).normalizePath();
  final query = _encodePairs(qp);
  if (query.isEmpty) return Uri.parse(url).normalizePath();
  final sep = url.contains('?') ? '&' : '?';
  return Uri.parse('$url$sep$query').normalizePath();
}

/// `k=v&k2=v2`, every key and value form-encoded: a query string, or a
/// form body. A top-level list repeats its key; a nested map or list is
/// written `key[sub]` or `key[index]`.
String _encodePairs(Map<Object?, Object?> map) {
  final parts = <String>[];
  void add(String key, Object? value, {required bool top}) {
    if (value is Map) {
      value.forEach((k, v) => add('$key[$k]', v, top: false));
    } else if (value is Iterable) {
      var i = 0;
      for (final e in value) {
        add(top ? key : '$key[${i++}]', e, top: false);
      }
    } else if (value == null) {
      parts.add(Uri.encodeQueryComponent(key));
    } else {
      parts.add(
        '${Uri.encodeQueryComponent(key)}='
        '${Uri.encodeQueryComponent('$value')}',
      );
    }
  }

  map.forEach((k, v) => add('$k', v, top: true));
  return parts.join('&');
}

/// Decodes a JSON body, [gzipped] or not; `null` when empty. Top-level so
/// it can run on another isolate.
///
/// The fused UTF-8 + JSON decoder parses straight from the bytes, without
/// first building the whole body as a `String`: about half the time of
/// `jsonDecode(utf8.decode(bytes))` on a 1.5 MB list page.
Object? _jsonOf(Uint8List body, bool gzipped) {
  final bytes = gzipped ? platform.gunzip(body) : body;
  return bytes.isEmpty ? null : _utf8Json.convert(bytes);
}

final Converter<List<int>, Object?> _utf8Json = const Utf8Decoder().fuse(
  const JsonDecoder(),
);

/// A request whose headers have arrived.
final class _Opened {
  final Uri uri;
  final Completer<void> _abort;
  final PlexCancelToken? token;
  Duration? receiveTimeout;
  late http.StreamedResponse response;

  /// The hop of [uri] this answers.
  final Uri _at;

  _Opened(this.uri, this._at, this._abort, this.token, this.receiveTimeout);

  /// The address that answered. A client that follows redirects itself, as
  /// a browser does, names it on the response.
  Uri get finalUri => switch (response) {
    http.BaseResponseWithUrl(:final url) => url,
    _ => _at,
  };

  void abort() {
    if (!_abort.isCompleted) _abort.complete();
  }
}

/// A finished request with its whole body.
final class _Exchange {
  final Uri uri;
  final Uri finalUri;
  final int statusCode;
  final Map<String, String> headers;

  /// The body as received: still gzipped when [gzipped].
  final Uint8List bytes;
  final bool gzipped;

  /// Whether more than one caller got this exchange ([PlexTransport._joined]).
  final bool shared;

  _Exchange(
    this.uri,
    this.finalUri,
    this.statusCode,
    this.headers,
    this.bytes,
    this.gzipped, {
    this.shared = false,
  });

  /// This exchange, marked as handed to more than one caller.
  _Exchange asShared() => _Exchange(
    uri,
    finalUri,
    statusCode,
    headers,
    bytes,
    gzipped,
    shared: true,
  );
}

/// A GET in flight and the callers waiting for it
/// ([PlexTransport._joined]).
final class _InFlight {
  /// Cancels the request itself, once no caller waits for it.
  final PlexCancelToken token;

  /// Takes this request out of the table, so that a later GET goes out on
  /// its own.
  final void Function() leave;

  late final Future<_Exchange> result;

  /// Callers still waiting, and callers that joined in all.
  int _waiting = 0;
  int _joined = 0;

  _InFlight(this.token, this.leave);

  /// The result for one more caller, who cancels through [callerToken].
  Future<_Exchange> join(
    PlexCancelToken? callerToken,
    PlexException Function() cancelled,
  ) {
    _waiting++;
    _joined++;
    final done = Completer<_Exchange>();
    final unregister = callerToken?.register(() {
      if (done.isCompleted) return;
      done.completeError(cancelled());
      if (--_waiting == 0) {
        leave();
        token.cancel();
      }
    });
    unawaited(
      result.then(
        (exchange) {
          unregister?.call();
          if (done.isCompleted) return;
          done.complete(_joined > 1 ? exchange.asShared() : exchange);
        },
        onError: (Object e, StackTrace st) {
          unregister?.call();
          if (!done.isCompleted) done.completeError(e, st);
        },
      ),
    );
    return done.future;
  }
}
