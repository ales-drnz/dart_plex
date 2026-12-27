// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'dart:typed_data';

import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// The client used when none is injected. The browser owns the handshake,
/// so the connect timeout cannot be applied here.
///
/// The browser decides how many connections it opens:
/// [maxConnectionsPerHost] is not used.
http.Client createDefaultClient(
  Duration connectTimeout, {
  int? maxConnectionsPerHost,
}) => BrowserClient();

/// The browser looks after its connections itself.
Future<void> closeIdleConnections(http.Client client) async {}

/// The browser always decompresses bodies itself.
const bool defaultClientLeavesGzip = false;

/// Never called on the web: the browser hands over decompressed bodies.
Uint8List gunzip(Uint8List bytes) =>
    throw UnsupportedError('gzip is handled by the browser');

/// Never called on the web: the browser hands over decompressed bodies.
Stream<List<int>> gunzipStream(Stream<List<int>> body) =>
    throw UnsupportedError('gzip is handled by the browser');

/// The browser reports a failed request as text only: the type never says.
bool? timedOut(Object error) => null;

/// Whether the default client follows redirects by itself, out of the
/// connection's hands. A browser always does: `fetch` can only follow a
/// redirect or fail on it, never hand it back.
const bool followsRedirects = true;

/// Whether [runOffIsolate] really leaves the calling isolate.
const bool canUseIsolates = false;

/// Isolates are not available on the web; runs [computation] in place.
Future<R> runOffIsolate<R>(R Function() computation) async => computation();
