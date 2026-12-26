// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// A resumed download that has to start over after another user signed
/// in: it fails instead of asking for the file as that user.
@TestOn('vm')
library;

import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/io.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

const _credentials = testCredentials;

void main() {
  late HttpServer server;
  late Directory folder;
  late String path;
  late PlexClient client;

  /// Who asked, and for which range.
  late List<String> seen;

  /// Whether another user signs in while the first answer is under way.
  late bool switches;

  /// Answers the request for the rest of the file.
  late void Function(HttpResponse response) answerRange;

  String who(HttpHeaders headers) =>
      RegExp('alice|bob').stringMatch(headers.value('x-plex-token') ?? '') ??
      'nobody';

  void signIn(String user) => client.setToken(user);

  setUp(() async {
    seen = [];
    switches = true;
    folder = await Directory.systemTemp.createTemp('session_download');
    path = '${folder.path}/file';
    // What an earlier call left behind.
    await File('$path.part').writeAsBytes([1, 2, 3]);
    await File('$path.part.validator').writeAsString('"old"');
    client = PlexClient(credentials: _credentials);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final range = request.headers.value('range');
      seen.add('${who(request.headers)} $range');
      if (range == null) {
        request.response.headers.set('etag', '"new"');
        request.response.add([7, 8, 9, 10]);
      } else {
        if (switches) signIn('bob');
        answerRange(request.response);
      }
      await request.response.close();
    });
    client.connect('http://127.0.0.1:${server.port}');
    signIn('alice');
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  for (final (name, answer, error)
      in <(String, void Function(HttpResponse), Matcher)>[
        (
          'a part the server cannot continue',
          (r) => r.statusCode = 416,
          isA<PlexException>().having((e) => e.statusCode, 'status', 416),
        ),
        (
          'a file that changed on the server',
          (r) => r
            ..statusCode = 206
            ..headers.set('etag', '"new"')
            ..headers.set('content-range', 'bytes 3-3/4')
            ..add([10]),
          isA<PlexException>().having(
            (e) => e.type,
            'type',
            PlexErrorType.state,
          ),
        ),
      ]) {
    test('$name is not asked for as the next user', () async {
      answerRange = answer;
      await expectLater(
        client.downloadToFile('/file', path, absoluteUrl: false, resume: true),
        throwsA(error),
      );
      expect(seen, ['alice bytes=3-']);
      expect(File(path).existsSync(), isFalse);
      expect(File('$path.part').existsSync(), isFalse);
    });

    test('$name starts over for the same user', () async {
      switches = false;
      answerRange = answer;
      await client.downloadToFile(
        '/file',
        path,
        absoluteUrl: false,
        resume: true,
      );
      expect(seen, ['alice bytes=3-', 'alice null']);
      expect(await File(path).readAsBytes(), [7, 8, 9, 10]);
    });
  }

  for (final (name, resume) in [
    ('a download', false),
    ('a resumed one', true),
  ]) {
    test('$name asked for just before a change of user is not sent', () async {
      final download = client.downloadToFile(
        '/file',
        path,
        absoluteUrl: false,
        resume: resume,
      );
      signIn('bob');
      await expectLater(
        download,
        throwsA(
          isA<PlexException>().having(
            (e) => e.type,
            'type',
            PlexErrorType.state,
          ),
        ),
      );
      expect(seen, isEmpty);
      expect(File(path).existsSync(), isFalse);
      // The kept part is still there for whoever may continue it.
      expect(folder.listSync(), hasLength(2));
    });
  }
}
