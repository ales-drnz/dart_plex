// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Reads the captured PMS answers of `test/fixtures/`, in a browser too:
/// they come from `fixtures.g.dart`, not from the disk.
library;

import 'dart:convert';

import 'fixtures.g.dart';

/// The text of `test/fixtures/[path]`.
String fixtureText(String path) =>
    fixtureFiles[path] ??
    (throw ArgumentError.value(
      path,
      'path',
      'not in fixtures.g.dart: '
          'run dart run test/_helpers/generate_fixtures.dart',
    ));

/// The decoded `test/fixtures/real/[name].json`.
Map<String, Object?> realFixture(String name) =>
    jsonDecode(fixtureText('real/$name.json')) as Map<String, Object?>;

/// The decoded `test/fixtures/real/[name].json`, for an answer that is a
/// bare list.
List<Object?> realFixtureList(String name) =>
    jsonDecode(fixtureText('real/$name.json')) as List<Object?>;

/// The decoded `test/fixtures/notifications/[name].json`.
Map<String, Object?> notificationFixture(String name) =>
    jsonDecode(fixtureText('notifications/$name.json')) as Map<String, Object?>;
