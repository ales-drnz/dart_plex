// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import 'dart:convert';

import '../parsing/plex_json.dart';
import '../parsing/plex_parsing.dart';
import '../parsing/plex_xml.dart';
import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import '../plex_models.dart';
import '../shared/response.dart';

/// `/clients` and `/player/*` — the players on the server's network, and the
/// remote control of one.
///
/// The server only passes a command on, and each player decides which ones it
/// follows ([PlexRemotePlayer.capabilities]). For a player that the server
/// does not see (any more), a call throws a `notFound` exception.
///
/// **The server passes the token of the request on to the player**, so control
/// only the players of a network that you trust.
///
/// ```dart
/// final player = (await plex.players.list()).first;
/// await plex.players.pause(playerId: player.id);
/// ```
///
/// {@category Playback and play queues}
class PlexPlayersApi {
  final PlexConnection _http;
  int _commandId = 0;

  /// Construct from a [PlexConnection]. Typically obtained via
  /// [PlexClient.players].
  PlexPlayersApi(this._http);

  /// `GET /clients` — the players that the server can see now. A player shows
  /// itself only while it is open, and only if it lets others control it.
  Future<List<PlexRemotePlayer>> list() => _http.requestJson(
    '/clients',
    itemsOf('Server', PlexRemotePlayer.fromJson),
  );

  /// What the player says of itself; `null` when it does not say.
  Future<PlexRemotePlayer?> info({required String playerId}) async {
    final answer = _container(await _ask(playerId, 'resources'));
    return asObjectList(
      answer['Player'],
      PlexRemotePlayer.fromJson,
    ).firstOrNull;
  }

  /// What the player is playing: one entry for each kind of media that it can
  /// play, most of them stopped.
  ///
  /// [wait] answers only when something changes, or after a while.
  Future<List<PlexPlayerTimeline>> timeline({
    required String playerId,
    bool wait = false,
  }) async {
    final answer = await _ask(playerId, 'timeline/poll', {
      'wait': wait ? 1 : 0,
    });
    return asObjectList(
      _container(answer)['Timeline'],
      PlexPlayerTimeline.fromJson,
    );
  }

  /// Plays [key] on the player, from [offset]. [serverId] is the
  /// `machineIdentifier` that `server.identity()` gives.
  ///
  /// The player reads the item from the server at [address] and [port], so
  /// they have to be the ones that it can reach. [containerKey] is the play
  /// queue to play it from, such as `/playQueues/12`; many players need one.
  /// [token] is what the player signs in with: use a
  /// `server.transientToken()`, not the token of the user.
  Future<void> playMedia({
    required String playerId,
    required String key,
    required String serverId,
    required String address,
    int port = 32400,
    String protocol = 'http',
    Duration offset = Duration.zero,
    String? containerKey,
    String? token,
    String? type,
  }) => send(
    playerId: playerId,
    command: 'playback/playMedia',
    type: type,
    parameters: {
      'key': key,
      'offset': offset.inMilliseconds,
      'machineIdentifier': serverId,
      'address': address,
      'port': port,
      'protocol': protocol,
      'containerKey': containerKey,
      'token': token,
    },
  );

  /// Goes on after [pause].
  Future<void> play({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/play', type: type);

  /// Pauses.
  Future<void> pause({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/pause', type: type);

  /// Stops.
  Future<void> stop({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/stop', type: type);

  /// Goes to the next item.
  Future<void> skipNext({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/skipNext', type: type);

  /// Goes to the item before.
  Future<void> skipPrevious({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/skipPrevious', type: type);

  /// Goes to the item with this [key] in the play queue.
  Future<void> skipTo({
    required String playerId,
    required String key,
    String? type,
  }) => send(
    playerId: playerId,
    command: 'playback/skipTo',
    type: type,
    parameters: {'key': key},
  );

  /// Goes a step ahead, as far as the player makes it.
  Future<void> stepForward({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/stepForward', type: type);

  /// Goes a step back, as far as the player makes it.
  Future<void> stepBack({required String playerId, String? type}) =>
      send(playerId: playerId, command: 'playback/stepBack', type: type);

  /// Goes to [position] in the item.
  Future<void> seekTo({
    required String playerId,
    required Duration position,
    String? type,
  }) => send(
    playerId: playerId,
    command: 'playback/seekTo',
    type: type,
    parameters: {'offset': position.inMilliseconds},
  );

  /// Sets the [volume], from 0 to 100, the [shuffle] and the [repeat]. What is
  /// left out stays as it is.
  Future<void> setParameters({
    required String playerId,
    int? volume,
    bool? shuffle,
    PlexPlayerRepeat? repeat,
    String? type,
  }) => send(
    playerId: playerId,
    command: 'playback/setParameters',
    type: type,
    parameters: {
      'volume': volume,
      'shuffle': shuffle == null ? null : (shuffle ? 1 : 0),
      'repeat': repeat?.value,
    },
  );

  /// Chooses the streams, by the ids of `PlexStream.id`. `0` as
  /// [subtitleStreamId] turns the subtitles off.
  Future<void> setStreams({
    required String playerId,
    int? audioStreamId,
    int? subtitleStreamId,
    int? videoStreamId,
    String? type,
  }) => send(
    playerId: playerId,
    command: 'playback/setStreams',
    type: type,
    parameters: {
      'audioStreamID': audioStreamId,
      'subtitleStreamID': subtitleStreamId,
      'videoStreamID': videoStreamId,
    },
  );

  /// Has the player read its play queue again, after a change to it.
  Future<void> refreshPlayQueue({
    required String playerId,
    required int playQueueId,
    String? type,
  }) => send(
    playerId: playerId,
    command: 'playback/refreshPlayQueue',
    type: type,
    parameters: {'playQueueID': playQueueId},
  );

  /// Sends any other command: what follows `/player/` in the address, such as
  /// `navigation/home` or `playback/setRating`.
  ///
  /// [type] says which of several things that play at once is meant: `music`,
  /// `video` or `photo`. Parameters that are `null` are not sent.
  Future<void> send({
    required String playerId,
    required String command,
    Map<String, Object?> parameters = const {},
    String? type,
  }) async {
    await _ask(playerId, command, {...parameters, 'type': type}, 'POST');
  }

  /// A POST is not sent twice by the retries, so no command runs twice. The
  /// player gets a GET either way.
  Future<String> _ask(
    String playerId,
    String command, [
    Map<String, Object?> parameters = const {},
    String method = 'GET',
  ]) async {
    final answer = await _http.request<String>(
      '/player/$command',
      method: method,
      // A header by this name would need the server's consent in a browser.
      queryParameters: {
        'X-Plex-Target-Client-Identifier': playerId,
        // Players tell the commands of an app apart by their number.
        'commandID': ++_commandId,
        for (final MapEntry(:key, :value) in parameters.entries) key: ?value,
      },
      responseType: PlexResponseType.plain,
      coalesce: false,
    );
    return answer.data ?? '';
  }

  /// The `MediaContainer` of an answer. Players write XML, whatever the
  /// request accepts.
  static Map<String, Object?> _container(String text) {
    try {
      final json = looksLikeXml(text) ? plexXmlToJson(text) : jsonDecode(text);
      return asObject(asObject(json)?['MediaContainer']) ?? const {};
    } on FormatException catch (e) {
      throw PlexException(
        'The player answered something that cannot be read',
        type: PlexErrorType.parse,
        cause: e,
      );
    }
  }
}
