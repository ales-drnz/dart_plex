// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'plex_error_type.dart';
/// @docImport 'plex_exception.dart';
library;

import 'plex_header_value.dart';

/// Identity of the client app talking to Plex.
///
/// Every Plex HTTP request — both to `plex.tv` and to a PMS — carries a
/// fixed set of `X-Plex-*` headers describing who the caller is. The
/// server uses these to scope tokens, attribute timeline updates, and
/// route transcode sessions.
///
/// `clientIdentifier` MUST be a stable per-installation UUID. Generate it
/// once, persist it (SharedPreferences / Keychain / etc.), and reuse it
/// forever. Changing it invalidates every previously-issued token.
///
/// {@category Client and sign-in}
final class PlexCredentials {
  /// Stable per-install UUID. Sent as `X-Plex-Client-Identifier`.
  final String clientIdentifier;

  /// Application name (e.g. `'Finova'`). Sent as `X-Plex-Product`.
  final String product;

  /// Application version (semver). Sent as `X-Plex-Version`.
  final String version;

  /// Device hardware/category (e.g. `'iPhone'`, `'Macintosh'`).
  /// Sent as `X-Plex-Device`.
  final String device;

  /// Friendly device name (e.g. `"Alex's iPhone"`).
  /// Sent as `X-Plex-Device-Name`, in plain ASCII (see [toHeaders]).
  final String deviceName;

  /// Platform string (e.g. `'iOS'`, `'macOS'`, `'Android'`, `'Web'`).
  /// Sent as `X-Plex-Platform`.
  final String platform;

  /// Optional OS version. Sent as `X-Plex-Platform-Version`.
  final String? platformVersion;

  /// Optional `X-Plex-Client-Profile-Extra` value — used to declare
  /// extra transcode targets the server should support for this client.
  /// Example:
  /// ```
  /// 'add-transcode-target(type=musicProfile&context=streaming'
  /// '&protocol=hls&container=mpegts&audioCodec=aac,mp3)'
  /// ```
  final String? clientProfileExtra;

  /// Optional, potentially less friendly device model identifier
  /// (e.g. `'4200X'`, `'iPhone14,2'`). Sent as `X-Plex-Model`.
  final String? model;

  /// Optional device vendor (e.g. `'Apple'`, `'Roku'`).
  /// Sent as `X-Plex-Device-Vendor`.
  final String? deviceVendor;

  /// Optional marketplace the client application is distributed on
  /// (e.g. `'appleAppStore'`, `'googlePlay'`). Sent as `X-Plex-Marketplace`.
  final String? marketplace;

  /// Build a credentials bundle. [clientIdentifier] must be a stable per-install UUID.
  const PlexCredentials({
    required this.clientIdentifier,
    required this.product,
    required this.version,
    required this.device,
    required this.deviceName,
    required this.platform,
    this.platformVersion,
    this.clientProfileExtra,
    this.model,
    this.deviceVendor,
    this.marketplace,
  });

  /// Headers to attach to every request. The auth token is added by the
  /// HTTP layer separately.
  ///
  /// A header carries plain ASCII only, so a value with anything else in
  /// it is simplified: `Nicolò` goes as `Nicolo`, curly quotes become
  /// straight ones, and a character with no plain form is dropped. A
  /// header with nothing left is not sent. The signed URLs that name the
  /// device in their query carry the full value.
  ///
  /// Only [clientIdentifier] is never simplified, since two devices could
  /// end up with the same one: it throws a [PlexException] of type
  /// [PlexErrorType.state] instead.
  Map<String, String> toHeaders() => {
    'X-Plex-Client-Identifier': ?checkedIdentifier(clientIdentifier),
    'X-Plex-Product': ?headerValue(product),
    'X-Plex-Version': ?headerValue(version),
    'X-Plex-Device': ?headerValue(device),
    'X-Plex-Device-Name': ?headerValue(deviceName),
    'X-Plex-Platform': ?headerValue(platform),
    'Accept': 'application/json',
    'X-Plex-Platform-Version': ?_optional(platformVersion),
    'X-Plex-Client-Profile-Extra': ?_optional(clientProfileExtra),
    'X-Plex-Model': ?_optional(model),
    'X-Plex-Device-Vendor': ?_optional(deviceVendor),
    'X-Plex-Marketplace': ?_optional(marketplace),
  };

  static String? _optional(String? value) =>
      value == null ? null : headerValue(value);

  /// Return a copy with the given fields replaced; preserves [clientIdentifier] unless overridden.
  PlexCredentials copyWith({
    String? clientIdentifier,
    String? product,
    String? version,
    String? device,
    String? deviceName,
    String? platform,
    String? platformVersion,
    String? clientProfileExtra,
    String? model,
    String? deviceVendor,
    String? marketplace,
  }) => PlexCredentials(
    clientIdentifier: clientIdentifier ?? this.clientIdentifier,
    product: product ?? this.product,
    version: version ?? this.version,
    device: device ?? this.device,
    deviceName: deviceName ?? this.deviceName,
    platform: platform ?? this.platform,
    platformVersion: platformVersion ?? this.platformVersion,
    clientProfileExtra: clientProfileExtra ?? this.clientProfileExtra,
    model: model ?? this.model,
    deviceVendor: deviceVendor ?? this.deviceVendor,
    marketplace: marketplace ?? this.marketplace,
  );
}
