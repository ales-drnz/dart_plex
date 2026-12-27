@TestOn('vm')
library;

import 'dart:io';

import 'package:dart_plex/src/shared/platform_io.dart';
import 'package:test/test.dart';

/// Requests that time out in the same turn of the event loop. Called
/// directly: real timeouts share a turn only now and then.
class _Recorder implements HttpClient {
  final set = <Duration>[];
  @override
  Duration get idleTimeout => set.lastOrNull ?? const Duration(seconds: 15);
  @override
  set idleTimeout(Duration value) => set.add(value);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Overrides extends HttpOverrides {
  final HttpClient client;
  _Overrides(this.client);
  @override
  HttpClient createHttpClient(SecurityContext? context) => client;
}

/// What an app may use in place of the real one in its tests.
class _Bare implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation i) =>
      i.memberName == #idleTimeout ? throw UnimplementedError() : null;
}

void main() {
  test('a client stands on an HttpClient without idleTimeout', () {
    HttpOverrides.runWithHttpOverrides(
      () => createDefaultClient(const Duration(seconds: 1)),
      _Overrides(_Bare()),
    );
  });

  test('closed together, the idle time comes back once, at the end', () async {
    final inner = _Recorder();
    final client = HttpOverrides.runWithHttpOverrides(
      () => createDefaultClient(const Duration(seconds: 1)),
      _Overrides(inner),
    );
    await Future.wait([
      closeIdleConnections(client),
      closeIdleConnections(client),
    ]);
    expect(inner.set, [
      Duration.zero,
      Duration.zero,
      const Duration(seconds: 15),
    ]);
  });
}
