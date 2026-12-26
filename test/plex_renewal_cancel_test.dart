// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Cancelling a call ends it at once, also while the renewer of its token
/// is at work, and leaves the renewal to the calls that share it.
library;

import 'dart:async';

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  late CapturingAdapter adapter;
  late PlexClient plex;
  late Completer<void> renewing;
  late Completer<String?> renewed;

  setUp(() {
    renewing = Completer();
    renewed = Completer();
    adapter = CapturingAdapter()
      ..respond = (r) => r.headers['X-Plex-Token'] == 'new'
          ? null
          : CannedResponse.json(<String, Object?>{}, status: 401);
    plex = PlexClient(
      credentials: testCredentials,
      httpClient: adapter,
      tokenRenewer: (_) {
        renewing.complete();
        return renewed.future;
      },
    )..connect('http://srv.test', accessToken: 'old');
  });
  tearDown(() => plex.close());

  final cancelled = throwsA(
    isA<PlexException>().having((e) => e.isCancelled, 'isCancelled', isTrue),
  );
  final calls = <String, Future<Object?> Function(PlexCancelToken? token)>{
    'a POST': (t) => plex.request<Object>('/x', method: 'POST', cancelToken: t),
    'a stream': (t) =>
        plex.requestStream('/x', absoluteUrl: false, cancelToken: t),
    'a GET': (t) => plex.request<Object>('/x', cancelToken: t),
  };

  for (final MapEntry(key: name, value: call) in calls.entries) {
    test('$name ends at once, before the renewer answers', () async {
      final token = PlexCancelToken();
      final ends = expectLater(call(token), cancelled);
      await renewing.future;
      token.cancel();
      await ends.timeout(const Duration(seconds: 2));
      expect(renewed.isCompleted, isFalse);
      renewed.complete(null);
    });

    test('$name cancelled does not take the renewal from another', () async {
      final token = PlexCancelToken();
      final ends = expectLater(call(token), cancelled);
      final other = plex.request<Object>('/y', method: 'PUT');
      await renewing.future;
      token.cancel();
      renewed.complete('new');
      await ends;
      await other;
      expect(plex.token, 'new');
    });

    test('$name cancelled hides no late failure of the renewer', () async {
      final token = PlexCancelToken();
      final ends = expectLater(call(token), cancelled);
      await renewing.future;
      token.cancel();
      renewed.completeError(StateError('late'));
      await ends;
    });
  }
}
