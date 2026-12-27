// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Lenient readers for the JSON PMS sends, shared by every model. Not
/// exported.
///
/// PMS is loose with types — a number can come back as a string, a flag as
/// `1` or `"1"` — so each reader takes whatever arrived and answers `null`
/// (or `false`, an empty list) for anything it cannot read. None throws.
library;

export '../shared/raw_json.dart';

/// A string, or the [Object.toString] of anything else.
String? asString(Object? v) => v == null ? null : '$v';

/// An int, from an int, a finite double (truncated) or a numeric string
/// (`"12"`, and `"12.0"` as the double would be).
int? asInt(Object? v) => switch (v) {
  int() => _isJavaScript && !v.isFinite ? null : v,
  double() => v.isFinite ? v.toInt() : null,
  String() => int.tryParse(v) ?? asInt(double.tryParse(v)),
  _ => null,
};

/// In JavaScript the two are one number.
const bool _isJavaScript = identical(0, 0.0);

/// A double, from a double, an int or a numeric string.
double? asDouble(Object? v) => switch (v) {
  double() => v,
  int() => v.toDouble(),
  String() => double.tryParse(v),
  _ => null,
};

/// `true` for `true`, `1`, `"1"` and `"true"` (plex.tv's XML routes
/// write flags as words); `false` for anything else.
bool asBool(Object? v) => v == true || v == 1 || v == '1' || v == 'true';

/// An ISO-8601 timestamp, in UTC. One without a zone is read as UTC, not
/// as this device's local time: a server does not know the device's zone
/// (plex.tv's v2 routes write `Z`; its legacy XML writes
/// `2024-01-02 03:04:05 UTC`, read too).
DateTime? asUtcDateTime(Object? v) {
  if (v is! String) return null;
  var s = v.trim();
  if (s.endsWith(' UTC')) s = '${s.substring(0, s.length - 4)}Z';
  final fast = isoUtcFast(s);
  if (fast != null) return fast;
  final d = DateTime.tryParse(s);
  if (d == null || d.isUtc) return d;
  return DateTime.utc(
    d.year,
    d.month,
    d.day,
    d.hour,
    d.minute,
    d.second,
    d.millisecond,
    d.microsecond,
  );
}

/// A `YYYY-MM-DD` calendar date as UTC midnight; tolerant of a full
/// timestamp.
DateTime? asCalendarDate(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final fast = isoDateFast(v);
  if (fast != null) return fast;
  final d = DateTime.tryParse(v);
  if (d == null) return null;
  return d.isUtc ? d : DateTime.utc(d.year, d.month, d.day);
}

/// `YYYY-MM-DDTHH:MM:SS[.fraction]Z` (a space instead of the `T` too) as a
/// UTC [DateTime], read without the general parser: the shape servers send,
/// about ten times faster than [DateTime.tryParse]. `null` for any other
/// shape, or a field out of range, for the caller to hand to
/// [DateTime.tryParse]. A fraction past microseconds is cut off, as
/// [DateTime.parse] does.
DateTime? isoUtcFast(String s) {
  final n = s.length;
  if (n < 20 ||
      s.codeUnitAt(n - 1) != 0x5A || // Z
      s.codeUnitAt(4) != 0x2D || // -
      s.codeUnitAt(7) != 0x2D ||
      (s.codeUnitAt(10) != 0x54 && s.codeUnitAt(10) != 0x20) || // T or space
      s.codeUnitAt(13) != 0x3A || // :
      s.codeUnitAt(16) != 0x3A) {
    return null;
  }
  final year = _digits(s, 0, 4);
  final month = _digits(s, 5, 2);
  final day = _digits(s, 8, 2);
  final hour = _digits(s, 11, 2);
  final minute = _digits(s, 14, 2);
  final second = _digits(s, 17, 2);
  if (year < 0 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59 ||
      second < 0 ||
      second > 59) {
    return null;
  }
  var micros = 0;
  if (n > 20) {
    if (s.codeUnitAt(19) != 0x2E || n == 21) return null; // .
    var scale = 100000;
    for (var i = 20; i < n - 1; i++) {
      final c = s.codeUnitAt(i) - 0x30;
      if (c < 0 || c > 9) return null;
      micros += c * scale;
      scale ~/= 10;
    }
  }
  final date = DateTime.utc(year, month, day, hour, minute, second, 0, micros);
  // 31 February and the like roll over in DateTime.utc: leave them to the
  // general parser.
  return date.day == day ? date : null;
}

/// `YYYY-MM-DD` as UTC midnight, read without the general parser; `null`
/// for any other shape or a field out of range.
DateTime? isoDateFast(String s) {
  if (s.length != 10 || s.codeUnitAt(4) != 0x2D || s.codeUnitAt(7) != 0x2D) {
    return null;
  }
  final year = _digits(s, 0, 4);
  final month = _digits(s, 5, 2);
  final day = _digits(s, 8, 2);
  if (year < 0 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime.utc(year, month, day);
  return date.day == day ? date : null;
}

/// The [count] decimal digits of [s] at [start] as a number; -1 when one
/// is not a digit.
int _digits(String s, int start, int count) {
  var value = 0;
  for (var i = start; i < start + count; i++) {
    final c = s.codeUnitAt(i) - 0x30;
    if (c < 0 || c > 9) return -1;
    value = value * 10 + c;
  }
  return value;
}

/// Seconds since the epoch, in UTC; `null` for a value outside
/// [DateTime]'s range.
DateTime? asEpochSeconds(Object? v) {
  final s = asInt(v);
  // DateTime holds 8.64e15 ms either side of the epoch.
  if (s == null || s.abs() > 8640000000000) return null;
  return DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);
}

/// The `MediaContainer` of [json], or [json] itself when it has none (a
/// plex.tv answer, an entry already unwrapped). Empty for anything that
/// is not a JSON object.
Map<String, Object?> mediaContainer(Object? json) {
  if (json is! Map<String, Object?>) return const {};
  final c = json['MediaContainer'];
  return c is Map<String, Object?> ? c : json;
}

/// The objects of a JSON array, each read by [parser]; anything else in it
/// is skipped.
List<T> asObjectList<T>(Object? v, T Function(Map<String, Object?>) parser) => [
  if (v is List)
    for (final e in v)
      if (e is Map<String, Object?>) parser(e),
];

/// [v] itself when it is a JSON object, its first element when it is a
/// list starting with one (the XML shape of a single child); else `null`.
Map<String, Object?>? asObject(Object? v) => switch (v) {
  final Map<String, Object?> m => m,
  [final Map<String, Object?> m, ...] => m,
  _ => null,
};

/// The entries of a comma-separated string (`"server,player"`), trimmed,
/// the empty ones dropped.
List<String> asCsv(Object? v) => (asString(v) ?? '')
    .split(',')
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList(growable: false);

/// The `tag` of each `{tag: …}` entry of a tag array (`Genre`, `Mood`,
/// `Role`, …).
List<String> tagNames(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map && e['tag'] is String) e['tag'] as String,
];
