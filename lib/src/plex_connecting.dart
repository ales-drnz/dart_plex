// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'plex_client.dart';
library;

import 'dart:async';

import 'package:meta/meta.dart';

import 'plex_connection.dart';
import 'plex_error_type.dart';
import 'plex_exception.dart';
import 'plex_models.dart';
import 'transport/plex_cancel_token.dart';

/// One attempt of [PlexClient.connectToResource] in progress, and every
/// caller that waits for it. Not exported.
///
/// It runs under a [token] of its own: cancelled when another connection
/// takes its place, or once every caller has cancelled.
@internal
final class PlexConnecting {
  /// The server being connected.
  final PlexResource resource;

  /// Whether the token is tried on the server.
  final bool verifiesToken;

  /// How long a connection may take to answer.
  final Duration timeout;

  /// Ends the attempt. Every caller still waiting gets a
  /// [PlexErrorType.cancelled] error at once.
  final PlexCancelToken token = PlexCancelToken();

  /// The connection the token is tried on, once it has got that far.
  PlexConnection? candidate;

  late final Future<PlexServerConnection> _result;
  int _waiting = 0;

  /// Starts [connect], which must check [token] after every wait and
  /// before it changes the client.
  PlexConnecting(
    this.resource,
    Future<PlexServerConnection> Function(PlexConnecting attempt) connect, {
    required this.verifiesToken,
    required this.timeout,
  }) {
    _result = connect(this);
    // Every caller listens through its own completer; this keeps an error
    // that no caller waits for any more from going unhandled.
    _result.ignore();
  }

  /// Whether this attempt does what a call for [other] asks: the same
  /// server at the same addresses, with the same token and [timeout].
  bool serves(
    PlexResource other, {
    required bool verifyToken,
    required Duration timeout,
  }) =>
      !token.isCancelled &&
      verifyToken == verifiesToken &&
      timeout == this.timeout &&
      (identical(other, resource) ||
          other.clientIdentifier.isNotEmpty &&
              other.clientIdentifier == resource.clientIdentifier &&
              other.accessToken == resource.accessToken &&
              _addresses(other) == _addresses(resource));

  static String _addresses(PlexResource resource) =>
      ([for (final c in resource.connections) c.uri]..sort()).join(' ');

  /// Throws the [PlexErrorType.cancelled] error once [token] is cancelled.
  void check() {
    if (token.isCancelled) throw _cancelled();
  }

  /// The result for one more caller, who cancels through [callerToken].
  Future<PlexServerConnection> join(PlexCancelToken? callerToken) {
    final done = Completer<PlexServerConnection>();
    void Function()? unregisterCaller;
    void Function()? unregisterOwn;
    void end(void Function() complete) {
      if (done.isCompleted) return;
      complete();
      _waiting--;
      unregisterCaller?.call();
      unregisterOwn?.call();
    }

    _waiting++;
    unregisterCaller = callerToken?.register(() {
      end(() => done.completeError(_cancelled(), StackTrace.current));
      if (_waiting == 0) token.cancel();
    });
    unregisterOwn = token.register(
      () => end(() => done.completeError(_cancelled(), StackTrace.current)),
    );
    unawaited(
      _result.then(
        (picked) => end(() => done.complete(picked)),
        onError: (Object e, StackTrace st) =>
            end(() => done.completeError(e, st)),
      ),
    );
    return done.future;
  }

  PlexException _cancelled() => PlexException(
    'Connecting to "${resource.name}" was cancelled',
    type: PlexErrorType.cancelled,
  );
}
