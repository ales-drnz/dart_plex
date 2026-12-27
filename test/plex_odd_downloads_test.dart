@TestOn('vm')
library;

import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/io.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  late Directory dir;
  late PlexClient client;
  late void Function(HttpResponse res) answer;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('odd_downloads');
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      answer(req.response);
      await req.response.close();
    });
    client =
        PlexClient(
            credentials: const PlexCredentials(
              clientIdentifier: 'a',
              product: 'b',
              version: '1',
              device: 'd',
              deviceName: 'c',
              platform: 'l',
            ),
            maxConnectionsPerHost: 1,
          )
          ..connect('http://127.0.0.1:${server.port}')
          ..setToken('t');
  });
  tearDown(() async {
    client.close();
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('a body in an encoding nobody asked for is not saved as the file', () {
    answer = (res) {
      res.headers.set('content-encoding', 'br');
      res.add([0x0b, 3, 0x80, 1]);
    };
    expect(
      client.downloadToFile(
        'http://127.0.0.1:${server.port}/f',
        '${dir.path}/f',
      ),
      throwsA(isA<PlexException>()),
    );
  });

  test('a range nobody asked for is not saved as the whole file', () {
    answer = (res) {
      res.statusCode = 206;
      res.headers.set('content-range', 'bytes 0-3/100');
      res.add([1, 2, 3, 4]);
    };
    expect(
      client.downloadToFile(
        'http://127.0.0.1:${server.port}/f',
        '${dir.path}/f',
      ),
      throwsA(isA<PlexException>()),
    );
  });

  test('nor one that starts later, of a size the server does not know', () {
    answer = (res) {
      res.statusCode = 206;
      res.headers.set('content-range', 'bytes 6-9/*');
      res.add([7, 8, 9, 10]);
    };
    expect(
      client.downloadToFile(
        'http://127.0.0.1:${server.port}/f',
        '${dir.path}/f',
      ),
      throwsA(isA<PlexException>()),
    );
  });

  test('an encoding the app asks for itself comes as it is', () async {
    answer = (res) {
      res.headers.set('content-encoding', 'br');
      res.add([0x0b, 3, 0x80, 1]);
    };
    final res = await client.requestStream(
      'http://127.0.0.1:${server.port}/f',
      extraHeaders: {'accept-encoding': 'br'},
    );
    expect(await res.stream.expand((c) => c).toList(), [0x0b, 3, 0x80, 1]);
  });

  test('a resumable download does not save another encoding either', () {
    answer = (res) {
      res.headers.set('content-encoding', 'br');
      res.add([0x0b, 3, 0x80, 1]);
    };
    expect(
      client.downloadToFile(
        'http://127.0.0.1:${server.port}/f',
        '${dir.path}/f',
        resume: true,
      ),
      throwsA(isA<PlexException>()),
    );
  });

  test('a Content-Encoding that names no encoding is no obstacle', () async {
    answer = (res) {
      res.headers.set('content-encoding', 'utf-8');
      res.add([1, 2, 3, 4]);
    };
    final res = await client.requestStream('http://127.0.0.1:${server.port}/f');
    expect(await res.stream.expand((c) => c).toList(), [1, 2, 3, 4]);
  });
}
