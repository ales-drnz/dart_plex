// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Server-level answers: updater, providers, security resources and
/// background jobs.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';
import '_helpers/fixtures.dart';

void main() {
  group('server answers', () {
    late CapturingAdapter adapter;
    late PlexClient plex;

    setUp(() {
      adapter = CapturingAdapter();
      plex = testClient(adapter);
    });

    void answer(Object? json) => adapter.responseBody = json;

    test('updater status (PMS 1.43.2: checkedAt -1 is never)', () async {
      answer(realFixture('updater_status'));
      final s = await plex.updater.status();
      expect(s.canInstall, isFalse);
      expect(s.checkedAt, isNull);
      expect(s.releases, isEmpty);
    });

    test('providers (PMS 1.43.2 shape)', () async {
      answer(realFixture('providers'));
      final p = (await plex.providers.list()).single;
      expect(p.types, ['video', 'audio', 'photo']);
      expect(p.features.map((f) => f.type), ['content', 'playlist']);
    });

    test('security resources and background jobs', () async {
      answer({
        'MediaContainer': {
          'Device': {
            'name': 'srv',
            'accessToken': 't',
            'Connection': [
              {'uri': 'https://a:32400', 'local': true},
            ],
          },
        },
      });
      final r = await plex.server.securityResources(source: 'server://x');
      expect(r.accessToken, 't');
      expect(r.connections.single.local, isTrue);
      answer({
        'MediaContainer': {
          'TranscodeJob': [
            {'title': 'Movie', 'progress': 42.5, 'generatorID': 3},
          ],
        },
      });
      final jobs = await plex.server.backgroundTasks();
      expect((jobs.single.progress, jobs.single.generatorId), (42.5, 3));
    });

    test('myPlexStatus on PMS 1.43.6: reachabilityPending, no addresses '
        'until mapped', () async {
      answer(realFixture('myplex_account_1436'));
      final m = await plex.server.myPlexStatus();
      expect(adapter.last!.path, endsWith('/myplex/account'));
      expect(m.reachabilityPending, isFalse);
      expect((m.mappingState, m.mappingError), ('unknown', ''));
      expect(m.signInState, 'ok');
      expect((m.publicAddress, m.publicPort), (null, null));
      expect(m.subscriptionActive, isFalse);
      expect(m.subscriptionFeatures, hasLength(2));
    });

    test('myPlexStatus on PMS 1.43.2: no reachabilityPending', () async {
      answer(realFixture('myplex_account'));
      final m = await plex.server.myPlexStatus();
      expect(m.reachabilityPending, isNull);
      expect((m.mappingState, m.mappingError), ('mapped', 'unreachable'));
      expect((m.publicAddress, m.publicPort), ('', 0));
    });

    test('myPlexStatus reads the XML attributes', () async {
      final m = PlexMyPlexStatus.fromJson(const {
        'reachabilityPending': '1',
        'subscriptionActive': '0',
        'publicPort': '32400',
      });
      expect(m.reachabilityPending, isTrue);
      expect(m.subscriptionActive, isFalse);
      expect(m.publicPort, 32400);
    });

    test('preferences.settings reads /:/settings (PMS 1.43.6)', () async {
      answer(realFixture('settings_1436'));
      final all = await plex.preferences.settings();
      expect(adapter.last!.path, endsWith('/:/settings'));
      final byId = {for (final s in all) s.id: s};

      final interval = byId['ScheduledLibraryUpdateInterval']!;
      expect((interval.type, interval.defaultValue), ('int', 0));
      expect(interval.value, isNull, reason: 'left at its default');
      expect(interval.enumValues['900'], 'every 15 minutes');
      expect((interval.group, interval.category), ('library', 'scanning'));

      final watch = byId['watchMusicSections']!;
      expect(watch.advanced, isTrue);
      expect(watch.dependsOn, {'FSEventLibraryUpdatesEnabled': true});

      final played = byId['LibraryVideoPlayedAtBehaviour']!;
      expect(played.requiresPlexPass, isTrue);
      expect(played.defaultValue, '3');

      expect(byId['ButlerSchedule']!.type, 'range');
      expect(byId['ButlerSchedule']!.defaultValue, {
        'start': 7200,
        'end': 18000,
      });
      expect(byId['MachineIdentifier']!.hidden, isTrue);
      expect(byId['MachineIdentifier']!.value, isNotNull);
      expect(byId['FriendlyName']!.requiresPlexPass, isFalse);
    });

    test('a /:/prefs entry reads as before', () {
      final s = PlexSetting.fromJson(const {
        'id': 'ScheduledLibraryUpdateInterval',
        'type': 'int',
        'default': 3600,
        'value': 3600,
        'hidden': false,
        'advanced': true,
        'group': 'library',
        'enumValues': '900:every 15 minutes|3600:hourly',
      });
      expect((s.defaultValue, s.value, s.advanced), (3600, 3600, true));
      expect(s.enumValues, {'900': 'every 15 minutes', '3600': 'hourly'});
      expect((s.category, s.requiresPlexPass), (null, false));
      expect(s.dependsOn, isEmpty);
    });
  });
}
