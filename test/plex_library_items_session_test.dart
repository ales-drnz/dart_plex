// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// `library.items()` in several groups, while the user or the server
/// changes: it stops, and never puts together two answers that differ in
/// either.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  late CapturingAdapter adapter;
  late PlexClient plex;

  /// What the app does while the first group is under way.
  late void Function() act;

  final keys = [for (var i = 0; i < 150; i++) '$i'];

  setUp(() {
    act = () {};
    adapter = CapturingAdapter();
    adapter.respond = (r) {
      if (adapter.requests.length == 1) act();
      return CannedResponse.json({
        'MediaContainer': {
          'Metadata': [
            for (final key in r.uri.pathSegments.last.split(','))
              {'ratingKey': key},
          ],
        },
      });
    };
    plex = testClient(adapter);
  });

  test('all the groups when nothing changes', () async {
    expect(await plex.library.items(ratingKeys: keys), hasLength(150));
    expect(adapter.requests, hasLength(2));
  });

  for (final (name, change) in <(String, void Function())>[
    ('another user', () => plex.setToken('bob')),
    ('another server', () => plex.connect('http://10.0.0.2:32400')),
    ('a sign-out', () => plex.disconnect()),
  ]) {
    test('$name between two groups stops it', () async {
      act = change;
      await expectLater(
        plex.library.items(ratingKeys: keys),
        throwsA(
          isA<PlexException>().having(
            (e) => e.type,
            'type',
            PlexErrorType.state,
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
    });
  }
}
