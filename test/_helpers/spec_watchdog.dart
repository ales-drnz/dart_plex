// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:yaml/yaml.dart';

import 'spec_details.dart';

/// Lightweight watchdog that detects drift between the pinned Plex
/// OpenAPI spec in `docs/plex-api-spec.yaml` and the upstream copy
/// in <https://github.com/LukeHagar/plex-api-spec>.
///
/// Used by the `network`-tagged test of
/// `test/spec_drift_watchdog_test.dart`, which fails when the operations differ; parameters
/// and fields that differ are printed.
/// Uses a 24h on-disk cache (`test/.spec_cache/`) so repeated runs don't
/// hammer the network (`force` fetches anyway, and falls back to the
/// cache only when the fetch fails). With no network and no cache the
/// upstream copy is unknown: [PlexSpecDriftReport.offline] is set.
/// `PLEX_SPEC_OFFLINE=1` skips the fetch.

const String _upstreamUrl =
    'https://raw.githubusercontent.com/LukeHagar/plex-api-spec/main/plex-api-spec.yaml';

/// Upstream commit the pinned copy in `docs/plex-api-spec.yaml` was taken
/// (2026-11-07): 345 paths / 406 operations, sha256
/// `2426cccbca43003ff23c40781e3b2e6d57d6d1b523fcf442099db1f65ea282bb`.
/// The file is tracked (the contract test reads it) and left out of the
/// published package by `.pubignore`. To re-pin, fetch it with:
///
/// ```sh
/// curl -sSL -o docs/plex-api-spec.yaml \
///   https://raw.githubusercontent.com/LukeHagar/plex-api-spec/$pinnedSpecCommit/plex-api-spec.yaml
/// ```
///
/// and run the contract and coverage tests.
///
/// The other pinned document, `docs/plex-official-openapi.json`, is Plex's
/// own, version 1.2.5 with 273 operations, downloaded from
/// <https://developer.plex.tv/pms/> and kept as it came: sha256
/// `0f81ebab5ee01ef3137d3b191279850878857eba600dbdfd458b3a08df2b5a39`.
/// Nothing watches it: that page has no address for the file alone.
const String pinnedSpecCommit = '23137a920c17';
const String _pinnedPath = 'docs/plex-api-spec.yaml';
const String _cacheDir = 'test/.spec_cache';
const Duration _cacheTtl = Duration(hours: 24);

class _Endpoint {
  final String method;
  final String path;
  final String? operationId;
  const _Endpoint(this.method, this.path, this.operationId);
  String get signature => '$method $path';
}

class PlexSpecDriftReport {
  final int pinnedCount;
  final int latestCount;

  /// Formatted lines like `"POST /library/refresh  (refreshLibrary)"`.
  final List<String> added;

  /// Formatted lines like `"GET /old/endpoint  (oldOp)"`.
  final List<String> removed;

  /// Parameters, fields and enum values that differ, a line each: news to
  /// read, not a failure.
  final List<String> details;
  final bool fromCache;

  /// No upstream copy could be read: no network and no cache.
  final bool offline;

  const PlexSpecDriftReport({
    required this.pinnedCount,
    required this.latestCount,
    required this.added,
    required this.removed,
    required this.details,
    required this.fromCache,
    this.offline = false,
  });

  bool get hasChanges => added.isNotEmpty || removed.isNotEmpty;

  String render() {
    final buf = StringBuffer();
    if (!hasChanges) {
      buf.writeln(
        '✓ dart_plex spec is up to date '
        '(${fromCache ? 'cached' : 'fetched'}, $pinnedCount ops)',
      );
      _renderDetails(buf);
      return buf.toString();
    }
    buf
      ..writeln()
      ..writeln('━━━ Upstream Plex spec drift ━━━')
      ..writeln('  Pinned: $_pinnedPath ($pinnedCount ops)')
      ..writeln(
        '  Latest: ${fromCache ? 'cache' : 'fresh'} ($latestCount ops)',
      );
    if (added.isNotEmpty) {
      buf.writeln(
        '  + ${added.length} new endpoint${added.length == 1 ? '' : 's'}:',
      );
      for (final line in added.take(20)) {
        buf.writeln('      $line');
      }
      if (added.length > 20) {
        buf.writeln('      ... and ${added.length - 20} more');
      }
    }
    if (removed.isNotEmpty) {
      buf.writeln(
        '  - ${removed.length} removed endpoint${removed.length == 1 ? '' : 's'}:',
      );
      for (final line in removed.take(20)) {
        buf.writeln('      $line');
      }
      if (removed.length > 20) {
        buf.writeln('      ... and ${removed.length - 20} more');
      }
    }
    _renderDetails(buf);
    buf
      ..writeln(
        '  → Refresh the pinned spec, review the diff, update wrappers.',
      )
      ..writeln('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
      ..writeln();
    return buf.toString();
  }

  void _renderDetails(StringBuffer buf) {
    if (details.isEmpty) return;
    final title =
        'parameters and fields that differ upstream: ${details.length}';
    // GitHub shows this line on the page of the run, which stays green.
    if (Platform.environment['GITHUB_ACTIONS'] == 'true') {
      buf.writeln('::warning::$title');
    }
    buf.writeln('⚠ $title (+ new, - gone, ~ changed)');
    for (final line in details.take(60)) {
      buf.writeln('      $line');
    }
    if (details.length > 60) {
      buf.writeln('      ... and ${details.length - 60} more');
    }
  }
}

/// The operations in the pinned spec, read from disk only.
int pinnedSpecOperationCount() =>
    _parseEndpoints(loadYaml(File(_pinnedPath).readAsStringSync())).length;

Future<PlexSpecDriftReport> runPlexSpecWatchdog({bool force = false}) async {
  final cacheFile = File('$_cacheDir/plex.cache');
  final stampFile = File('$_cacheDir/plex.stamp');

  String? latestRaw;
  var fromCache = false;

  final skipFetch = Platform.environment['PLEX_SPEC_OFFLINE'] == '1';
  final cacheFresh = !force && _isCacheFresh(stampFile);
  if ((cacheFresh || skipFetch) && cacheFile.existsSync()) {
    latestRaw = await cacheFile.readAsString();
    fromCache = true;
  } else if (skipFetch) {
    // Offline by request, and nothing cached.
  } else {
    try {
      final res = await http
          .get(Uri.parse(_upstreamUrl))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        latestRaw = res.body;
        await Directory(_cacheDir).create(recursive: true);
        await cacheFile.writeAsString(latestRaw);
        await stampFile.writeAsString(DateTime.now().toUtc().toIso8601String());
      } else if (cacheFile.existsSync()) {
        latestRaw = await cacheFile.readAsString();
        fromCache = true;
      }
    } catch (_) {
      if (cacheFile.existsSync()) {
        latestRaw = await cacheFile.readAsString();
        fromCache = true;
      }
    }
  }

  final pinnedRaw = await File(_pinnedPath).readAsString();
  final Object? pinnedSpec = loadYaml(pinnedRaw);
  final Object? latestSpec = latestRaw == null ? null : loadYaml(latestRaw);
  final pinned = _parseEndpoints(pinnedSpec);
  final latest = _parseEndpoints(latestSpec);

  final pinnedSet = pinned.map((e) => e.signature).toSet();
  final latestSet = latest.map((e) => e.signature).toSet();

  return PlexSpecDriftReport(
    pinnedCount: pinned.length,
    latestCount: latest.length,
    added: latest
        .where((e) => !pinnedSet.contains(e.signature))
        .map(_formatEndpoint)
        .toList(),
    removed: pinned
        .where((e) => !latestSet.contains(e.signature))
        .map(_formatEndpoint)
        .toList(),
    details: latestSpec == null
        ? const []
        : specDetailChanges(pinnedSpec, latestSpec),
    fromCache: fromCache,
    offline: latestRaw == null,
  );
}

String _formatEndpoint(_Endpoint e) =>
    '${e.method.padRight(6)} ${e.path}'
    '${e.operationId == null ? '' : '  (${e.operationId})'}';

bool _isCacheFresh(File stampFile) {
  if (!stampFile.existsSync()) return false;
  try {
    final stamp = DateTime.parse(stampFile.readAsStringSync());
    return DateTime.now().toUtc().difference(stamp) < _cacheTtl;
  } catch (_) {
    return false;
  }
}

Set<_Endpoint> _parseEndpoints(Object? decoded) {
  if (decoded is! Map) return const {};
  final paths = decoded['paths'];
  if (paths is! Map) return const {};
  final out = <_Endpoint>{};
  paths.forEach((path, ops) {
    if (path is! String || ops is! Map) return;
    ops.forEach((method, op) {
      if (method is! String) return;
      final m = method.toLowerCase();
      if (!{'get', 'post', 'put', 'delete', 'patch'}.contains(m)) return;
      String? opId;
      if (op is Map && op['operationId'] is String) {
        opId = op['operationId'] as String;
      }
      out.add(_Endpoint(m.toUpperCase(), path, opId));
    });
  });
  return out;
}
