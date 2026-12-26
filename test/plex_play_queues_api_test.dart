// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  test('get reads the queue around its items', () async {
    // As PMS 1.43.6 answers.
    final server = CapturingAdapter({
      'MediaContainer': {
        'size': 1,
        'playQueueID': 6,
        'playQueueSelectedItemID': 19,
        'playQueueSelectedItemOffset': 7,
        'playQueueSelectedMetadataItemID': '3',
        'playQueueShuffled': true,
        'playQueueTotalCount': 30,
        'playQueueVersion': 2,
        'Metadata': [
          {'playQueueItemID': 19, 'ratingKey': '3', 'type': 'track'},
        ],
      },
    });
    final queue = await testClient(
      server,
    ).playQueues.get(playQueueId: 6, center: 19, window: 1);

    expect(server.last!.method, 'GET');
    expect(server.last!.uri.path, '/playQueues/6');
    expect(server.last!.queryParameters, {
      'includeChapters': '0',
      'center': '19',
      'window': '1',
    });
    expect(queue!.id, 6);
    expect(queue.totalCount, 30);
    expect(queue.selectedItemId, 19);
    expect(queue.selectedItemOffset, 7);
    expect(queue.shuffled, isTrue);
    expect(queue.version, 2);
    expect(queue.items.single.playQueueItemId, 19);
  });

  test('an empty queue has no total, as PMS 1.43.6 answers', () async {
    final queue = await testClient(
      CapturingAdapter({
        'MediaContainer': {
          'size': 0,
          'playQueueID': 1,
          'playQueueShuffled': false,
          'playQueueVersion': -1,
        },
      }),
    ).playQueues.get(playQueueId: 1);
    expect(queue!.totalCount, isNull);
    expect(queue.selectedItemOffset, isNull);
    expect(queue.items, isEmpty);
  });

  test('a queue the server does not have is null', () async {
    final server = CapturingAdapter()
      ..respond = (_) => CannedResponse(404, const []);
    expect(await testClient(server).playQueues.get(playQueueId: 9), isNull);
  });
}
