// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The version the README shows, against pubspec.yaml.
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  final version = RegExp(
    r'^version: (\S+)$',
    multiLine: true,
  ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;

  test('the install snippet and the CHANGELOG name the version', () {
    expect(
      File('README.md').readAsStringSync(),
      contains('\n  dart_plex: ^$version\n'),
    );
    expect(
      File('CHANGELOG.md').readAsStringSync(),
      startsWith('## [$version] - '),
    );
  });

  // The badge is a picture: it is redrawn at every release.
  test('the version badge shows the version', () {
    for (final theme in ['light', 'dark']) {
      expect(
        File('imgs/figures/badge_pub_$theme.svg').readAsStringSync(),
        contains('aria-label="pub $version"'),
        reason: theme,
      );
    }
  });

  test('every figure the pages load is in the repository', () {
    final pages = [
      File('README.md'),
      ...Directory('doc').listSync().whereType<File>(),
    ].where((f) => f.path.endsWith('.md'));
    final loaded = {
      for (final page in pages)
        for (final m in RegExp(
          r'dart_plex/main/(imgs/[\w./-]+)',
        ).allMatches(page.readAsStringSync()))
          m.group(1)!,
    };
    expect(loaded, isNotEmpty);
    expect(loaded.where((path) => !File(path).existsSync()), isEmpty);
  });
}
