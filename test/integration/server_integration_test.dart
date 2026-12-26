// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

@Tags(['integration'])
@TestOn('vm')
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_fixture.dart';

/// Smoke tests for [PlexServerApi] against a live PMS.
/// Whether [version] (`1.43.6.11212-fa660d0cd`) is at least [floor].
bool _atLeast(String? version, List<int> floor) {
  final parts = (version ?? '').split(RegExp(r'[.-]')).map(int.tryParse);
  final have = parts.take(floor.length).toList();
  for (var i = 0; i < floor.length; i++) {
    final n = i < have.length ? have[i] ?? 0 : 0;
    if (n != floor[i]) return n > floor[i];
  }
  return true;
}

void main() {
  setUpAll(() => PlexClient.keepRaw = true);

  group('Plex server', () {
    late PlexClient plex;
    late PlexBootstrapCache cache;

    setUpAll(() {
      cache = PlexBootstrapCache.load();
      plex = plexFromCache();
    });

    test(
      'identity returns the machine identifier from the bootstrap',
      () async {
        final id = await plex.server.identity();
        expect(id.machineIdentifier, cache.machineIdentifier);
        expect(id.version, isNotEmpty);
        expect(id.claimed, isTrue);
      },
    );

    test('info returns extended server metadata', () async {
      final info = await plex.server.info();
      expect(info.machineIdentifier, cache.machineIdentifier);
      expect(info.platform, isNotEmpty);
      expect(info.friendlyName, isNotEmpty);
      expect(info.transcoderAudio, isTrue);
    });

    test('ping returns true for a reachable PMS', () async {
      expect(await plex.server.ping(), isTrue);
    });

    test('the server answers 401 without the token, so the suite checks '
        'that the transport sends it', () async {
      final anonymous = PlexClient(credentials: plex.credentials)
        ..connect(cache.baseUrl);
      addTearDown(anonymous.close);
      await expectLater(
        anonymous.library.sections(),
        throwsA(
          isA<PlexException>().having((e) => e.isAuthError, 'auth', true),
        ),
      );
    });

    test('backgroundTasks is callable', () async {
      final bg = await plex.server.backgroundTasks();
      expect(bg, isA<List<PlexTranscodeJob>>());
    });

    test('myPlexStatus: reachabilityPending from PMS 1.43.6', () async {
      final version = (await plex.server.identity()).version;
      final m = await plex.server.myPlexStatus();
      expect(m.signInState, 'ok');
      expect(m.mappingState, isNotNull);
      if (_atLeast(version, [1, 43, 6])) {
        expect(m.reachabilityPending, isNotNull);
      } else {
        expect(m.reachabilityPending, isNull);
      }
    });

    test('preferences.settings: /:/settings from PMS 1.43.6, 404 '
        'before', () async {
      final version = (await plex.server.identity()).version;
      if (!_atLeast(version, [1, 43, 6])) {
        await expectLater(
          plex.preferences.settings(),
          throwsA(
            isA<PlexException>().having((e) => e.isNotFound, '404', true),
          ),
        );
        return;
      }
      final settings = await plex.preferences.settings();
      final prefs = await plex.preferences.all();
      final byId = {for (final s in settings) s.id: s};
      expect(byId['FriendlyName'], isNotNull);
      expect(settings.where((s) => s.category != null), isNotEmpty);
      expect(settings.where((s) => s.enumValues.isNotEmpty), isNotEmpty);
      expect(settings.where((s) => s.dependsOn.isNotEmpty), isNotEmpty);
      // The old list's preferences are all there, but for five that three
      // of the new ones merge and one it leaves out (PMS 1.43.6).
      expect(prefs.map((p) => p.id).where((id) => !byId.containsKey(id)), {
        'ButlerStartHour',
        'ButlerEndHour',
        'logDebug',
        'LogVerbose',
        'ScheduledLibraryUpdatesEnabled',
        '_CPU-TranscodeCountLimit',
      });
      expect(byId['ButlerSchedule']!.type, 'range');
      expect(byId['loggingLevel']!.enumValues.keys, contains('debug'));
    });

    test('a library page has no mediaTagPrefix from PMS 1.43.6, and reads '
        'the same', () async {
      final version = (await plex.server.identity()).version;
      final music = (await plex.library.sections()).firstWhere(
        (s) => s.type == PlexLibraryType.music,
      );
      final page = await plex.library.allByType(
        sectionId: music.id,
        type: PlexMetadataType.track,
      );
      expect(page.items, isNotEmpty);
      expect(page.items.first.title, isNotEmpty);
      if (_atLeast(version, [1, 43, 6])) {
        expect(page.raw!.containsKey('mediaTagPrefix'), isFalse);
        expect(page.raw!.containsKey('mediaTagVersion'), isFalse);
      }
    });
  }, skip: bootstrapSkipReason);
}
