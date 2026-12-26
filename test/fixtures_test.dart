// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The Dart copy of the fixtures, which the browser tests read, against
/// the files.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

import '_helpers/generate_fixtures.dart';

void main() {
  test('fixtures.g.dart holds the files of test/fixtures', () {
    expect(
      File(generatedFixtures).readAsStringSync().replaceAll('\r\n', '\n') ==
          fixturesSource(),
      isTrue,
      reason: 'run: dart run test/_helpers/generate_fixtures.dart',
    );
  });
}
