// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// A refused token and a refused permission, told apart.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

void main() {
  PlexException answer(int status) => PlexException(
    'HTTP $status',
    type: PlexErrorType.fromHttpStatus(status),
    statusCode: status,
  );

  test('a 403 is not a refused session', () {
    final e = answer(403);
    expect(e.isAuthError, isTrue);
    expect(e.isForbidden, isTrue);
    expect(e.isSessionRefused, isFalse);
  });

  test('a 401 and a 498 are a refused session', () {
    for (final status in const [401, 498]) {
      final e = answer(status);
      expect(e.isAuthError, isTrue, reason: '$status');
      expect(e.isSessionRefused, isTrue, reason: '$status');
      expect(e.isForbidden, isFalse, reason: '$status');
    }
  });

  test('any other error is neither', () {
    for (final e in [
      answer(404),
      answer(500),
      const PlexException('off', type: PlexErrorType.connection),
      // The account needs a pass: the user may do it, once they have one.
      const PlexException(
        'HTTP 403',
        type: PlexErrorType.passRequired,
        statusCode: 403,
      ),
    ]) {
      expect(e.isSessionRefused, isFalse, reason: '$e');
      expect(e.isForbidden, isFalse, reason: '$e');
    }
  });
}
