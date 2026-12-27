// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:meta/meta.dart';

import 'plex_error_type.dart';
import 'plex_exception.dart';
import 'plex_header_value.dart';
import 'plex_token_renewal.dart';
import 'shared/cancel_token.dart';
import 'shared/transport.dart';

/// The connection to one PMS and to plex.tv, shared by every sub-API: the
/// transport, with Plex's headers, hosts and token renewal. Not exported.
///
/// `absoluteUrl` targets a host other than the connected server, as the
/// plex.tv account API does. The token goes only to the connected server
/// and to plex.tv.
final class PlexConnection extends PlexTransport {
  /// Renews the token after a `401` or `498` (plex.tv JWTs).
  final PlexTokenRenewal renewal;

  final _Life _life;

  /// Responses at least this large are decoded — and, for the typed calls,
  /// parsed into models — on a background isolate instead of the caller's.
  ///
  /// Below the threshold the isolate hop costs more than the decode it
  /// saves. In a Flutter app the caller's isolate is the UI thread, so
  /// above it this is the difference between a smooth list and a dropped
  /// frame. Override per client with the `jsonIsolateThreshold` argument.
  ///
  /// Parsing elsewhere is not free for the caller either. The worker
  /// shares the caller's heap, and each of its garbage collections, which
  /// copy the decoded tree while it grows, pauses the caller too: about
  /// 15-30 ms in all for a 16 MB page, against 250 ms to parse it inline.
  /// A page of 100 items, some 170 KB, pauses it for less than a
  /// millisecond. It cuts jank, it does not remove it — fetch pages, not
  /// whole libraries.
  static const int defaultJsonIsolateThreshold = 50 * 1024;

  /// Creates a connection; see [PlexTransport.new].
  PlexConnection({
    required super.credentials,
    super.baseUrl,
    super.httpClient,
    super.connectTimeout,
    super.maxConnectionsPerHost,
    super.coalesceGets,
    super.receiveTimeout,
    super.jsonIsolateThreshold = defaultJsonIsolateThreshold,
    super.retryPolicy,
  }) : renewal = PlexTokenRenewal(),
       _life = _Life();

  /// A view of [parent] whose requests are cancelled by [cancelToken]; see
  /// [PlexTransport.scoped].
  PlexConnection.scoped(PlexConnection super.parent, super.cancelToken)
    : renewal = parent.renewal,
      _life = parent._life,
      super.scoped();

  /// A connection to another server with a session of its own; see
  /// [PlexTransport.apart].
  PlexConnection.apart(
    PlexConnection super.parent,
    super.cancelToken, {
    required super.baseUrl,
    required super.token,
  }) : renewal = PlexTokenRenewal()..renewer = parent.renewal.renewer,
       _life = parent._life,
       super.apart();

  /// Whether a PMS base URL and a token are both set.
  bool get isAuthenticated => baseUrl != null && token != null;

  @override
  void close() {
    _life.closed = true;
    super.close();
  }

  /// Throws a [PlexErrorType.state] [PlexException] after [close], for what
  /// opens a connection without a request of the transport.
  void requireOpen() {
    if (_life.closed) {
      throw const PlexException(
        'PlexClient.close() has been called.',
        type: PlexErrorType.state,
      );
    }
  }

  /// Throw a [PlexErrorType.state] [PlexException] if no PMS base URL has
  /// been configured yet.
  void requireConnected() {
    if (baseUrl == null) {
      throw const PlexException(
        'No PMS connection — call PlexClient.connect() first.',
        type: PlexErrorType.state,
      );
    }
  }

  /// The `X-Plex-*` identity, `Accept: application/json` (PMS answers XML
  /// otherwise) and [token], if any.
  @override
  @protected
  Map<String, String> headersWith(String? token) => {
    ...credentials.toHeaders(),
    'X-Plex-Token': ?token,
  };

  @override
  @protected
  Set<String> get credentialHeaders => const {
    'authorization',
    'x-plex-token',
    'proxy-authorization',
    'cookie',
  };

  @override
  @protected
  List<String> get tokenHosts => const ['plex.tv'];

  /// Not from inside the token renewer, which may ask for the very GET
  /// that waits for it.
  @override
  @protected
  bool get mayJoin => !PlexTokenRenewal.isRenewing;

  @override
  @protected
  void checkHeaders(Map<String, String> headers) {
    for (final MapEntry(:key, :value) in headers.entries) {
      if (key.toLowerCase() == 'x-plex-token') checkToken(value);
    }
  }

  @override
  @protected
  Future<T> Function() guard<T>(
    Uri uri,
    Map<String, String>? extraHeaders,
    PlexCancelToken? cancelToken,
    Future<T> Function() attempt,
  ) {
    // A host that was not sent the token cannot have refused it.
    if (!sendsTokenTo(uri)) return attempt;
    return renewal.guard(
      this,
      extraHeaders,
      attempt,
      cancelToken: cancelToken,
      cancelled: () => PlexTransport.cancelledError(uri),
    );
  }
}

/// What a connection and its views know together: whether it is closed.
final class _Life {
  bool closed = false;
}
