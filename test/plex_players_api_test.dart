// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The players on the network: what is sent, and what is read from the XML
/// that a player answers.
library;

import 'dart:convert';

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';
import '_helpers/wire_calls.dart';

void main() {
  late CapturingAdapter adapter;
  late PlexClient plex;

  setUp(() {
    adapter = CapturingAdapter();
    plex = testClient(adapter);
  });

  void answerXml(String xml) =>
      adapter.respond = (_) =>
          CannedResponse(200, utf8.encode(xml), contentType: 'text/xml');

  // What PMS 1.43.2 answered for a player of our own.
  test('list reads the players the server sees', () async {
    adapter.respond = (_) => CannedResponse.json(const {
      'MediaContainer': {
        'size': 1,
        'Server': [
          {
            'name': 'Fake',
            'host': '172.18.0.3',
            'address': '172.18.0.3',
            'port': 3005,
            'machineIdentifier': 'fake-player-1',
            'version': '1.0',
            'protocol': 'plex',
            'product': 'Fake',
            'deviceClass': 'pc',
            'protocolVersion': '1',
            'protocolCapabilities': 'timeline,playback,navigation',
          },
        ],
      },
    });
    final player = (await plex.players.list()).single;
    expect(adapter.last!.uri.path, '/clients');
    expect(player.id, 'fake-player-1');
    expect(player.name, 'Fake');
    expect(player.port, 3005);
    expect(player.capabilities, ['timeline', 'playback', 'navigation']);
  });

  test('timeline and info read the XML of the player', () async {
    answerXml(
      '<?xml version="1.0"?><MediaContainer commandID="7">'
      '<Timeline type="music" state="playing" time="1000" duration="3000" '
      'ratingKey="5" key="/library/metadata/5" '
      'containerKey="/playQueues/1?own=1&amp;x=&#50;" volume="80"/>'
      '<Timeline state="stopped" type="video"/></MediaContainer>',
    );
    final [music, video] = await plex.players.timeline(playerId: 'p 1');
    expect(adapter.last!.method, 'GET');
    expect(adapter.last!.uri.path, '/player/timeline/poll');
    expect(
      adapter.last!.queryParameters,
      containsPair('X-Plex-Target-Client-Identifier', 'p 1'),
    );
    expect(music.position, const Duration(seconds: 1));
    expect(music.duration, const Duration(seconds: 3));
    expect(music.containerKey, '/playQueues/1?own=1&x=2');
    expect(music.volume, 80);
    expect(
      (video.type, video.state, video.position),
      ('video', 'stopped', null),
    );

    answerXml(
      "<MediaContainer><Player title='A > B' machineIdentifier='p' "
      "protocolCapabilities='playback'/></MediaContainer>",
    );
    final info = await plex.players.info(playerId: 'p');
    expect((info?.id, info?.name), ('p', 'A > B'));
    expect(info?.capabilities, ['playback']);
    answerXml('<MediaContainer/>');
    expect(await plex.players.info(playerId: 'p'), isNull);
    answerXml('not a player');
    await expectLater(plex.players.info(playerId: 'p'), throwsParseError);
  });

  test('a command is a POST with a number of its own', () async {
    answerXml('<Response code="200" status="OK"/>');
    await plex.players.pause(playerId: 'p', type: 'music');
    await plex.players.seekTo(
      playerId: 'p',
      position: const Duration(seconds: 2),
    );
    await plex.players.setParameters(
      playerId: 'p',
      shuffle: false,
      repeat: PlexPlayerRepeat.all,
    );
    const target = {'X-Plex-Target-Client-Identifier': 'p'};
    final sent = {
      for (final r in adapter.requests)
        '${r.method} ${r.uri.path}': r.queryParameters,
    };
    expect(sent, {
      'POST /player/playback/pause': {
        ...target,
        'commandID': '1',
        'type': 'music',
      },
      'POST /player/playback/seekTo': {
        ...target,
        'commandID': '2',
        'offset': '2000',
      },
      'POST /player/playback/setParameters': {
        ...target,
        'commandID': '3',
        'shuffle': '0',
        'repeat': '2',
      },
    });
  });
}
