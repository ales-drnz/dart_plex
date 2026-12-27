// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Keeps the code that dart_plex and dart_jellyfin share the same in both:
/// `lib/src/shared/` and `lib/io.dart`, where only the names differ.
///
/// ```sh
/// dart run tool/shared_code.dart [path/to/the/other]         # fails on a difference
/// dart run tool/shared_code.dart --copy [path/to/the/other]  # writes ours over theirs
/// ```
///
/// Run it from the root of either package; the other one is by default the
/// sibling checkout. What belongs to one server stays outside that folder:
/// there is no list of allowed differences. Only the examples in doc
/// comments may differ, and `--copy` leaves the other's in place. Spaces,
/// line breaks and trailing commas do not count, since names of another
/// length wrap elsewhere.
///
/// The same script lives in both repositories.
library;

import 'dart:io';

final _example = RegExp(
  r'^ */// ```dart\n.*?^ */// ```$',
  multiLine: true,
  dotAll: true,
);
final _comment = RegExp(r'(?:^ *//.*\n)+', multiLine: true);
final _slashes = RegExp('^ *///?', multiLine: true);
final _layout = RegExp(r'\s+|,(?=\s*[)\]}])');

Future<void> main(List<String> args) async {
  final jellyfin = File(
    'pubspec.yaml',
  ).readAsStringSync().contains('name: dart_jellyfin');
  final twin =
      args.where((a) => a != '--copy').firstOrNull ??
      (jellyfin ? '../dart_plex' : '../dart_jellyfin');
  String translated(String ours) => jellyfin
      ? ours.replaceAll('Jellyfin', 'Plex').replaceAll('jellyfin', 'plex')
      : ours.replaceAll('Plex', 'Jellyfin').replaceAll('plex', 'jellyfin');

  final files = {..._shared('.'), ..._shared(twin)}.toList()..sort();
  if (args.contains('--copy')) {
    for (final path in files) {
      final theirs = File('$twin/$path');
      if (!File(path).existsSync()) {
        theirs.deleteSync();
        continue;
      }
      final examples = theirs.existsSync()
          ? _example.allMatches(theirs.readAsStringSync()).map((m) => m[0]!)
          : const <String>[];
      final left = examples.iterator;
      theirs.createSync(recursive: true);
      theirs.writeAsStringSync(
        translated(File(path).readAsStringSync()).replaceAllMapped(
          _example,
          (m) => left.moveNext() ? left.current : m[0]!,
        ),
      );
    }
    await Process.run('dart', ['format', 'lib'], workingDirectory: twin);
    stdout.writeln('Copied ${files.length} files to $twin: review its diff.');
    return;
  }

  var failed = false;
  for (final path in files) {
    final ours = File(path), theirs = File('$twin/$path');
    if (!ours.existsSync() || !theirs.existsSync()) {
      failed = true;
      stdout.writeln(
        'FAIL $path: only in ${ours.existsSync() ? 'this package' : twin}',
      );
      continue;
    }
    final a = _text(translated(ours.readAsStringSync()));
    final b = _text(theirs.readAsStringSync());
    if (a == b) continue;
    failed = true;
    var at = 0;
    while (at < a.length && at < b.length && a[at] == b[at]) {
      at++;
    }
    String near(String s) =>
        s.substring((at - 30).clamp(0, s.length), (at + 50).clamp(0, s.length));
    stdout.writeln(
      'FAIL $path\n  ours:   …${near(a)}…\n  theirs: …${near(b)}…',
    );
  }
  stdout.writeln(
    failed
        ? '\nThe shared code differs: make the change in both packages, or run '
              'this with --copy from the one that has it.'
        : 'The ${files.length} shared files are the same.',
  );
  if (failed) exitCode = 1;
}

Iterable<String> _shared(String root) => [
  'lib/io.dart',
  for (final f in Directory('$root/lib/src/shared').listSync())
    'lib/src/shared/${f.uri.pathSegments.last}',
];

/// [source] without its examples and its layout.
String _text(String source) => source
    .replaceAll(_example, '')
    // Marked as one, so that code is not the same as code commented out.
    .replaceAllMapped(_comment, (m) => '«${m[0]!.replaceAll(_slashes, '')}»')
    .replaceAll(_layout, '');
