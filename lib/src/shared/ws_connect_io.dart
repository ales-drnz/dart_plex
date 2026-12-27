// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:io';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Opens the notifications WebSocket on `dart:io`.
///
/// [connectTimeout] bounds the handshake: past it the attempt is aborted
/// and `ready` fails with a [TimeoutException]. A timeout on `ready`
/// alone left the TCP connect to an address that never answers running
/// for the system's own limit, about two minutes, holding a socket and
/// keeping the isolate alive after `close()`.
///
/// No ping interval: PMS answers only the first ping of a connection, so
/// `dart:io` would close a healthy socket on the second.
WebSocketChannel connectNotificationsSocket(
  Uri uri, {
  Duration? connectTimeout,
}) {
  final client = HttpClient()..connectionTimeout = connectTimeout;
  var socket = WebSocket.connect(uri.toString(), customClient: client).then((
    webSocket,
  ) {
    // The upgraded socket is detached: the client holds nothing more.
    client.close();
    return webSocket;
  });
  if (connectTimeout != null) {
    socket = socket.timeout(
      connectTimeout,
      onTimeout: () {
        client.close(force: true);
        throw TimeoutException('WebSocket handshake', connectTimeout);
      },
    );
  }
  return _Channel(socket, client);
}

/// The channel of a socket that [_client] opens. Closing it while the
/// handshake is still under way also ends the TCP connection.
class _Channel extends IOWebSocketChannel {
  final HttpClient _client;

  _Channel(super.webSocket, this._client);

  @override
  WebSocketSink get sink => _Sink(super.sink, _client);
}

class _Sink implements WebSocketSink {
  final WebSocketSink _sink;
  final HttpClient _client;

  _Sink(this._sink, this._client);

  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) {
    // Once the socket is open the client no longer holds it.
    _client.close(force: true);
    return _sink.close(closeCode, closeReason);
  }

  @override
  void add(dynamic data) => _sink.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _sink.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<dynamic> stream) => _sink.addStream(stream);

  @override
  Future<dynamic> get done => _sink.done;
}
