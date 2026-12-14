// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Typed answers of the server, history and housekeeping endpoints, and
/// the body of a maintenance `503`.
///
/// Every model keeps the decoded entry in `raw`, so a field not lifted here
/// is still one map lookup away. Shapes were checked against PMS 1.43.2
/// responses, not only the API document.
/// @docImport '../plex_exception.dart';
library;

import '../parsing/plex_json.dart';

/// `GET /identity` — who the server is. Answers without a token.
///
/// {@category Server}
final class PlexServerIdentity {
  /// The server's unique id — what playlist and play-queue URIs need
  /// (`server://{machineIdentifier}/…`).
  final String machineIdentifier;

  /// Server version, e.g. `1.43.2.10687-563d026ea`.
  final String? version;

  /// API version, e.g. `1.2.2`.
  final String? apiVersion;

  /// Whether the server is claimed by a plex.tv account.
  final bool claimed;

  /// The decoded `MediaContainer`.
  final Map<String, Object?> raw;

  /// Builds an identity from already-parsed components.
  const PlexServerIdentity({
    required this.machineIdentifier,
    required this.claimed,
    required this.raw,
    this.version,
    this.apiVersion,
  });

  /// Decodes the `/identity` `MediaContainer`.
  factory PlexServerIdentity.fromJson(Map<String, Object?> json) =>
      PlexServerIdentity(
        machineIdentifier: asString(json['machineIdentifier']) ?? '',
        version: asString(json['version']),
        apiVersion: asString(json['apiVersion']),
        claimed: asBool(json['claimed']),
        raw: json,
      );
}

/// `GET /` — the server's capabilities and account state.
///
/// {@category Server}
final class PlexServerInfo {
  /// Display name.
  final String? friendlyName;

  /// See [PlexServerIdentity.machineIdentifier].
  final String machineIdentifier;

  /// Server version.
  final String? version;

  /// e.g. `Linux`.
  final String? platform;

  /// e.g. the kernel or OS version.
  final String? platformVersion;

  /// Signed in to plex.tv.
  final bool myPlex;

  /// The plex.tv account, when signed in.
  final String? myPlexUsername;

  /// Whether that account has Plex Pass (needed for sonic analysis,
  /// `nearestToTrack` and lyrics).
  final bool myPlexSubscription;

  /// Whether music analysis (sonic) is available.
  final bool musicAnalysis;

  /// Whether the server can transcode audio.
  final bool transcoderAudio;

  /// Whether the server can transcode lyrics.
  final bool transcoderLyrics;

  /// Whether downloads (sync) are allowed.
  final bool allowSync;

  /// Two-letter country code.
  final String? countryCode;

  /// When the server state last changed.
  final DateTime? updatedAt;

  /// The decoded `MediaContainer`.
  final Map<String, Object?> raw;

  /// Builds server info from already-parsed components.
  const PlexServerInfo({
    required this.machineIdentifier,
    required this.myPlex,
    required this.myPlexSubscription,
    required this.musicAnalysis,
    required this.transcoderAudio,
    required this.transcoderLyrics,
    required this.allowSync,
    required this.raw,
    this.friendlyName,
    this.version,
    this.platform,
    this.platformVersion,
    this.myPlexUsername,
    this.countryCode,
    this.updatedAt,
  });

  /// Decodes the `/` `MediaContainer`.
  factory PlexServerInfo.fromJson(Map<String, Object?> json) => PlexServerInfo(
    friendlyName: asString(json['friendlyName']),
    machineIdentifier: asString(json['machineIdentifier']) ?? '',
    version: asString(json['version']),
    platform: asString(json['platform']),
    platformVersion: asString(json['platformVersion']),
    myPlex: asBool(json['myPlex']),
    myPlexUsername: asString(json['myPlexUsername']),
    myPlexSubscription: asBool(json['myPlexSubscription']),
    musicAnalysis: asBool(json['musicAnalysis']),
    transcoderAudio: asBool(json['transcoderAudio']),
    transcoderLyrics: asBool(json['transcoderLyrics']),
    allowSync: asBool(json['allowSync']),
    countryCode: asString(json['countryCode']),
    updatedAt: asEpochSeconds(json['updatedAt']),
    raw: json,
  );
}

/// One play in `/status/sessions/history/all`.
///
/// {@category Playback and play queues}
final class PlexHistoryEntry {
  /// `/status/sessions/history/{id}` — delete it to forget the play.
  final String historyKey;

  /// Rating key of the item played, when sent.
  final String? ratingKey;

  /// Item title.
  final String title;

  /// Album title, for a track.
  final String? parentTitle;

  /// Artist name, for a track.
  final String? grandparentTitle;

  /// The item kind, as the server spells it (`track`, `episode`, …).
  final String? type;

  /// When it was played.
  final DateTime? viewedAt;

  /// The account that played it.
  final int? accountId;

  /// The device it was played on.
  final int? deviceId;

  /// The section the item belongs to.
  final String? librarySectionId;

  /// The decoded entry.
  final Map<String, Object?> raw;

  /// Builds a history entry from already-parsed components.
  const PlexHistoryEntry({
    required this.historyKey,
    required this.title,
    required this.raw,
    this.ratingKey,
    this.parentTitle,
    this.grandparentTitle,
    this.type,
    this.viewedAt,
    this.accountId,
    this.deviceId,
    this.librarySectionId,
  });

  /// Decodes a history `Metadata` entry.
  factory PlexHistoryEntry.fromJson(Map<String, Object?> json) =>
      PlexHistoryEntry(
        historyKey: asString(json['historyKey']) ?? '',
        ratingKey: asString(json['ratingKey']),
        title: asString(json['title']) ?? '',
        parentTitle: asString(json['parentTitle']),
        grandparentTitle: asString(json['grandparentTitle']),
        type: asString(json['type']),
        viewedAt: asEpochSeconds(json['viewedAt']),
        accountId: asInt(json['accountID']),
        deviceId: asInt(json['deviceID']),
        librarySectionId: asString(json['librarySectionID']),
        raw: json,
      );
}

/// A running background activity (`/activities` → `Activity`), e.g. a
/// library scan. The same activities arrive live as `PlexActivityEvent`s.
///
/// {@category Server}
final class PlexActivity {
  /// Id, for `activities.cancel`.
  final String uuid;

  /// e.g. `library.update.section`.
  final String type;

  /// e.g. `Scanning Music`.
  final String title;

  /// e.g. the album being scanned.
  final String? subtitle;

  /// 0–100.
  final int? progress;

  /// Whether it can be cancelled.
  final bool cancellable;

  /// The section it works on, when it names one.
  final String? librarySectionId;

  /// The decoded entry.
  final Map<String, Object?> raw;

  /// Builds an activity from already-parsed components.
  const PlexActivity({
    required this.uuid,
    required this.type,
    required this.title,
    required this.cancellable,
    required this.raw,
    this.subtitle,
    this.progress,
    this.librarySectionId,
  });

  /// Decodes an `Activity` entry.
  factory PlexActivity.fromJson(Map<String, Object?> json) {
    final context = json['Context'];
    return PlexActivity(
      uuid: asString(json['uuid']) ?? '',
      type: asString(json['type']) ?? '',
      title: asString(json['title']) ?? '',
      subtitle: asString(json['subtitle']),
      progress: asInt(json['progress']),
      cancellable: asBool(json['cancellable']),
      librarySectionId: context is Map<String, Object?>
          ? asString(context['librarySectionID'])
          : null,
      raw: json,
    );
  }
}

/// A scheduled maintenance task (`/butler` → `ButlerTask`).
///
/// {@category Server}
final class PlexButlerTask {
  /// Task name, for `butler.start` / `stop` (e.g. `BackupDatabase`).
  final String name;

  /// Display title.
  final String? title;

  /// What it does.
  final String? description;

  /// Run every this many days.
  final int? intervalDays;

  /// Whether it is scheduled at all.
  final bool enabled;

  /// Whether the start time is randomised inside the maintenance window.
  final bool scheduleRandomized;

  /// The decoded entry.
  final Map<String, Object?> raw;

  /// Builds a butler task from already-parsed components.
  const PlexButlerTask({
    required this.name,
    required this.enabled,
    required this.scheduleRandomized,
    required this.raw,
    this.title,
    this.description,
    this.intervalDays,
  });

  /// Decodes a `ButlerTask` entry.
  factory PlexButlerTask.fromJson(Map<String, Object?> json) => PlexButlerTask(
    name: asString(json['name']) ?? '',
    title: asString(json['title']),
    description: asString(json['description']),
    intervalDays: asInt(json['interval']),
    enabled: asBool(json['enabled']),
    scheduleRandomized: asBool(json['scheduleRandomized']),
    raw: json,
  );
}

/// One server preference (`/:/prefs` → `Setting`).
///
/// {@category Server}
final class PlexSetting {
  /// Preference id, e.g. `LoudnessAnalysisBehavior`.
  final String id;

  /// Display label.
  final String? label;

  /// Help text.
  final String? summary;

  /// `bool`, `int`, `double` or `text`.
  final String type;

  /// The current value, as the server typed it.
  final Object? value;

  /// The default value.
  final Object? defaultValue;

  /// Hidden from the settings UI.
  final bool hidden;

  /// Listed under "advanced".
  final bool advanced;

  /// Settings group, e.g. `library`.
  final String? group;

  /// The allowed values and their labels, parsed from `enumValues`
  /// (`"never:never|asap:as soon as possible"`); empty when free-form.
  final Map<String, String> enumValues;

  /// The decoded entry.
  final Map<String, Object?> raw;

  /// Builds a setting from already-parsed components.
  const PlexSetting({
    required this.id,
    required this.type,
    required this.hidden,
    required this.advanced,
    required this.enumValues,
    required this.raw,
    this.label,
    this.summary,
    this.value,
    this.defaultValue,
    this.group,
  });

  /// Decodes a `Setting` entry.
  factory PlexSetting.fromJson(Map<String, Object?> json) {
    final enums = <String, String>{};
    final rawEnums = json['enumValues'];
    if (rawEnums is String && rawEnums.isNotEmpty) {
      for (final pair in rawEnums.split('|')) {
        final i = pair.indexOf(':');
        if (i < 0) {
          enums[pair] = pair;
        } else {
          enums[pair.substring(0, i)] = pair.substring(i + 1);
        }
      }
    }
    return PlexSetting(
      id: asString(json['id']) ?? '',
      label: asString(json['label']),
      summary: asString(json['summary']),
      type: asString(json['type']) ?? '',
      value: json['value'],
      defaultValue: json['default'],
      hidden: asBool(json['hidden']),
      advanced: asBool(json['advanced']),
      group: asString(json['group']),
      enumValues: enums,
      raw: json,
    );
  }
}

/// What a server in startup maintenance says it is doing, as in the
/// `state` of a maintenance `503` ([PlexMaintenance.state]).
///
/// An open set: a value this package does not list yet comes through as
/// `PlexMaintenanceState('…')`.
///
/// {@category Errors and paging}
extension type const PlexMaintenanceState(String wire) implements String {
  /// `genericStartup` — the server is starting.
  static const genericStartup = PlexMaintenanceState('genericStartup');

  /// `databaseMigration` — the server is migrating its database.
  static const databaseMigration = PlexMaintenanceState('databaseMigration');
}

/// The phase of a database migration, as in the `phase` of a maintenance
/// `503` ([PlexMaintenance.phase]).
///
/// An open set: a value this package does not list yet comes through as
/// `PlexMaintenancePhase('…')`.
///
/// {@category Errors and paging}
extension type const PlexMaintenancePhase(String wire) implements String {
  /// `migrating`.
  static const migrating = PlexMaintenancePhase('migrating');

  /// `optimizing`.
  static const optimizing = PlexMaintenancePhase('optimizing');
}

/// The body of the `503` a server answers to any request while it is in
/// startup maintenance (documented from PMS 1.43.6), read from
/// [PlexException.maintenance].
///
/// The answer also carries `Retry-After` ([PlexException.retryAfter]).
///
/// {@category Errors and paging}
final class PlexMaintenance {
  /// `code`, `503`.
  final int? code;

  /// `title`, `Maintenance`.
  final String? title;

  /// `status`: a sentence in the server's language, to show; not to
  /// compare.
  final String? status;

  /// `state`: what the server is doing.
  final PlexMaintenanceState? state;

  /// `phase`, during a database migration.
  final PlexMaintenancePhase? phase;

  /// `step`, counted from 1, of [totalSteps].
  final int? step;

  /// `totalSteps`.
  final int? totalSteps;

  /// `progress`, from 0 to 100.
  final double? progress;

  /// `elapsed`: how long the maintenance has been running.
  final Duration? elapsed;

  /// The decoded `Response` object.
  final Map<String, Object?> raw;

  /// Builds a maintenance state from already-parsed components.
  const PlexMaintenance({
    required this.raw,
    this.code,
    this.title,
    this.status,
    this.state,
    this.phase,
    this.step,
    this.totalSteps,
    this.progress,
    this.elapsed,
  });

  /// Decodes a `Response` object (JSON) or the attributes of the
  /// `<Response>` element (XML).
  factory PlexMaintenance.fromJson(Map<String, Object?> json) {
    final state = asString(json['state']);
    final phase = asString(json['phase']);
    final elapsed = asDouble(json['elapsed']);
    return PlexMaintenance(
      code: asInt(json['code']),
      title: asString(json['title']),
      status: asString(json['status']),
      state: state == null || state.isEmpty
          ? null
          : PlexMaintenanceState(state),
      phase: phase == null || phase.isEmpty
          ? null
          : PlexMaintenancePhase(phase),
      step: asInt(json['step']),
      totalSteps: asInt(json['totalSteps']),
      progress: asDouble(json['progress']),
      elapsed: elapsed == null || !elapsed.isFinite || elapsed < 0
          ? null
          : Duration(microseconds: (elapsed * 1000000).round()),
      raw: json,
    );
  }
}
