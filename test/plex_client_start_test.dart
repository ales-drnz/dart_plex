// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The `baseUrl` and `accessToken` of the [PlexClient] constructor: the
/// client starts as after `connect`.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  PlexClient client({String? baseUrl, String? accessToken}) => PlexClient(
    credentials: testCredentials,
    baseUrl: baseUrl,
    accessToken: accessToken,
    httpClient: CapturingAdapter(),
  );

  final refused = throwsA(
    isA<PlexException>().having((e) => e.type, 'type', PlexErrorType.state),
  );

  test('with both it is connected and signed in', () {
    final plex = client(
      baseUrl: 'http://192.168.1.10:32400/',
      accessToken: 'tok',
    );
    expect(plex.baseUrl, 'http://192.168.1.10:32400');
    expect(plex.token, 'tok');
    expect(plex.isAuthenticated, isTrue);
  });

  test('each stands alone, and without them the client is empty', () {
    final server = client(baseUrl: 'http://192.168.1.10:32400');
    expect((server.baseUrl, server.token), ('http://192.168.1.10:32400', null));

    final user = client(accessToken: 'tok');
    expect((user.baseUrl, user.token, user.accountToken), (null, 'tok', 'tok'));

    expect((client().baseUrl, client().token), (null, null));
  });

  test('what connect refuses is refused', () {
    expect(() => client(baseUrl: '192.168.1.10:32400'), refused);
    expect(() => client(accessToken: 'tok\n'), refused);
  });
}
