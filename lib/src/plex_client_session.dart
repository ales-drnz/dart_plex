// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The way from a client to its connection's session, for code of this
/// package outside the client class. Not exported.
library;

import 'plex_client.dart';
import 'plex_connection.dart';
import 'plex_error_type.dart';
import 'plex_exception.dart';

final Expando<PlexConnection> _connections = Expando();

/// Notes that [client] sends through [connection].
void registerConnection(PlexClient client, PlexConnection connection) =>
    _connections[client] = connection;

/// Something that differs once the user of [client] has changed, and not
/// when a token was renewed: the [PlexConnection.session].
/// `null` for an app's stand-in for the client, which has no connection.
Object? sessionOf(PlexClient client) => _connections[client]?.session;

/// The user and the server a call began with, for one that sends several
/// requests: the parts of its answer, or of its change, belong together.
final class SameSession {
  final PlexConnection _http;
  final int _session;
  final String? _baseUrl;

  /// Notes the user and the server of [_http] now.
  SameSession(this._http) : _session = _http.session, _baseUrl = _http.baseUrl;

  /// Throws a [PlexErrorType.state] [PlexException] when either has
  /// changed since. To call right before each request.
  void check() {
    if (_http.session == _session && _http.baseUrl == _baseUrl) return;
    throw const PlexException(
      'The user or the server changed before the call was complete',
      type: PlexErrorType.state,
    );
  }
}
