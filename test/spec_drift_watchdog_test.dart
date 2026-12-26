// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

@TestOn('vm')
library;

import 'package:test/test.dart';

import '_helpers/spec_coverage.dart';
import '_helpers/spec_watchdog.dart';

/// Two checks on the pinned Plex OpenAPI spec (`docs/plex-api-spec.yaml`):
///
/// 1. **Local coverage**, on every `dart test`, offline: an approximate
///    static count of the spec paths `lib/src/api/` references, with a
///    floor, and a sanity floor on the pinned spec's operation count
///    (guards against a corrupted or truncated copy parsing to nothing).
///    Lossy by design: a sudden drop is the signal worth investigating.
/// 2. **Upstream drift**, tagged `network` and skipped by default: fetches
///    the community spec at <https://github.com/LukeHagar/plex-api-spec>
///    and fails, naming them, when it has operations the pinned one lacks
///    or the other way round. Run it with
///    `dart test -P network test/spec_drift_watchdog_test.dart`; CI does
///    on a schedule, so a red weekly run means the pinned spec is due for
///    a refresh.
///    Parameters, fields and enum values that differ are printed as a
///    warning and do not fail it.
///
/// Real correctness is enforced by the integration tests in
/// `test/integration/`, which exercise the library against a real Plex
/// Media Server in Docker.
void main() {
  test(
    'the pinned spec has the operations of the upstream one',
    () async {
      final report = await runPlexSpecWatchdog(force: true);
      expect(
        report.offline,
        isFalse,
        reason: 'the upstream spec could not be fetched',
      );
      // ignore: avoid_print
      print(report.render());
      expect(report.pinnedCount, greaterThan(200));
      const reason =
          'the upstream plex-api-spec differs from docs/plex-api-spec.yaml: '
          'refresh the pinned spec, then wrap the new routes';
      expect(report.added, isEmpty, reason: reason);
      expect(report.removed, isEmpty, reason: reason);
    },
    tags: 'network',
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test('pinned spec and local coverage floors', () async {
    final pinnedCount = pinnedSpecOperationCount();

    // Sanity floor: the pinned spec is read from disk unconditionally
    // (independent of network availability). If it ever parses to far
    // fewer ops than the vendored spec actually contains, the pinned
    // `docs/plex-api-spec.yaml` is likely corrupted, truncated, or its
    // structure changed — otherwise the watchdog would silently report
    // "up to date (0 ops)".
    expect(
      pinnedCount,
      greaterThan(200),
      reason:
          'pinned Plex spec parsed to too few ops (the pin has 406) — '
          'likely corrupted or schema changed',
    );

    final cov = computePlexLocalCoverage();
    final ratio = cov.total == 0 ? 0.0 : cov.matched / cov.total;
    final pct = ratio * 100;
    // ignore: avoid_print
    print(
      'ℹ Local static coverage: ${cov.matched}/${cov.total} spec paths '
      'referenced in lib/src/api/ (~${pct.toStringAsFixed(0)}%, approximate)',
    );

    // Local coverage is a real regression tripwire (not just printed):
    // removing a meaningful chunk of the typed wrappers drops this ratio
    // below the committed floor and fails CI — the "sudden drop is the
    // signal" mechanism the docstring promises.
    expect(
      ratio,
      greaterThan(plexLocalCoverageFloor),
      reason:
          'local static coverage (${cov.matched}/${cov.total}) fell below '
          'the $plexLocalCoverageFloor floor — typed API wrappers may have '
          'been removed; if intentional, update plexLocalCoverageFloor in '
          'test/_helpers/spec_coverage.dart',
    );
  }, timeout: const Timeout(Duration(seconds: 30)));
}
