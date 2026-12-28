// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../api/plex_players_api.dart';
library;

import '../parsing/plex_json.dart';

/// What a player does when the play queue ends, for
/// [PlexPlayersApi.setParameters].
///
/// {@category Playback and play queues}
enum PlexPlayerRepeat {
  /// Stops at the end.
  off(0),

  /// Plays the same item again.
  one(1),

  /// Starts the play queue again.
  all(2);

  /// What travels.
  final int value;

  const PlexPlayerRepeat(this.value);
}

/// A player that the server can see (`/clients`).
///
/// {@category Playback and play queues}
final class PlexRemotePlayer {
  /// What the methods of [PlexPlayersApi] take as `playerId`.
  final String id;

  /// The name of the device.
  final String? name;

  /// The app, such as `Plexamp`.
  final String? product;

  /// The version of the app.
  final String? version;

  /// The kind of device, such as `pc`, `phone` or `stb`.
  final String? deviceClass;

  /// The address of the player on the server's network.
  final String? address;

  /// The port of the player.
  final int? port;

  /// What it can be asked to do: `playback`, `timeline`, `navigation`,
  /// `playqueues`, …
  final List<String> capabilities;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a player.
  const PlexRemotePlayer({
    required this.id,
    this.name,
    this.product,
    this.version,
    this.deviceClass,
    this.address,
    this.port,
    this.capabilities = const [],
    this.raw,
  });

  /// Parses one `Server` of `/clients`, or the `Player` that a player answers.
  factory PlexRemotePlayer.fromJson(Map<String, Object?> json) =>
      PlexRemotePlayer(
        id: asString(json['machineIdentifier']) ?? '',
        name: asString(json['name']) ?? asString(json['title']),
        product: asString(json['product']),
        version: asString(json['version']),
        deviceClass: asString(json['deviceClass']),
        address: asString(json['address']),
        port: asInt(json['port']),
        capabilities: [
          for (final c in (asString(json['protocolCapabilities']) ?? '').split(
            ',',
          ))
            if (c.trim().isNotEmpty) c.trim(),
        ],
        raw: kept(json),
      );
}

/// What a player is doing with one kind of media.
///
/// {@category Playback and play queues}
final class PlexPlayerTimeline {
  /// `music`, `video` or `photo`.
  final String type;

  /// `playing`, `paused`, `buffering` or `stopped`.
  final String state;

  /// Where it is in the item.
  final Duration? position;

  /// How long the item is.
  final Duration? duration;

  /// The item that plays.
  final String? ratingKey;

  /// The address of the item on its server.
  final String? key;

  /// The play queue that it plays from, such as `/playQueues/12`.
  final String? containerKey;

  /// The volume, from 0 to 100.
  final int? volume;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds an entry.
  const PlexPlayerTimeline({
    required this.type,
    required this.state,
    this.position,
    this.duration,
    this.ratingKey,
    this.key,
    this.containerKey,
    this.volume,
    this.raw,
  });

  /// Parses one `Timeline`.
  factory PlexPlayerTimeline.fromJson(Map<String, Object?> json) =>
      PlexPlayerTimeline(
        type: asString(json['type']) ?? '',
        state: asString(json['state']) ?? '',
        position: _time(json['time']),
        duration: _time(json['duration']),
        ratingKey: asString(json['ratingKey']),
        key: asString(json['key']),
        containerKey: asString(json['containerKey']),
        volume: asInt(json['volume']),
        raw: kept(json),
      );

  static Duration? _time(Object? value) {
    final ms = asInt(value);
    return ms == null ? null : Duration(milliseconds: ms);
  }
}
