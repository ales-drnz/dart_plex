// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The way from a client to its connection's session, for code of this
/// package outside the client class. Not exported.
library;

import '../plex_client.dart';
import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';

final Expando<PlexConnection> _connections = Expando();

/// Notes that [client] sends through [connection].
void registerConnection(PlexClient client, PlexConnection connection) =>
    _connections[client] = connection;

/// Something that differs once the user of [client] has changed: the
/// [PlexConnection.session]. `null` for an app's stand-in for the
/// client, which has no connection.
Object? sessionOf(PlexClient client) => _connections[client]?.session;

/// For a call that takes several requests: a check to run right before
/// each of them. It throws a [PlexErrorType.state] error once
/// [connection] has another user or another server than now.
void Function() sameSession(PlexConnection connection) {
  final session = connection.session;
  final server = connection.baseUrl;
  return () {
    if (connection.session == session && connection.baseUrl == server) return;
    throw const PlexException(
      'The user or the server changed before the call was complete. What '
      'was already sent stays done.',
      type: PlexErrorType.state,
    );
  };
}
