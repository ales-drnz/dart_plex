// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

/// Every method that reads one thing by its id.
final Map<String, Future<Object?> Function(PlexClient)> _lookups = {
  'library.item': (p) => p.library.item(ratingKey: '9'),
  'library.person': (p) => p.library.person(personId: '9'),
  'dvrs.get': (p) => p.dvrs.get(dvrId: '9'),
  'devices.details': (p) => p.devices.details(deviceId: '9'),
  'downloadQueue.get': (p) => p.downloadQueue.get(queueId: 9),
  'downloadQueue.item': (p) => p.downloadQueue.item(queueId: 9, itemId: 9),
  'liveTv.liveSession': (p) => p.liveTv.liveSession(sessionId: '9'),
  'subscriptions.get': (p) => p.subscriptions.get(subscriptionId: '9'),
  'preferences.byId': (p) => p.preferences.byId(id: 'nope'),
  'sessions.historyItem': (p) => p.sessions.historyItem(historyId: 9),
  'streaming.lyrics': (p) =>
      p.streaming.lyrics(streamKey: '/library/streams/9'),
};

void main() {
  PlexClient answering(int status) => testClient(
    CapturingAdapter()
      ..respond = (_) => CannedResponse(
        status,
        '<html><body>No</body></html>'.codeUnits,
        contentType: 'text/html',
      ),
  );

  for (final MapEntry(key: name, value: lookup) in _lookups.entries) {
    test('$name answers null for a 404', () async {
      expect(await lookup(answering(404)), isNull);
    });

    // PMS 1.43.6 answers 401 for a subscription it does not have.
    for (final (status, type) in [
      (401, PlexErrorType.auth),
      (500, PlexErrorType.serverError),
    ]) {
      test('$name throws for a $status', () async {
        await expectLater(
          lookup(answering(status)),
          throwsA(isA<PlexException>().having((e) => e.type, 'type', type)),
        );
      });
    }
  }
}
