// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// `downloadToFile(resume:)` and `progressInterval` against a local server
/// that honours `Range` and `If-Range`, and can drop a connection halfway.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/io.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  late HttpServer server;
  late Directory dir;
  late PlexClient client;
  final body = List<int>.generate(300 * 1024, (i) => i % 251);

  /// What the server says the file's version is; `null` sends none.
  String? etag;

  /// Bytes after which the next full answer drops the connection.
  int? cutAfter;
  late List<Map<String, String?>> asked;

  setUp(() async {
    etag = '"v1"';
    cutAfter = null;
    asked = [];
    dir = await Directory.systemTemp.createTemp('dl_resume');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final range = req.headers.value('range');
      final ifRange = req.headers.value('if-range');
      asked.add({'range': range, 'if-range': ifRange});
      final res = req.response;
      if (req.uri.path == '/gone') {
        res.statusCode = 404;
        await res.close();
        return;
      }
      if (etag != null) res.headers.set('etag', etag!);
      // `/sloppy` sends the range whatever If-Range says, as PMS does.
      final honoursIfRange = req.uri.path != '/sloppy';
      // `/shifted` sends a range that starts a byte later than asked.
      final shift = req.uri.path == '/shifted' ? 1 : 0;
      final start =
          range == null ||
              (honoursIfRange && ifRange != null && ifRange != etag)
          ? null
          : shift + int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)![1]!);
      if (start != null && start >= body.length) {
        res.statusCode = 416;
        await res.close();
        return;
      }
      if (req.uri.path == '/short') {
        // A hundred bytes of the rest, and no more.
        res
          ..statusCode = 206
          ..headers.set(
            'content-range',
            'bytes $start-${start! + 99}/${body.length}',
          )
          ..contentLength = 100
          ..add(body.sublist(start, start + 100));
        await res.close();
        return;
      }
      if (req.uri.path == '/endless') {
        // A range from the first byte, whatever was asked, and a body that
        // never ends.
        res
          ..statusCode = start == null ? 200 : 206
          ..headers.set('content-range', 'bytes 0-99999999/100000000')
          ..contentLength = 100000000
          ..add(body);
        await res.flush();
        return;
      }
      if (start != null) {
        res
          ..statusCode = 206
          ..headers.set(
            'content-range',
            'bytes $start-${body.length - 1}/${body.length}',
          )
          ..contentLength = body.length - start
          ..add(body.sublist(start));
        await res.close();
        return;
      }
      res.contentLength = body.length;
      final cut = cutAfter;
      if (cut != null) {
        cutAfter = null;
        final socket = await res.detachSocket();
        socket.add(body.sublist(0, cut));
        await socket.flush();
        socket.destroy();
        return;
      }
      for (var i = 0; i < body.length; i += 64 * 1024) {
        final end = i + 64 * 1024 > body.length ? body.length : i + 64 * 1024;
        res.add(body.sublist(i, end));
        await res.flush();
        // `/held` never sends the rest: only a cancellation ends the call.
        if (req.uri.path == '/held' && end >= 128 * 1024) return;
        if (req.uri.path == '/slow') {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
      await res.close();
    });
    client = PlexClient(credentials: testCredentials)
      ..connect('http://127.0.0.1:${server.port}');
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  String target() => '${dir.path}/track.flac';
  File part() => File('${target()}.part');

  Future<void> interrupted() async {
    cutAfter = 100 * 1024;
    await expectLater(
      client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      ),
      throwsA(isA<PlexException>()),
    );
  }

  group('resume', () {
    test('a dropped connection keeps the part, and the next call asks for '
        'the rest only', () async {
      await interrupted();
      expect(part().lengthSync(), 100 * 1024);
      expect(File('${target()}.part.validator').readAsStringSync(), '"v1"');

      final seen = <int>[];
      final size = await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
        onProgress: (received, total) {
          seen.add(received);
          expect(total, body.length);
        },
      );
      expect(asked.last, {'range': 'bytes=102400-', 'if-range': '"v1"'});
      expect(size, body.length);
      expect(File(target()).readAsBytesSync(), body);
      expect(seen.first, greaterThan(100 * 1024));
      expect(part().existsSync(), isFalse);
      expect(File('${target()}.part.validator').existsSync(), isFalse);
    });

    test('it asks for the bytes of the file, not of a gzip body, and makes '
        'the folder', () async {
      String? encoding;
      final plain = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => plain.close(force: true));
      plain.listen((req) async {
        encoding = req.headers.value('accept-encoding');
        await req.response.close();
      });
      final path = '${dir.path}/new/folder/track.flac';
      await client.downloadToFile(
        'http://127.0.0.1:${plain.port}/file',
        path,
        resume: true,
      );
      expect(encoding, 'identity');
      expect(File(path).existsSync(), isTrue);
    });

    test(
      'a 416 to a call that asked for the whole file is its error',
      () async {
        var calls = 0;
        final refusing = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => refusing.close(force: true));
        refusing.listen((req) async {
          // Answers in the end, so a call that kept asking would show.
          req.response.statusCode = ++calls > 3 ? 200 : 416;
          await req.response.close();
        });
        await expectLater(
          client.downloadToFile(
            'http://127.0.0.1:${refusing.port}/file',
            target(),
            resume: true,
          ),
          throwsA(
            isA<PlexException>().having((e) => e.statusCode, 'statusCode', 416),
          ),
        );
        expect(calls, 1);
      },
    );

    for (final refusal in [416, 206]) {
      test('starting over after a $refusal is the same call: its query, its '
          'progress and a part to resume', () async {
        final queries = <String>[];
        final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => other.close(force: true));
        other.listen((req) async {
          queries.add(req.uri.query);
          final res = req.response..headers.set('etag', '"new"');
          if (req.headers.value('range') != null) {
            res
              ..statusCode = refusal
              ..headers.set('content-range', 'bytes 3-9/10');
            await res.close();
            return;
          }
          // Ten bytes promised, four sent.
          res.contentLength = 10;
          final socket = await res.detachSocket();
          socket.add([1, 2, 3, 4]);
          await socket.flush();
          socket.destroy();
        });
        part().writeAsBytesSync([9, 9, 9]);
        File('${part().path}.validator').writeAsStringSync('"old"');

        final seen = <int>[];
        await expectLater(
          client.downloadToFile(
            'http://127.0.0.1:${other.port}/file',
            target(),
            queryParameters: {'part': 1},
            resume: true,
            onProgress: (received, _) => seen.add(received),
          ),
          throwsA(isA<PlexException>()),
        );
        expect(queries, ['part=1', 'part=1']);
        expect(seen, [4]);
        expect(part().readAsBytesSync(), [1, 2, 3, 4]);
        expect(File('${part().path}.validator').readAsStringSync(), '"new"');
      });
    }

    test('a file changed on the server meanwhile is sent whole', () async {
      await interrupted();
      etag = '"v2"';
      final size = await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(asked.last['if-range'], '"v1"');
      expect(size, body.length);
      expect(File(target()).readAsBytesSync(), body);
    });

    test('a range of another version is not appended, from a server that '
        'ignores If-Range', () async {
      await interrupted();
      etag = '"v2"';
      final size = await client.downloadToFile(
        '/sloppy',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(asked.map((a) => a['range']), [null, 'bytes=102400-', null]);
      expect(size, body.length);
      expect(File(target()).readAsBytesSync(), body);
    });

    test(
      'a range that starts at another byte is refused, not appended',
      () async {
        await interrupted();
        await expectLater(
          client.downloadToFile(
            '/shifted',
            target(),
            absoluteUrl: false,
            resume: true,
          ),
          throwsA(
            isA<PlexException>()
                .having((e) => e.type, 'type', PlexErrorType.parse)
                .having((e) => e.message, 'message', contains('102400')),
          ),
        );
        expect(File(target()).existsSync(), isFalse);
        expect(part().existsSync(), isFalse);
      },
    );

    test('a weak ETag is no validator: the part starts over', () async {
      etag = 'W/"v1"';
      await interrupted();
      await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(asked.last, {'range': null, 'if-range': null});
      expect(File(target()).readAsBytesSync(), body);
    });

    test('a download that ends right after noting the new version does not '
        'leave the old part under it', () async {
      part().writeAsBytesSync(List.filled(1000, 255));
      File('${target()}.part.validator').writeAsStringSync('"v0"');
      await IOOverrides.runWithIOOverrides(
        () => expectLater(
          client.downloadToFile(
            '/file',
            target(),
            absoluteUrl: false,
            resume: true,
          ),
          throwsA(isA<PlexException>()),
        ),
        _FullDisk(),
      );
      expect(File('${target()}.part.validator').readAsStringSync(), '"v1"');

      await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(File(target()).readAsBytesSync(), body);
    });

    test('a part kept without a validator starts over', () async {
      etag = null;
      await interrupted();
      expect(part().existsSync(), isTrue);
      await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(asked.last['range'], isNull);
      expect(File(target()).readAsBytesSync(), body);
    });

    test('a part already whole is fetched again from the start', () async {
      part().writeAsBytesSync(body);
      File('${target()}.part.validator').writeAsStringSync('"v1"');
      final size = await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(asked.map((a) => a['range']), ['bytes=${body.length}-', null]);
      expect(size, body.length);
      expect(File(target()).readAsBytesSync(), body);
    });

    test('an error status removes the part', () async {
      await interrupted();
      await expectLater(
        client.downloadToFile(
          '/gone',
          target(),
          absoluteUrl: false,
          resume: true,
        ),
        throwsA(isA<PlexException>()),
      );
      expect(part().existsSync(), isFalse);
    });

    test('a cancellation keeps the part', () async {
      final token = PlexCancelToken();
      final download = client.downloadToFile(
        '/held',
        target(),
        absoluteUrl: false,
        resume: true,
        cancelToken: token,
        onProgress: (received, _) {
          if (received >= 64 * 1024) token.cancel();
        },
      );
      await expectLater(download, throwsA(isA<PlexException>()));
      expect(part().existsSync(), isTrue);
      expect(File(target()).existsSync(), isFalse);
    });

    test('a range that stops before the end is not the whole file', () async {
      await File('${target()}.part').writeAsBytes(body.sublist(0, 1000));
      await File('${target()}.part.validator').writeAsString('"v1"');
      final totals = <int?>{};
      await expectLater(
        client.downloadToFile(
          '/short',
          target(),
          absoluteUrl: false,
          resume: true,
          onProgress: (_, total) => totals.add(total),
        ),
        throwsA(
          isA<PlexException>().having(
            (e) => e.isTransient,
            'isTransient',
            isTrue,
          ),
        ),
      );
      expect(totals, {body.length});
      expect(File(target()).existsSync(), isFalse);
      expect(await part().length(), 1100);

      // The next call goes on from there.
      await client.downloadToFile(
        '/file',
        target(),
        absoluteUrl: false,
        resume: true,
      );
      expect(asked.last['range'], 'bytes=1100-');
      expect(await File(target()).readAsBytes(), body);
    });

    for (final (name, prepare) in <(String, void Function())>[
      (
        'a range that starts elsewhere',
        () {
          File('${target()}.part').writeAsBytesSync(body.sublist(0, 1000));
          File('${target()}.part.validator').writeAsStringSync('"v1"');
        },
      ),
      (
        'a file that cannot be written',
        () => Directory('${target()}.part').createSync(),
      ),
    ]) {
      test('$name leaves no connection open', () async {
        final one = PlexClient(
          credentials: testCredentials,
          maxConnectionsPerHost: 1,
          connectTimeout: const Duration(seconds: 1),
          receiveTimeout: const Duration(seconds: 1),
        )..connect('http://127.0.0.1:${server.port}');
        addTearDown(one.close);
        prepare();
        await expectLater(
          one.downloadToFile(
            '/endless',
            target(),
            absoluteUrl: false,
            resume: true,
          ),
          throwsA(isA<PlexException>()),
        );
        await one.requestBytes('/file', absoluteUrl: false);
      });
    }

    test('without resume a dropped connection removes its part', () async {
      cutAfter = 100 * 1024;
      await expectLater(
        client.downloadToFile('/file', target(), absoluteUrl: false),
        throwsA(isA<PlexException>()),
      );
      expect(dir.listSync().where((f) => f.path.endsWith('.part')), isEmpty);
    });
  });

  group('progressInterval', () {
    test('reports once per interval and once at the end', () async {
      final seen = <int>[];
      await client.downloadToFile(
        '/slow',
        target(),
        absoluteUrl: false,
        progressInterval: const Duration(hours: 1),
        onProgress: (received, _) => seen.add(received),
      );
      // The first chunk opens the interval; the end is always reported.
      expect(seen, [64 * 1024, body.length]);
    });

    test('without one, every chunk is reported', () async {
      final seen = <int>[];
      await client.downloadToFile(
        '/slow',
        target(),
        absoluteUrl: false,
        onProgress: (received, _) => seen.add(received),
      );
      expect(seen.length, greaterThanOrEqualTo(5));
      expect(seen.last, body.length);
    });
  });
}

/// A disk that fills up just after the validator is written.
final class _FullDisk extends IOOverrides {
  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path.endsWith('.validator') ? _LastFile(file) : file;
  }
}

final class _LastFile implements File {
  final File _file;
  _LastFile(this._file);

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString(encoding: encoding);

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    await _file.writeAsString(contents, mode: mode, flush: flush);
    throw const FileSystemException('No space left on device');
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
