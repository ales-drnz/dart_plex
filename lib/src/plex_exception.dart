// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'plex_client.dart';
library;

import 'dart:convert';

import 'models/plex_server_models.dart';
import 'parsing/plex_json.dart';
import 'parsing/plex_xml.dart';
import 'plex_error_type.dart';

/// Exception thrown by [PlexClient] for any failed operation.
///
/// The [message] is suitable for log lines but not for end users.
/// The [type] classifies the failure so callers can branch behaviour:
///
/// ```dart
/// try {
///   await plex.library.sections();
/// } on PlexException catch (e) {
///   if (e.isSessionRefused) await reAuthenticate();
///   else if (e.isTransient) scheduleRetry();
///   else showError('Something went wrong');
/// }
/// ```
///
/// {@category Errors and paging}
/// {@category In a browser}
final class PlexException implements Exception {
  final String _message;
  final String? _path;

  /// Human-readable description. A secret in a URL it quotes
  /// (`X-Plex-Token`, `deviceJWT`, `pin`, a user name and password before
  /// the host) reads `REDACTED`.
  String get message => _redact(_message);

  /// Semantic category for programmatic handling.
  final PlexErrorType type;

  /// HTTP status code, if the failure came from a server response.
  final int? statusCode;

  /// URL of the request that triggered the failure, if known, with the
  /// value of `X-Plex-Token`, `deviceJWT` and `pin`, and a user name and
  /// password before the host, replaced by `REDACTED`.
  String? get path => _path == null ? null : _redact(_path);

  /// The underlying error, if any (the transport's `ClientException`, a
  /// `FormatException`, …). Kept as it came: its text can quote the
  /// request URL with a token in it, so log [toString], not this.
  final Object? cause;

  /// How long the server asked the client to wait (`Retry-After`, on a
  /// `429` or `503`), when it said.
  final Duration? retryAfter;

  /// The body of the error answer as text, whole, when the server sent
  /// one ([message] holds at most its first 512 bytes). Kept so a refusal
  /// the package does not recognise can still be read, logged or shown.
  /// Kept as it came, not redacted.
  final String? body;

  /// The originating stack trace, when captured. Preserves the async stack
  /// across catch-and-rethrow so crash reporters can pinpoint the failure.
  final StackTrace? stackTrace;

  /// Construct an exception with a [message] and optional classification fields.
  const PlexException(
    String message, {
    this.type = PlexErrorType.unknown,
    this.statusCode,
    String? path,
    this.cause,
    this.stackTrace,
    this.retryAfter,
    this.body,
  }) : _message = message,
       _path = path;

  /// [text] with the value of every `X-Plex-Token`, `token`, `deviceJWT` and `pin`
  /// query parameter, and any user name and password before a host,
  /// replaced by `REDACTED`.
  static String _redact(String text) => text
      .replaceAllMapped(_secret, (m) => '${m[1]}REDACTED')
      .replaceAll(_userInfo, '://REDACTED@');

  /// The user name and password of a URL (`https://user:password@host`).
  /// A password with a `/`, `?` or `#` in it does not end where a URL's
  /// would; a port (`host:32400/`) is no password.
  /// The lengths have a limit, so a long text costs no more than its length.
  static final RegExp _userInfo = RegExp(
    r'://(?:[^/?#\s]*|[^/?#\s@:\[]{0,256}:(?!\d+[/?#])[^\s@]{0,256})@',
  );

  static final RegExp _secret = RegExp(
    r'([?&;](?:x-plex-token|devicejwt|pin|token)=)[^&#\s]*',
    caseSensitive: false,
  );

  /// No answer from the server at all: the connection failed or timed out.
  /// The server may be down or unreachable — not the same as an answer that
  /// says no.
  bool get isNetworkFailure =>
      type == PlexErrorType.connection || type == PlexErrorType.timeout;

  /// The device refused the server's certificate: self-signed, expired or
  /// for another host name. The [type] is still
  /// [PlexErrorType.connection] and [isTransient] is still `true`, since
  /// the sign-in page of a public Wi-Fi causes the same error and goes
  /// away; but the retry policy does not send the request again.
  ///
  /// Read from the error of the default `dart:io` client. Always `false`
  /// in a browser, which does not say why a connection failed, and it can
  /// be `false` with a client of your own.
  bool get isCertificateError =>
      isNetworkFailure && '$cause'.contains('CERTIFICATE_VERIFY_FAILED');

  /// A failure that may pass if the same request is sent again later: a
  /// network failure, a 5xx (the server failed or is overloaded), or
  /// `429 Too Many Requests`. Not an auth error, another 4xx, a parse or
  /// state error, or a cancellation.
  bool get isTransient =>
      isNetworkFailure ||
      type == PlexErrorType.serverError ||
      statusCode == 429;

  /// The server answered `404`: what was asked for does not exist. For a
  /// read this is a confirmed absence, not a failure to answer.
  bool get isNotFound => type == PlexErrorType.notFound;

  /// The caller cancelled the request. Not a failure: ignore it rather
  /// than reporting it.
  bool get isCancelled => type == PlexErrorType.cancelled;

  /// The server refused the request, with `401`, `403` or `498`, or a token
  /// was missing and there is no [statusCode]. To know whether the server
  /// refused the token, ask [isSessionRefused].
  bool get isAuthError => type.isAuthError;

  /// The server answered `401` or `498`: it does not accept the token.
  /// Connect again, and if that is refused too the user has to sign in.
  ///
  /// `subscriptions.get` is an exception: there a `401` is an id that the
  /// server does not know.
  bool get isSessionRefused =>
      isAuthError && (statusCode == 401 || statusCode == 498);

  /// The server answered `403`: it does not allow this to the user. The
  /// token stays good, so do not sign the user out.
  bool get isForbidden => isAuthError && statusCode == 403;

  /// The server refused playback or a transcode because the account needs
  /// a Plex Pass or a Remote Watch Pass ([PlexErrorType.passRequired]).
  /// The token is fine: do not sign the user out, tell them why.
  bool get isPassRequired => type == PlexErrorType.passRequired;

  /// What the server says it is doing, when this is the `503` a server
  /// answers during startup maintenance (documented from PMS 1.43.6):
  /// read from [body], a `Response` object in JSON or a `<Response>`
  /// element in XML. `null` for any other status or body. Wait
  /// [retryAfter] before asking again.
  PlexMaintenance? get maintenance {
    final text = body;
    if (statusCode != 503 || text == null || text.trim().isEmpty) return null;
    try {
      final Object? doc = looksLikeXml(text)
          ? plexXmlToJson(text)
          : jsonDecode(text);
      if (doc is! Map) return null;
      final response = asObject(doc['Response']);
      if (response == null) return null;
      final m = PlexMaintenance.fromJson(response);
      return m.state == null && m.title == null && m.code == null ? null : m;
    } on FormatException {
      return null;
    }
  }

  /// A copy with [type] replaced, keeping everything else.
  PlexException withType(PlexErrorType type) => PlexException(
    _message,
    type: type,
    statusCode: statusCode,
    path: _path,
    cause: cause,
    stackTrace: stackTrace,
    retryAfter: retryAfter,
    body: body,
  );

  @override
  String toString() {
    final parts = <String>['PlexException($type)'];
    if (statusCode != null) parts.add('status=$statusCode');
    if (path != null) parts.add('path=$path');
    parts.add(message);
    return parts.join(' ');
  }
}
