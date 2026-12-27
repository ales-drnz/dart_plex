// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Writes `test/web_bundle_test.dart`, one suite with every test file that
/// runs in a browser. `dart test -p chrome` compiles each file by itself,
/// library included; this way it compiles once.
///
/// ```sh
/// dart run tool/web_bundle.dart
/// dart test -p chrome -c dart2js,dart2wasm test/web_bundle_test.dart
/// ```
///
/// The files share one page here, so the one global switch of the library
/// goes back to its default before each.
library;

import 'dart:io';

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final package = RegExp(r'^name: (\w+)', multiLine: true).firstMatch(pubspec)!;
  final client = package[1] == 'dart_plex' ? 'PlexClient' : 'JellyfinClient';
  const bundle = 'web_bundle_test.dart';
  final names = [
    for (final file in Directory('test').listSync().whereType<File>())
      if (file.uri.pathSegments.last case final name
          when name.endsWith('_test.dart') &&
              name != bundle &&
              !file.readAsStringSync().contains("@TestOn('vm')"))
        name,
  ]..sort();
  final out = StringBuffer()
    ..writeln('// Written by tool/web_bundle.dart.')
    ..writeln("import 'package:${package[1]}/${package[1]}.dart';")
    ..writeln("import 'package:test/test.dart';");
  for (final (i, name) in names.indexed) {
    out.writeln("import '$name' as t$i;");
  }
  out.writeln('void main() {');
  for (final (i, name) in names.indexed) {
    out.writeln(
      "  group('$name', () {\n"
      '    setUpAll(() => $client.keepRaw = false);\n'
      '    t$i.main();\n'
      '  });',
    );
  }
  out.writeln('}');
  File('test/$bundle').writeAsStringSync('$out');
  stdout.writeln('${names.length} files in test/$bundle');
}
