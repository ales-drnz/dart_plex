// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The renewal of a refused token. Plex only, so it lives apart from the
/// transport shared with dart_jellyfin. Not exported.
///
/// @docImport 'plex_client.dart';
library;

import 'dart:async';

import 'package:meta/meta.dart';

import 'plex_connection.dart';
import 'plex_exception.dart';
import 'shared/cancel_token.dart';

/// Renews a refused token; see [PlexClient.tokenRenewer].
///
/// {@category Client and sign-in}
typedef PlexTokenRenewer = Future<String?> Function(String? rejected);

/// Retries a request refused with `401` or `498` once, with the token
/// [renewer] returns. One per connection; its scoped views share it.
@internal
final class PlexTokenRenewal {
  /// Gets the refused token and returns the one to retry with, or `null`.
  PlexTokenRenewer? renewer;

  /// The renewal under way, and the [PlexConnection.session] it is for.
  Future<String?>? _pending;
  int? _pendingSession;

  /// Marks the zone [renewer] runs in: its own requests are never renewed,
  /// so a refusal there cannot wait on the renewal it is part of.
  static final Object _inside = Object();

  /// [attempt], retried once with a renewed token after a `401` or `498`.
  ///
  /// A request that names `X-Plex-Token` in [extraHeaders] (to send
  /// another token, or none) is left alone: the renewer replaces the
  /// connection's token, not that one. So is a request made by the
  /// renewer itself. A request whose user has changed meanwhile is not
  /// sent again, since the new token is another user's, unless it is the
  /// very token that [renewer] answers for the refused one.
  ///
  /// [cancelToken] ends the wait for the renewer with [cancelled]; the
  /// renewal goes on for the requests that share it.
  Future<T> Function() guard<T>(
    PlexConnection connection,
    Map<String, String>? extraHeaders,
    Future<T> Function() attempt, {
    PlexCancelToken? cancelToken,
    required PlexException Function() cancelled,
  }) {
    final explicit =
        extraHeaders?.keys.any((k) => k.toLowerCase() == 'x-plex-token') ??
        false;
    if (explicit || isRenewing) return attempt;
    var renewed = false;
    final session = connection.session;
    return () async {
      final sent = connection.token;
      try {
        return await attempt();
      } on PlexException catch (e) {
        if (renewed || (e.statusCode != 401 && e.statusCode != 498)) rethrow;
        final bool fresh;
        try {
          fresh = await _unlessCancelled(
            _renew(connection, sent, session),
            cancelToken,
          );
        } on Object catch (renewError) {
          if (cancelToken?.isCancelled ?? false) throw cancelled();
          // The refusal is what the caller asked about; why it could not
          // be renewed rides along as its cause.
          throw PlexException(
            e.message,
            type: e.type,
            statusCode: e.statusCode,
            path: e.path,
            cause: renewError,
            stackTrace: e.stackTrace,
            retryAfter: e.retryAfter,
            body: e.body,
          );
        }
        if (cancelToken?.isCancelled ?? false) throw cancelled();
        if (!fresh) rethrow;
        renewed = true;
        return attempt();
      }
    };
  }

  /// [renewal], or `false` as soon as [token] is cancelled.
  static Future<bool> _unlessCancelled(
    Future<bool> renewal,
    PlexCancelToken? token,
  ) async {
    if (token == null) return renewal;
    final cancelled = Completer<bool>();
    if (token.isCancelled) cancelled.complete(false);
    final unregister = token.register(() => cancelled.complete(false));
    try {
      return await Future.any([renewal, cancelled.future]);
    } finally {
      unregister();
    }
  }

  /// Whether this code runs inside a renewer called by [guard]: its
  /// requests are not renewed, and not joined to others in flight.
  static bool get isRenewing => Zone.current[_inside] != null;

  /// The connection whose token the renewer this code runs inside is
  /// renewing. `null` outside a renewer, once it has answered (what it
  /// started may still run), and when the user has changed meanwhile.
  static PlexConnection? get renewing {
    final run = Zone.current[_inside];
    return run is _Run && run.running && run.connection.session == run.session
        ? run.connection
        : null;
  }

  /// Asks [renewer] for a token to replace [rejected], refused under
  /// [session]; true when [connection] holds one to retry with. Throws
  /// what [renewer] throws.
  Future<bool> _renew(
    PlexConnection connection,
    String? rejected,
    int session,
  ) async {
    final renew = renewer;
    if (renew == null) return false;
    final sameUser = connection.session == session;
    if (sameUser && connection.token != rejected) return true;
    var pending = _pendingSession == session ? _pending : null;
    if (pending == null) {
      if (!sameUser) return false;
      final run = _Run(connection, session);
      late final Future<String?> started;
      started = runZoned(() => renew(rejected), zoneValues: {_inside: run})
          .whenComplete(() {
            run.running = false;
            if (identical(_pending, started)) _pending = null;
          });
      _pending = pending = started;
      _pendingSession = session;
    }
    final fresh = await pending;
    if (fresh == null || fresh == rejected) return false;
    if (connection.session != session) return connection.token == fresh;
    if (connection.token == rejected) connection.renewToken(fresh);
    return true;
  }
}

/// One call of the renewer, for the code that runs inside it.
final class _Run {
  final PlexConnection connection;
  final int session;
  bool running = true;
  _Run(this.connection, this.session);
}
