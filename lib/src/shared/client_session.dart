// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The way from a client to its connection's session, for code of this
/// package outside the client class. Not exported.
library;

import '../plex_connection.dart';
import 'cancel_token.dart';

final Expando<PlexConnection> _connections = Expando();

/// Notes that [client] sends through [connection].
void registerConnection(Object client, PlexConnection connection) =>
    _connections[client] = connection;

/// Something that differs once the user of [client] has changed: the
/// [PlexConnection.session]. `null` for an app's stand-in for the
/// client, which has no connection.
Object? sessionOf(Object client) => _connections[client]?.session;

/// Whether a call of [client] with [cancelToken] has been cancelled: by that
/// token, or by the one of the view that [client] is.
bool isCancelled(Object client, PlexCancelToken? cancelToken) =>
    (cancelToken ?? _connections[client]?.scopeToken)?.isCancelled ?? false;
