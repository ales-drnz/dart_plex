// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Typed server events, decoded from the notification stream.
///
/// The shapes follow frames captured from PMS 1.43.2 (fixtures in
/// `test/fixtures/notifications/`), not only the API document: the server
/// sends ids as strings where the document says integers, and fields the
/// document leaves out (`parentItemID`, `mediaState`, `Context`).
library;

import 'parsing/plex_json.dart';
import 'plex_models.dart';

/// One event from the notification stream. Switch over the subtypes:
///
/// ```dart
/// final socket = await plex.notifications.connectWebSocket();
/// socket.events().listen((event) {
///   switch (event) {
///     case PlexLibraryItemEvent(:final itemId, isDeleted: true):
///       cache.drop(itemId);
///     case PlexLibraryItemEvent(:final itemId, :final updatedAt):
///       cache.refresh(itemId, updatedAt);
///     case PlexPlaySessionEvent(:final ratingKey, :final state):
///       nowPlaying.update(ratingKey, state);
///     case PlexActivityEvent(isLibraryScan: true, :final isEnded):
///       if (isEnded) library.reload();
///     case _:
///   }
/// });
/// ```
///
/// {@category Events and downloads}
sealed class PlexEvent {
  /// The entry as the server sent it.
  final Map<String, Object?> raw;

  const PlexEvent(this.raw);

  /// Decodes every entry of one notification frame — a frame can carry
  /// several. [type] is the frame's `type` discriminator and [container]
  /// the frame body (the `NotificationContainer`).
  static List<PlexEvent> fromFrame(
    String type,
    Map<String, Object?> container,
  ) {
    List<Map<String, Object?>> entries(String key) =>
        asObjectList(container[key], (e) => e);

    switch (type) {
      case 'playing':
        return [
          for (final e in entries('PlaySessionStateNotification'))
            PlexPlaySessionEvent.fromJson(e),
        ];
      case 'timeline':
        return [
          for (final e in entries('TimelineEntry'))
            PlexLibraryItemEvent.fromJson(e),
        ];
      case 'activity':
        return [
          for (final e in entries('ActivityNotification'))
            PlexActivityEvent.fromJson(e),
        ];
      case 'status':
        return [
          for (final e in entries('StatusNotification'))
            PlexStatusEvent.fromJson(e),
        ];
      default:
        return [PlexUnknownEvent(type, container)];
    }
  }
}

/// A player's play state changed (frame type `playing`): playing, paused,
/// stopped or buffering — the same reports a client sends with
/// `PlexPlaybackApi.timeline`, as the server saw them.
///
/// {@category Events and downloads}
final class PlexPlaySessionEvent extends PlexEvent {
  /// The server's session id (also on `/status/sessions`).
  final String? sessionKey;

  /// `X-Plex-Client-Identifier` of the player.
  final String? clientIdentifier;

  /// Rating key of the item being played.
  final String ratingKey;

  /// `/library/metadata/{ratingKey}`.
  final String? key;

  /// The play state the player reported.
  final PlexPlayState state;

  /// Playhead in milliseconds.
  final int? viewOffsetMs;

  /// The play queue entry, when the player plays a server-side queue.
  final int? playQueueItemId;

  /// The play queue, when the player plays a server-side queue.
  final int? playQueueId;

  /// Decodes a `PlaySessionStateNotification` entry.
  PlexPlaySessionEvent.fromJson(super.raw)
    : sessionKey = asString(raw['sessionKey']),
      clientIdentifier = asString(raw['clientIdentifier']),
      ratingKey = asString(raw['ratingKey']) ?? '',
      key = asString(raw['key']),
      state = PlexPlayState.fromWire(asString(raw['state'])),
      viewOffsetMs = asInt(raw['viewOffset']),
      playQueueItemId = asInt(raw['playQueueItemID']),
      playQueueId = asInt(raw['playQueueID']);

  @override
  String toString() =>
      'PlexPlaySessionEvent(${state.name}, item $ratingKey'
      '${viewOffsetMs == null ? '' : ', $viewOffsetMs ms'})';
}

/// Play state of a session.
///
/// {@category Playback and play queues}
enum PlexPlayState {
  /// `playing`
  playing('playing'),

  /// `paused`
  paused('paused'),

  /// `buffering`
  buffering('buffering'),

  /// `stopped`
  stopped('stopped'),

  /// Anything else the server may send.
  unknown('');

  /// The wire value.
  final String wire;

  const PlexPlayState(this.wire);

  /// The state for [value]; [unknown] when unrecognised.
  static PlexPlayState fromWire(String? value) => values.firstWhere(
    (s) => s.wire == value && s != unknown,
    orElse: () => unknown,
  );
}

/// A library item was created, changed, analysed or deleted (frame type
/// `timeline`).
///
/// One change arrives as several events as the item moves through
/// [state]: a new track goes `created` (0) → (1) → `loading` (4) → ready
/// (5); a deleted one arrives once with state 9. New artwork arrives as a
/// ready (5) event with a new [updatedAt] — compare it with the item's
/// thumb version to know the cover changed.
///
/// {@category Events and downloads}
final class PlexLibraryItemEvent extends PlexEvent {
  /// Rating key of the item.
  final String itemId;

  /// Rating key of its parent (a track's album), when sent.
  final String? parentItemId;

  /// Rating key of its root (a track's artist), when sent.
  final String? rootItemId;

  /// The library section, as its id string.
  final String? sectionId;

  /// The item kind; [PlexMetadataType.unknown] when not sent.
  final PlexMetadataType type;

  /// `"Artist / Album (track n)"`-style display title; may be empty on the
  /// first `created` event.
  final String title;

  /// The server's processing state (see [isReady], [isDeleted]).
  final int? state;

  /// `created`, `processing`, `loading`, `deleted`, … when sent.
  final String? metadataState;

  /// `analyzing`, … when the media is being analysed.
  final String? mediaState;

  /// When the item last changed.
  final DateTime? updatedAt;

  /// Decodes a `TimelineEntry`.
  PlexLibraryItemEvent.fromJson(super.raw)
    : itemId = asString(raw['itemID']) ?? '',
      parentItemId = asString(raw['parentItemID']),
      rootItemId = asString(raw['rootItemID']),
      sectionId = asString(raw['sectionID']),
      type = PlexMetadataType.fromValue(asInt(raw['type'])),
      title = asString(raw['title']) ?? '',
      state = asInt(raw['state']),
      metadataState = asString(raw['metadataState']),
      mediaState = asString(raw['mediaState']),
      updatedAt = asEpochSeconds(raw['updatedAt']);

  /// The item was just created (state 0 / `metadataState: created`).
  bool get isCreated => state == 0 || metadataState == 'created';

  /// Processing finished and nothing is pending: re-read the item.
  bool get isReady => state == 5 && metadataState == null && mediaState == null;

  /// The item is gone (state 9 / `metadataState: deleted`).
  bool get isDeleted => state == 9 || metadataState == 'deleted';

  @override
  String toString() =>
      'PlexLibraryItemEvent(${type.name} $itemId'
      '${state == null ? '' : ', state $state'}'
      '${title.isEmpty ? '' : ', $title'})';
}

/// A background activity started, progressed or ended (frame type
/// `activity`) — library scans above all.
///
/// {@category Events and downloads}
final class PlexActivityEvent extends PlexEvent {
  /// `started`, `updated` or `ended`.
  final String event;

  /// The activity's id, stable across its events.
  final String uuid;

  /// e.g. `library.update.section`, `library.refresh.items`,
  /// `media.generate.chapters`.
  final String activityType;

  /// e.g. `Scanning Music`.
  final String title;

  /// e.g. the album being scanned.
  final String? subtitle;

  /// 0–100.
  final int? progress;

  /// Whether the activity can be cancelled (`PlexActivitiesApi`).
  final bool cancellable;

  /// The section the activity works on, when it names one.
  final String? librarySectionId;

  /// Decodes an `ActivityNotification` entry.
  factory PlexActivityEvent.fromJson(Map<String, Object?> raw) {
    final activity = raw['Activity'] is Map<String, Object?>
        ? raw['Activity'] as Map<String, Object?>
        : const <String, Object?>{};
    final context = activity['Context'] is Map<String, Object?>
        ? activity['Context'] as Map<String, Object?>
        : const <String, Object?>{};
    return PlexActivityEvent._(
      raw,
      event: asString(raw['event']) ?? '',
      uuid: asString(raw['uuid']) ?? asString(activity['uuid']) ?? '',
      activityType: asString(activity['type']) ?? '',
      title: asString(activity['title']) ?? '',
      subtitle: asString(activity['subtitle']),
      progress: asInt(activity['progress']),
      cancellable: asBool(activity['cancellable']),
      librarySectionId: asString(context['librarySectionID']),
    );
  }

  PlexActivityEvent._(
    super.raw, {
    required this.event,
    required this.uuid,
    required this.activityType,
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.cancellable,
    required this.librarySectionId,
  });

  /// A library scan or refresh (`library.update.*`, `library.refresh.*`).
  bool get isLibraryScan =>
      activityType.startsWith('library.update') ||
      activityType.startsWith('library.refresh');

  /// The activity has finished.
  bool get isEnded => event == 'ended';

  @override
  String toString() =>
      'PlexActivityEvent($activityType $event'
      '${progress == null ? '' : ', $progress %'}'
      '${title.isEmpty ? '' : ', $title'})';
}

/// A server status message (frame type `status`), e.g. a scan starting.
///
/// {@category Events and downloads}
final class PlexStatusEvent extends PlexEvent {
  /// e.g. `Scanning the "Music" section`.
  final String title;

  /// Extra text; often empty.
  final String? description;

  /// e.g. `LIBRARY_UPDATE`.
  final String? notificationName;

  /// Decodes a `StatusNotification` entry.
  PlexStatusEvent.fromJson(super.raw)
    : title = asString(raw['title']) ?? '',
      description = asString(raw['description']),
      notificationName = asString(raw['notificationName']);

  @override
  String toString() =>
      'PlexStatusEvent('
      '${notificationName == null ? '' : '$notificationName, '}$title)';
}

/// A frame type without a typed event (`progress`, `reachability`,
/// `transcodeSession.update`, `preference`, …). [raw] is the whole frame.
///
/// {@category Events and downloads}
final class PlexUnknownEvent extends PlexEvent {
  /// The frame's `type`.
  final String type;

  /// Wraps a frame of [type].
  const PlexUnknownEvent(this.type, super.raw);

  @override
  String toString() => 'PlexUnknownEvent($type)';
}

/// One frame received from the Plex notifications stream.
///
/// {@category Events and downloads}
final class PlexNotification {
  /// Upstream `type` discriminator (e.g. `'playing'`, `'progress'`,
  /// `'activity'`, `'transcodeSession.update'`,
  /// `'transcodeSession.end'`, `'preference'`, `'reachability'`).
  final String type;

  /// The size of the payload as the server reported it.
  final int? size;

  /// The raw frame, useful when the notification type's payload is
  /// not yet promoted to a typed accessor.
  ///
  /// Always in the WebSocket shape — `type` next to a list of entries
  /// (`{"type": "activity", "ActivityNotification": [{…}]}`). The event
  /// source sends the type apart and one bare entry; such a frame is
  /// rebuilt to match, without a `size`.
  final Map<String, Object?> raw;

  /// Wraps a notification frame with its [type] discriminator and [raw] payload.
  const PlexNotification({
    required this.type,
    required this.size,
    required this.raw,
  });

  /// Parse a single notification frame from its server-side JSON representation.
  factory PlexNotification.fromJson(Map<String, Object?> json) {
    final t = json['type']?.toString() ?? 'unknown';
    final sz = json['size'];
    return PlexNotification(
      type: t,
      size: sz is int ? sz : (sz is String ? int.tryParse(sz) : null),
      raw: json,
    );
  }

  /// The frame's entries as typed events — usually one, sometimes
  /// several. Frame types without a typed event give one
  /// [PlexUnknownEvent].
  List<PlexEvent> get events => PlexEvent.fromFrame(type, raw);

  @override
  String toString() => 'PlexNotification($type)';
}

/// Typed events from a notification stream.
///
/// {@category Events and downloads}
extension PlexNotificationEvents on Stream<PlexNotification> {
  /// Every entry of every frame as a [PlexEvent]: play state changes
  /// ([PlexPlaySessionEvent]), library item changes
  /// ([PlexLibraryItemEvent]), activities such as scans
  /// ([PlexActivityEvent]) and status messages ([PlexStatusEvent]).
  Stream<PlexEvent> events() => expand((n) => n.events);
}
