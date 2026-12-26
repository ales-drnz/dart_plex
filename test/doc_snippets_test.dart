// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The Dart snippets of the README, of the guides in `doc/` and of the
/// current chapter of MIGRATION.md, analysed against the library: a
/// method renamed or removed fails here, with the page and the line.
///
/// A snippet sees the names the snippets above it on the same page
/// declare, and the stand-ins of `_helpers/snippet_names.dart` for what
/// belongs to the app: add a name there when a new snippet needs one. A
/// line that ends with `// before` is left out: it shows the old code.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

const _package = 'dart_plex';

/// What a snippet may do without being wrong. A deprecated name is wrong.
const _options = '''
analyzer:
  errors:
    dead_code: ignore
    deprecated_member_use: error
    duplicate_import: ignore
    unused_element: ignore
    unused_import: ignore
    unused_local_variable: ignore
''';

/// A page turned into a Dart library: the lines, and for each the line of
/// the page it comes from, or 0.
typedef _Library = ({List<String> lines, List<int> origin});

typedef _Block = List<(String, int)>;

/// The Dart blocks of [page], and its imports apart.
({List<_Block> blocks, _Block imports}) _read(
  String page, {
  bool firstChapter = false,
}) {
  final blocks = <_Block>[];
  final imports = <(String, int)>[];
  final text = File(page).readAsLinesSync();
  for (var i = 0; i < text.length; i++) {
    if (firstChapter && i > 0 && text[i].startsWith('# ')) break;
    if (text[i].trim() != '```dart') continue;
    final block = <(String, int)>[];
    for (i++; text[i].trim() != '```'; i++) {
      if (text[i].trimRight().endsWith('// before')) continue;
      (text[i].startsWith('import ') ? imports : block).add((text[i], i + 1));
    }
    blocks.add(block);
  }
  return (blocks: blocks, imports: imports);
}

final _type = RegExp(r'^(abstract |final |sealed )*(class|enum|mixin) ');
final _function = RegExp(r'^[A-Za-z][\w<>?, ]* \w+(<\w+>)?\(.*(\{|=>|\()$');

/// [block] with the functions it declares before its statements: a page
/// may show the call first.
_Block _functionsFirst(_Block block) {
  final functions = <(String, int)>[];
  final rest = <(String, int)>[];
  var inside = false;
  for (final line in block) {
    inside = inside || (_function.hasMatch(line.$1) && !_isCall(line.$1));
    (inside ? functions : rest).add(line);
    if (line.$1.startsWith('}') && !line.$1.endsWith('{') ||
        !line.$1.startsWith('}') && line.$1.endsWith(';')) {
      if (_closes(functions)) inside = false;
    }
  }
  return [...functions, ...rest];
}

bool _isCall(String line) => RegExp(
  r'^(await|return|final|for|if|else|while|switch|try) ',
).hasMatch(line);

/// Whether the brackets of [lines] are balanced.
bool _closes(_Block lines) {
  final text = lines.map((l) => l.$1).join('\n');
  int count(String c) => c.allMatches(text).length;
  return count('{') == count('}') && count('(') == count(')');
}

/// The blocks of a page as one library. With [chained] each block is a
/// scope inside the one before it: it sees the names above it and may
/// declare them again. Without, each is a function of its own. Types only
/// exist at the top level, so a block with one goes there.
_Library _library(
  ({List<_Block> blocks, _Block imports}) page, {
  required bool chained,
}) {
  final types = <(String, int)>[];
  final body = <(String, int)>[];
  var open = 0;
  for (final (i, block) in page.blocks.indexed) {
    if (block.any((l) => _type.hasMatch(l.$1))) {
      types.addAll(block);
      continue;
    }
    if (chained) {
      body.add(('{', 0));
      open++;
    } else {
      body.add(('Future<dynamic> block$i() async {', 0));
    }
    // The semicolon ends a snippet that is only an expression.
    body
      ..addAll(chained ? block : _functionsFirst(block))
      ..add((chained ? ';' : ';}', 0));
  }
  final all = <(String, int)>[
    for (final library in _imports) ("import '$library';", 0),
    ...page.imports,
    ...types,
    if (chained) ('Future<dynamic> page() async {', 0),
    ...body,
    if (chained) ('}' * (open + 1), 0),
  ];
  return (
    lines: [for (final (line, _) in all) line],
    origin: [for (final (_, n) in all) n],
  );
}

const _imports = [
  'dart:async',
  'dart:convert',
  'dart:io',
  'dart:math',
  'dart:typed_data',
  'package:$_package/$_package.dart',
  'package:$_package/io.dart',
  'snippet_names.dart',
];

/// The package configuration of this checkout for a project in another
/// directory.
String _packageConfig() {
  final file = File('.dart_tool/package_config.json').absolute;
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final packages = (json['packages']! as List).cast<Map<String, Object?>>();
  for (final p in packages) {
    p['rootUri'] = file.uri.resolve(p['rootUri']! as String).toString();
  }
  final own = packages.firstWhere((p) => p['name'] == _package);
  packages.add({...own, 'name': 'snippets', 'rootUri': '../'});
  return jsonEncode(json);
}

void main() {
  test('the snippets of the pages compile', () async {
    final guides = [
      for (final f in Directory('doc').listSync())
        if (f.path.endsWith('.md')) 'doc/${f.uri.pathSegments.last}',
    ]..sort();
    final pages = {
      'README.md': _read('README.md'),
      'MIGRATION.md': _read('MIGRATION.md', firstChapter: true),
      for (final guide in guides) guide: _read(guide),
    };
    expect(
      pages.values.expand((p) => p.blocks),
      hasLength(greaterThan(80)),
      reason: 'the pages have almost no snippets: did the fences change?',
    );

    final dir = Directory.systemTemp.createTempSync('doc_snippets');
    addTearDown(() => dir.deleteSync(recursive: true));
    void write(String path, String text) => File('${dir.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    write('.dart_tool/package_config.json', _packageConfig());
    write('analysis_options.yaml', _options);
    write(
      'snippet_names.dart',
      File('test/_helpers/snippet_names.dart').readAsStringSync(),
    );
    // Each page twice: some snippets go on from the one above, others use
    // the same name for something else, or a function before they declare
    // it. A line is wrong when it fails in both.
    final sources = <String, (String page, _Library library)>{};
    for (final MapEntry(key: page, value: content) in pages.entries) {
      final name = page.toLowerCase().replaceAll(RegExp('[/.]'), '_');
      for (final chained in [true, false]) {
        final library = _library(content, chained: chained);
        final file = '${name}_${chained ? 'page' : 'blocks'}.dart';
        sources[file] = (page, library);
        write(file, library.lines.join('\n'));
      }
    }

    final result = await Process.run(Platform.resolvedExecutable, [
      'analyze',
      '--format=machine',
      dir.path,
    ]);
    final output = '${result.stdout}${result.stderr}';
    // SEVERITY|TYPE|CODE|FILE|LINE|COLUMN|LENGTH|MESSAGE
    final found = <String, Map<String, String>>{};
    for (final line in const LineSplitter().convert(output)) {
      final parts = line.split('|');
      if (parts.length < 8) continue;
      final file = parts[3].split(RegExp(r'[/\\]+')).last;
      final source = sources[file];
      final at = source == null
          ? '$file:${parts[4]}'
          : '${source.$1}:${source.$2.origin[int.parse(parts[4]) - 1]}';
      (found[at] ??= {})[file] = parts.sublist(7).join('|');
    }
    final problems = [
      for (final MapEntry(key: at, value: byFile) in found.entries)
        if (byFile.length == 2 || !at.contains('.md:'))
          '$at: ${byFile.values.first}',
    ];
    expect(problems.isEmpty, isTrue, reason: problems.join('\n'));
    // Exit code 64 and the like: the analyzer did not run.
    expect(result.exitCode, lessThan(4), reason: output);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
