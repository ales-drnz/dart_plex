// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The way from a client to its connection's session, for code of this
/// package outside the client class. Not exported.
library;

import 'plex_client.dart';
import 'plex_connection.dart';

final Expando<PlexConnection> _connections = Expando();

/// Notes that [client] sends through [connection].
void registerConnection(PlexClient client, PlexConnection connection) =>
    _connections[client] = connection;

/// Something that differs once the user of [client] has changed, and not
/// when a token was renewed: the [PlexConnection.session].
/// `null` for an app's stand-in for the client, which has no connection.
Object? sessionOf(PlexClient client) => _connections[client]?.session;
