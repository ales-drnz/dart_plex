// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

@Tags(['integration'])
@TestOn('vm')
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_fixture.dart';

/// Smoke tests for the Plex admin surface
/// ([PlexPreferencesApi], [PlexTranscoderApi], [PlexLogApi],
/// [PlexActivitiesApi], [PlexProvidersApi], [PlexUpdaterApi],
/// [PlexDevicesApi], [PlexButlerApi], [PlexNotificationsApi]).
void main() {
  group('Plex admin APIs', () {
    late PlexClient plex;

    setUpAll(() {
      plex = plexFromCache();
    });

    test('preferences.all returns the server preference list', () async {
      final prefs = await plex.preferences.all();
      expect(prefs, isNotEmpty);
    });

    test('preferences.byId returns one preference by id', () async {
      final all = await plex.preferences.all();
      final loudness = all.firstWhere(
        (s) => s.id == 'LoudnessAnalysisBehavior',
      );
      expect(loudness.enumValues.keys, containsAll(['never', 'asap']));
      final one = await plex.preferences.byId(id: loudness.id);
      expect(one!.id, loudness.id);
      expect(one.value, loudness.value);
    });

    test('log.writeMessage accepts a message without throwing', () async {
      await plex.log.writeMessage(
        message: 'dart_plex integration smoke log entry',
        level: 6, // Info.
        source: 'dart_plex_test',
      );
    });

    test('activities.list returns the running activities', () async {
      final acts = await plex.activities.list();
      expect(acts.every((a) => a.uuid.isNotEmpty), isTrue);
    });

    test(
      'providers.list returns the library provider and its features',
      () async {
        final ps = await plex.providers.list();
        final library = ps.firstWhere(
          (p) => p.identifier == 'com.plexapp.plugins.library',
        );
        expect(library.features.map((f) => f.type), contains('content'));
      },
    );

    test('updater.status returns the auto-updater status', () async {
      final s = await plex.updater.status();
      expect(s, isA<PlexUpdaterStatus>());
    });

    test('butler.tasks returns the scheduled tasks', () async {
      final t = await plex.butler.tasks();
      expect(t, isNotEmpty);
      expect(t.every((task) => task.name.isNotEmpty), isTrue);
    });

    test('notifications WebSocket: connect -> close round trip', () async {
      expect(plex.notifications.isWebSocketConnected, isFalse);
      final stream = await plex.notifications.connectWebSocket();
      expect(stream, isA<Stream<PlexNotification>>());
      // connectWebSocket awaits the handshake, so the socket is open now —
      // no arbitrary delay needed.
      expect(plex.notifications.isWebSocketConnected, isTrue);
      await plex.notifications.closeWebSocket();
      expect(plex.notifications.isWebSocketConnected, isFalse);
    });
  }, skip: bootstrapSkipReason);
}
