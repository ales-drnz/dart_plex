// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

library;

import '../parsing/plex_json.dart';
import 'plex_base_models.dart';
import 'plex_metadata_models.dart';
import 'plex_resource_models.dart';
import 'plex_server_models.dart';

// ---------------------------------------------------------------------------
// Server administration: updater, security, background jobs, providers,
// section details, people, playlist generators.
// ---------------------------------------------------------------------------

/// The server's update state (`/updater/status`).
///
/// {@category Server}
final class PlexUpdaterStatus {
  /// Whether a downloaded update can be installed (`canInstall`).
  final bool canInstall;

  /// When the server last checked; `null` when it never did (PMS sends
  /// `-1`).
  final DateTime? checkedAt;

  /// Updater state code (`status`).
  final int? status;

  /// Where the update downloads from.
  final String? downloadUrl;

  /// The release the server would update to automatically.
  final int? autoUpdateVersion;

  /// The releases offered (`Release`).
  final List<PlexRelease> releases;

  /// The answer as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a status.
  const PlexUpdaterStatus({
    required this.canInstall,
    required this.releases,
    this.checkedAt,
    this.status,
    this.downloadUrl,
    this.autoUpdateVersion,
    this.raw,
  });

  /// Parses the `MediaContainer` of `/updater/status` (or the answer).
  factory PlexUpdaterStatus.fromJson(Map<String, Object?> json) {
    final src = mediaContainer(json);
    final checked = asInt(src['checkedAt']);
    return PlexUpdaterStatus(
      canInstall: asBool(src['canInstall']),
      checkedAt: checked == null || checked < 0
          ? null
          : asEpochSeconds(checked),
      status: asInt(src['status']),
      downloadUrl: asString(src['downloadURL']),
      autoUpdateVersion: asInt(src['autoUpdateVersion']),
      releases: asObjectList(src['Release'], PlexRelease.fromJson),
      raw: kept(src),
    );
  }
}

/// A server release on offer (`Release`).
///
/// {@category Server}
final class PlexRelease {
  /// Path of the release.
  final String? key;

  /// Version.
  final String? version;

  /// What it adds.
  final String? added;

  /// What it fixes.
  final String? fixed;

  /// Download URL.
  final String? downloadUrl;

  /// State (`notify`, `downloaded`, …).
  final String? state;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a release.
  const PlexRelease({
    this.key,
    this.version,
    this.added,
    this.fixed,
    this.downloadUrl,
    this.state,
    this.raw,
  });

  /// Parses one `Release`.
  factory PlexRelease.fromJson(Map<String, Object?> json) => PlexRelease(
    key: asString(json['key']),
    version: asString(json['version']),
    added: asString(json['added']),
    fixed: asString(json['fixed']),
    downloadUrl: asString(json['downloadURL']),
    state: asString(json['state']),
    raw: kept(json),
  );
}

/// How to reach a source and with which token (`/security/resources`).
///
/// {@category Server}
final class PlexSecurityResource {
  /// Name.
  final String? name;

  /// Client identifier.
  final String? clientIdentifier;

  /// Token for it.
  final String? accessToken;

  /// Its connections.
  final List<PlexServerConnection> connections;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a resource.
  const PlexSecurityResource({
    required this.connections,
    this.name,
    this.clientIdentifier,
    this.accessToken,
    this.raw,
  });

  /// Parses the `Device` of `/security/resources` (an object, or a list
  /// of one).
  factory PlexSecurityResource.fromJson(Map<String, Object?> json) {
    final container = mediaContainer(json);
    final src = asObject(container['Device']) ?? container;
    return PlexSecurityResource(
      name: asString(src['name']),
      clientIdentifier: asString(src['clientIdentifier']),
      accessToken: asString(src['accessToken']),
      connections: asObjectList(
        src['Connection'],
        PlexServerConnection.fromJson,
      ),
      raw: kept(src),
    );
  }
}

/// A background transcode job — an optimize or a sync conversion
/// (`/status/sessions/background`, `TranscodeJob`).
///
/// {@category Server}
final class PlexTranscodeJob {
  /// Title of the item.
  final String? title;

  /// Kind of job.
  final String? type;

  /// Path of the job.
  final String? key;

  /// The item's rating key.
  final String? ratingKey;

  /// Progress, 0–100.
  final double? progress;

  /// Seconds left.
  final int? remaining;

  /// Size, in bytes.
  final int? size;

  /// Speed, relative to real time.
  final double? speed;

  /// The generator that queued it.
  final int? generatorId;

  /// Thumbnail path.
  final String? thumb;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a job.
  const PlexTranscodeJob({
    this.title,
    this.type,
    this.key,
    this.ratingKey,
    this.progress,
    this.remaining,
    this.size,
    this.speed,
    this.generatorId,
    this.thumb,
    this.raw,
  });

  /// Parses one `TranscodeJob`.
  factory PlexTranscodeJob.fromJson(Map<String, Object?> json) =>
      PlexTranscodeJob(
        title: asString(json['title']),
        type: asString(json['type']),
        key: asString(json['key']),
        ratingKey: asString(json['ratingKey']),
        progress: asDouble(json['progress']),
        remaining: asInt(json['remaining']),
        size: asInt(json['size']),
        speed: asDouble(json['speed']),
        generatorId: asInt(json['generatorID']),
        thumb: asString(json['thumb']),
        raw: kept(json),
      );
}

/// A media provider registered on the server (`/media/providers`): the
/// library itself, or an online source.
///
/// {@category Server}
final class PlexMediaProvider {
  /// Identifier (`com.plexapp.plugins.library`, …).
  final String identifier;

  /// Name.
  final String title;

  /// Media types it serves (`video`, `audio`, `photo`).
  final List<String> types;

  /// Protocols (`stream`, `download`, …).
  final List<String> protocols;

  /// What it offers (`Feature`): content, search, timeline, …
  final List<PlexProviderFeature> features;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a provider.
  const PlexMediaProvider({
    required this.identifier,
    required this.title,
    required this.types,
    required this.protocols,
    required this.features,
    this.raw,
  });

  /// Parses one `MediaProvider` (the API document calls it `Provider`).
  factory PlexMediaProvider.fromJson(Map<String, Object?> json) =>
      PlexMediaProvider(
        identifier: asString(json['identifier']) ?? '',
        title: asString(json['title']) ?? '',
        types: asCsv(json['types']),
        protocols: asCsv(json['protocols'] ?? json['Protocol']),
        features: asObjectList(json['Feature'], PlexProviderFeature.fromJson),
        raw: kept(json),
      );
}

/// One feature of a [PlexMediaProvider] (`Feature`).
///
/// {@category Server}
final class PlexProviderFeature {
  /// Kind (`content`, `search`, `timeline`, `playqueue`, …).
  final String type;

  /// Path of the feature, when it has one.
  final String? key;

  /// Flavour (`universal`, `download`).
  final String? flavor;

  /// The entry as received (with its `Directory` list, for `content`).
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a feature.
  const PlexProviderFeature({
    required this.type,
    this.key,
    this.flavor,
    this.raw,
  });

  /// Parses one `Feature`.
  factory PlexProviderFeature.fromJson(Map<String, Object?> json) =>
      PlexProviderFeature(
        type: asString(json['type']) ?? '',
        key: asString(json['key']),
        flavor: asString(json['flavor']),
        raw: kept(json),
      );
}

/// A section's details (`/library/sections/{id}`): its views, as
/// directories to browse.
///
/// {@category Library}
final class PlexSectionDetails {
  /// The section id (`librarySectionID`).
  final String? librarySectionId;

  /// Its title (`title1`).
  final String? title;

  /// Content kind (`content`).
  final String? content;

  /// Art path.
  final String? art;

  /// Thumbnail path.
  final String? thumb;

  /// View group (`viewGroup`).
  final String? viewGroup;

  /// Whether items can be downloaded (`allowSync`).
  final bool allowSync;

  /// The views: all items, by genre, by year, search, …
  final List<PlexSectionView> views;

  /// The `MediaContainer` as received, without the views.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds details.
  const PlexSectionDetails({
    required this.allowSync,
    required this.views,
    this.librarySectionId,
    this.title,
    this.content,
    this.art,
    this.thumb,
    this.viewGroup,
    this.raw,
  });

  /// Parses the answer.
  factory PlexSectionDetails.fromJson(Map<String, Object?> json) {
    final src = mediaContainer(json);
    return PlexSectionDetails(
      librarySectionId: asString(src['librarySectionID']),
      title: asString(src['title1']),
      content: asString(src['content']),
      art: asString(src['art']),
      thumb: asString(src['thumb']),
      viewGroup: asString(src['viewGroup']),
      allowSync: asBool(src['allowSync']),
      views: asObjectList(src['Directory'], PlexSectionView.fromJson),
      raw: keepRawJson
          ? {
              for (final e in src.entries)
                if (e.key != 'Directory') e.key: e.value,
            }
          : null,
    );
  }
}

/// A view of a section (`Directory` of `/library/sections/{id}`).
///
/// {@category Library}
final class PlexSectionView {
  /// The path, relative to the section (`all`, `genre`, `search?type=8`).
  final String key;

  /// Name.
  final String title;

  /// Whether it lists values to pick (genres, years) rather than items
  /// (`secondary`).
  final bool secondary;

  /// Whether it is a search, which takes `query` (`search`).
  final bool search;

  /// The search prompt.
  final String? prompt;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a view.
  const PlexSectionView({
    required this.key,
    required this.title,
    required this.secondary,
    required this.search,
    this.prompt,
    this.raw,
  });

  /// Parses one `Directory`.
  factory PlexSectionView.fromJson(Map<String, Object?> json) =>
      PlexSectionView(
        key: asString(json['key']) ?? '',
        title: asString(json['title']) ?? '',
        secondary: asBool(json['secondary']),
        search: asBool(json['search']),
        prompt: asString(json['prompt']),
        raw: kept(json),
      );
}

/// Where the server takes metadata from (`/media/providers/metadata`): one of
/// its own agents, or an online service that was added to it.
///
/// {@category Server}
final class PlexMetadataProvider {
  /// Its number on this server.
  final int id;

  /// Its name, such as `tv.plex.agents.movie`.
  final String identifier;

  /// What to show a person.
  final String title;

  /// Where it answers; empty for one inside the server.
  final String? uri;

  /// `primary` for one that can lead a group.
  final String? agentType;

  /// Whether it works over the internet.
  final bool online;

  /// The kinds of item it knows, as [PlexMetadataType.value].
  final List<int> metadataTypes;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a metadata provider.
  const PlexMetadataProvider({
    required this.id,
    required this.identifier,
    required this.title,
    this.uri,
    this.agentType,
    required this.online,
    required this.metadataTypes,
    this.raw,
  });

  /// Parses one `MetadataAgentProvider`.
  factory PlexMetadataProvider.fromJson(Map<String, Object?> json) =>
      PlexMetadataProvider(
        id: asInt(json['id']) ?? 0,
        identifier: asString(json['identifier']) ?? '',
        title: asString(json['title']) ?? '',
        uri: asString(json['uri']),
        agentType: asString(json['agentType']),
        online: asBool(json['online']),
        metadataTypes: _metadataTypes(json['MetadataType']),
        raw: kept(json),
      );
}

List<int> _metadataTypes(Object? entries) =>
    asObjectList(entries, (t) => asInt(t['type'])).nonNulls.toList();

/// Metadata providers that work together (`/media/providers/metadata/group`):
/// a first one, and others that fill in what it does not know. A library uses
/// one through `metadataAgentProviderGroupId`.
///
/// {@category Server}
final class PlexMetadataProviderGroup {
  /// Its number on this server.
  final int id;

  /// What to show a person.
  final String title;

  /// The [PlexMetadataProvider.identifier] of the first provider.
  final String? primaryIdentifier;

  /// The providers in it.
  final List<PlexMetadataProviderGroupItem> items;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a group.
  const PlexMetadataProviderGroup({
    required this.id,
    required this.title,
    this.primaryIdentifier,
    required this.items,
    this.raw,
  });

  /// Parses one `MetadataAgentProviderGroup`.
  factory PlexMetadataProviderGroup.fromJson(Map<String, Object?> json) =>
      PlexMetadataProviderGroup(
        id: asInt(json['id']) ?? 0,
        title: asString(json['title']) ?? '',
        primaryIdentifier: asString(json['primaryIdentifier']),
        items: asObjectList(
          json['MetadataAgentProviderGroupItem'],
          PlexMetadataProviderGroupItem.fromJson,
        ),
        raw: kept(json),
      );
}

/// One provider in a [PlexMetadataProviderGroup].
///
/// {@category Server}
final class PlexMetadataProviderGroupItem {
  /// The number of this entry, which `after` takes.
  final int id;

  /// The [PlexMetadataProviderGroup.id].
  final int? groupId;

  /// The [PlexMetadataProvider.id].
  final int? providerId;

  /// Its place: the lowest comes first.
  final double? order;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds an entry.
  const PlexMetadataProviderGroupItem({
    required this.id,
    this.groupId,
    this.providerId,
    this.order,
    this.raw,
  });

  /// Parses one `MetadataAgentProviderGroupItem`.
  factory PlexMetadataProviderGroupItem.fromJson(Map<String, Object?> json) =>
      PlexMetadataProviderGroupItem(
        id: asInt(json['id']) ?? 0,
        groupId: asInt(json['metadataAgentProviderGroupId']),
        providerId: asInt(json['metadataAgentProviderId']),
        order: asDouble(json['order']),
        raw: kept(json),
      );
}

/// Somebody who uses the server, as it keeps them (`/accounts`). A play in the
/// history names one by [PlexHistoryEntry.accountId].
///
/// {@category Server}
final class PlexServerAccount {
  /// Its number on this server; `1` is the owner.
  final int id;

  /// The user name.
  final String name;

  /// The picture.
  final String? thumb;

  /// The language they listen in.
  final String? defaultAudioLanguage;

  /// The language they read subtitles in.
  final String? defaultSubtitleLanguage;

  /// Whether the server picks the audio track for them.
  final bool autoSelectAudio;

  /// When the server turns subtitles on for them.
  final int? subtitleMode;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds an account.
  const PlexServerAccount({
    required this.id,
    required this.name,
    this.thumb,
    this.defaultAudioLanguage,
    this.defaultSubtitleLanguage,
    required this.autoSelectAudio,
    this.subtitleMode,
    this.raw,
  });

  /// Parses one `Account`.
  factory PlexServerAccount.fromJson(Map<String, Object?> json) =>
      PlexServerAccount(
        id: asInt(json['id']) ?? 0,
        name: asString(json['name']) ?? '',
        thumb: asString(json['thumb']),
        defaultAudioLanguage: asString(json['defaultAudioLanguage']),
        defaultSubtitleLanguage: asString(json['defaultSubtitleLanguage']),
        autoSelectAudio: asBool(json['autoSelectAudio']),
        subtitleMode: asInt(json['subtitleMode']),
        raw: kept(json),
      );
}

/// A device that has used the server (`/devices`). A play in the history names
/// one by [PlexHistoryEntry.deviceId].
///
/// {@category Server}
final class PlexServerDevice {
  /// Its number on this server.
  final int id;

  /// What it calls itself.
  final String name;

  /// What it runs on.
  final String? platform;

  /// The identifier the app sends.
  final String? clientIdentifier;

  /// When the server first saw it.
  final DateTime? createdAt;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a device.
  const PlexServerDevice({
    required this.id,
    required this.name,
    this.platform,
    this.clientIdentifier,
    this.createdAt,
    this.raw,
  });

  /// Parses one `Device`.
  factory PlexServerDevice.fromJson(Map<String, Object?> json) =>
      PlexServerDevice(
        id: asInt(json['id']) ?? 0,
        name: asString(json['name']) ?? '',
        platform: asString(json['platform']),
        clientIdentifier: asString(json['clientIdentifier']),
        createdAt: asEpochSeconds(json['createdAt']),
        raw: kept(json),
      );
}

/// An agent that a library can take its metadata from (`/system/agents`).
///
/// {@category Server}
final class PlexAgent {
  /// What `addSection` takes as `agent`.
  final String identifier;

  /// What to show a person: the [identifier] of an agent that has no name.
  final String name;

  /// Whether a library can use it. The others only help another agent.
  final bool isPrimary;

  /// Whether it has settings of its own.
  final bool hasPreferences;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds an agent.
  const PlexAgent({
    required this.identifier,
    required this.name,
    required this.hasPreferences,
    this.isPrimary = true,
    this.raw,
  });

  /// Parses one `Agent`.
  factory PlexAgent.fromJson(Map<String, Object?> json) => PlexAgent(
    identifier: asString(json['identifier']) ?? '',
    name: asString(json['name']) ?? asString(json['identifier']) ?? '',
    isPrimary: json['primary'] == null || asBool(json['primary']),
    hasPreferences: asBool(json['hasPrefs']),
    raw: kept(json),
  );
}

/// A folder or file on the computer of the server (`/services/browse`).
///
/// {@category Server}
final class PlexServerPath {
  /// The whole path, as `addSection` takes it.
  final String path;

  /// The last part of it.
  final String title;

  /// Whether it is a file and not a folder.
  final bool isFile;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a path.
  const PlexServerPath({
    required this.path,
    required this.title,
    this.isFile = false,
    this.raw,
  });

  /// Parses one `Path` or `File`.
  factory PlexServerPath.fromJson(Map<String, Object?> json) => PlexServerPath(
    path: asString(json['path']) ?? '',
    title: asString(json['title']) ?? '',
    isFile: asBool(json['file']),
    raw: kept(json),
  );
}

/// What changed in a section (`/library/sections/{id}/timeline`), for an app
/// that keeps a copy of it.
///
/// {@category Library}
final class PlexSectionTimeline {
  /// The items of the section, the last changed first.
  final List<PlexMetadata> items;

  /// The rating keys of the items the server has deleted.
  final List<String> deletedRatingKeys;

  /// When the section last changed. When it is what it was, so is the rest.
  final DateTime? latestEntryAt;

  /// How many items the server is still working on.
  final int updateQueueSize;

  /// Builds a timeline.
  const PlexSectionTimeline({
    required this.items,
    this.deletedRatingKeys = const [],
    this.latestEntryAt,
    this.updateQueueSize = 0,
  });

  /// Reads a `MediaContainer`.
  factory PlexSectionTimeline.fromJson(Map<String, Object?> json) {
    final entries = asObjectList(json['Metadata'], (e) => e);
    bool deleted(Map<String, Object?> e) => e['metadataState'] == 'deleted';
    return PlexSectionTimeline(
      items: [
        for (final e in entries)
          if (!deleted(e)) PlexMetadata.fromJson(e),
      ],
      deletedRatingKeys: [
        for (final e in entries)
          if (deleted(e)) ?asString(e['ratingKey']),
      ],
      latestEntryAt: asEpochSeconds(json['latestEntryTime']),
      updateQueueSize: asInt(json['updateQueueSize']) ?? 0,
    );
  }
}
