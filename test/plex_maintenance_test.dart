// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The maintenance `503` (documented from PMS 1.43.6): its `Response`
/// body, in JSON and XML, read by `PlexException.maintenance`.
library;

import 'dart:convert';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

PlexException _e(String? body, {int status = 503}) =>
    PlexException('x', statusCode: status, body: body);

const _json = '''
{"Response": {"code": 503, "title": "Maintenance",
  "status": "Datenbank wird migriert", "state": "databaseMigration",
  "phase": "optimizing", "step": 2, "totalSteps": 3, "progress": 42.5,
  "elapsed": 12}}''';

const _xml =
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<Response code="503" title="Maintenance" status="Starting" '
    'state="genericStartup" progress="10" elapsed="3.5"/>';

void main() {
  group('PlexException.maintenance', () {
    test('reads the JSON body', () {
      final m = _e(_json).maintenance!;
      expect(m.code, 503);
      expect(m.title, 'Maintenance');
      expect(m.status, 'Datenbank wird migriert');
      expect(m.state, PlexMaintenanceState.databaseMigration);
      expect(m.phase, PlexMaintenancePhase.optimizing);
      expect(m.step, 2);
      expect(m.totalSteps, 3);
      expect(m.progress, 42.5);
      expect(m.elapsed, const Duration(seconds: 12));
      expect(m.raw['state'], 'databaseMigration');
    });

    test('reads the XML body; absent fields are null', () {
      final m = _e(_xml).maintenance!;
      expect(m.code, 503);
      expect(m.state, PlexMaintenanceState.genericStartup);
      expect(m.phase, isNull);
      expect(m.step, isNull);
      expect(m.totalSteps, isNull);
      expect(m.progress, 10);
      expect(m.elapsed, const Duration(milliseconds: 3500));
    });

    test('keeps a state or phase it does not know', () {
      final m = _e(
        '{"Response": {"code": 503, "state": "reindexing", "phase": "x"}}',
      ).maintenance!;
      expect(m.state, const PlexMaintenanceState('reindexing'));
      expect(m.state!.wire, 'reindexing');
      expect(m.phase, const PlexMaintenancePhase('x'));
    });

    test('null for another status, whatever the body', () {
      expect(_e(_json, status: 500).maintenance, isNull);
      expect(_e(_json, status: 200).maintenance, isNull);
      expect(const PlexException('x', body: _json).maintenance, isNull);
    });

    test('null for a body that is not a maintenance Response', () {
      for (final body in [
        null,
        '',
        '   ',
        'Service Unavailable',
        '<html><body>503</body></html>',
        '<Response',
        '{"Response": ',
        '[]',
        '42',
        '"Response"',
        '{"Response": "busy"}',
        '{"Response": {}}',
        '{"Response": {"other": 1}}',
        '{"MediaContainer": {"size": 0}}',
        '<MediaContainer size="0"/>',
        '<Response/>',
      ]) {
        expect(_e(body).maintenance, isNull, reason: '$body');
      }
    });

    test('a bad number is null, not a failure', () {
      final m = _e(
        '{"Response": {"code": 503, "state": "genericStartup", '
        '"progress": "lots", "elapsed": -1, "step": {}}}',
      ).maintenance!;
      expect(m.progress, isNull);
      expect(m.elapsed, isNull);
      expect(m.step, isNull);
    });

    test(
      'from a real answer: the 503 carries the body and Retry-After',
      () async {
        final plex = testClient(
          MockClient(
            (r) async => http.Response(
              _json,
              503,
              headers: {'content-type': 'application/json', 'retry-after': '5'},
            ),
          ),
        );
        addTearDown(plex.close);
        final e = await plex.server
            .identity()
            .then<PlexException?>((_) => null)
            .catchError((Object e) => e as PlexException);
        expect(e!.statusCode, 503);
        expect(e.retryAfter, const Duration(seconds: 5));
        expect(e.isTransient, isTrue);
        expect(e.maintenance!.state, PlexMaintenanceState.databaseMigration);
        expect(jsonDecode(e.body!), isA<Map<String, Object?>>());
      },
    );
  });
}
