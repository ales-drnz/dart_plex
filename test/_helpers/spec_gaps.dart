// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// What an OpenAPI document has and the sub-APIs never send. The same file
/// in dart_plex and dart_jellyfin.
library;

/// One operation of a document, with what may travel in it.
final class SpecOperation {
  /// Query parameters, spelt as in the document.
  final Set<String> parameters;

  /// The schema of the JSON body, or `null` without one.
  final Map<String, Object?>? body;

  /// Whether it takes a body at all, JSON or not.
  final bool takesBody;

  /// An operation that declares [parameters] and [body].
  const SpecOperation({
    required this.parameters,
    this.body,
    this.takesBody = false,
  });
}

/// What the wrappers sent to one operation.
final class SentToOperation {
  /// Names of the query parameters, in lower case.
  final Set<String> parameters = {};

  /// JSON bodies.
  final List<Object?> bodies = [];

  /// Whether any call carried a body, JSON or not.
  bool sentBody = false;
}

/// What [specGaps] found. Each entry is `GET /a` for an operation,
/// `GET /a ? name` for a query parameter, `POST /a : Field.Inner` for a field
/// of the body and `POST /a : *` for a body with no fields to name.
final class SpecGaps {
  /// Never sent.
  final Set<String> missing = {};

  /// Sent only as an entry of a map the caller writes: nothing typed names it.
  final Set<String> inMaps = {};

  /// Sent.
  final Set<String> sent = {};
}

/// What [operations] have and [sent] lacks.
///
/// An object of a body that holds [freeFormKey] is a map of the caller's:
/// the fields that no typed argument fills go to [SpecGaps.inMaps].
/// [resolve] follows a `$ref`.
SpecGaps specGaps(
  Map<String, SpecOperation> operations,
  Map<String, SentToOperation> sent, {
  required String freeFormKey,
  required Map<String, Object?> Function(String ref) resolve,
}) {
  final gaps = SpecGaps();

  Map<String, Object?> properties(Object? schema) {
    if (schema is! Map<String, Object?>) return const {};
    if (schema[r'$ref'] case final String ref) return properties(resolve(ref));
    return {
      ...?(schema['properties'] as Map<String, Object?>?),
      for (final key in const ['allOf', 'oneOf', 'anyOf'])
        for (final part in schema[key] as List<Object?>? ?? const [])
          ...properties(part),
      if (schema['items'] case final Object items) ...properties(items),
    };
  }

  void walk(String at, Object? schema, List<Object?> samples) {
    final objects = [
      for (final s in samples)
        for (final o in s is List<Object?> ? s : [s])
          if (o is Map<String, Object?>) o,
    ];
    final inMap = objects.any((o) => o.containsKey(freeFormKey));
    // Where only a plain value or an empty object was ever sent, the whole
    // object is what is missing, not each of its fields.
    properties(schema).forEach((name, inner) {
      final values = [
        for (final o in objects)
          for (final e in o.entries)
            if (e.key.toLowerCase() == name.toLowerCase()) e.value,
      ];
      if (values.isEmpty) {
        (inMap ? gaps.inMaps : gaps.missing).add('$at$name');
      } else {
        gaps.sent.add('$at$name');
        walk('$at$name.', inner, values);
      }
    });
  }

  operations.forEach((operation, spec) {
    final got = sent[operation];
    if (got == null) {
      gaps.missing.add(operation);
      return;
    }
    gaps.sent.add(operation);
    for (final p in spec.parameters) {
      (got.parameters.contains(p.toLowerCase()) ? gaps.sent : gaps.missing).add(
        '$operation ? $p',
      );
    }
    if (!spec.takesBody) return;
    final before = gaps.missing.length + gaps.inMaps.length + gaps.sent.length;
    if (!got.sentBody) {
      gaps.missing.add('$operation : *');
    } else if (spec.body != null) {
      walk('$operation : ', spec.body, got.bodies);
      if (before ==
          gaps.missing.length + gaps.inMaps.length + gaps.sent.length) {
        gaps.sent.add('$operation : *');
      }
    }
  });
  return gaps;
}

/// Splits [gaps] by [reasons], keyed like a gap. In a key, `*` stands for
/// any run of characters. Upper and lower case do not matter.
///
/// Answers the gaps without a reason; the reasons that explain none, because
/// something sends them now or the document no longer has them; and the
/// reasons that also match an entry of [sent], which would hide it if it
/// were lost. A key that ends in ` ? *` or ` : *` speaks for all the rest of an
/// operation on purpose, and is not one of these.
({List<String> open, List<String> stale, List<String> tooWide}) explainGaps(
  Set<String> gaps,
  Map<String, String> reasons, {
  required Set<String> sent,
}) {
  final open = {...gaps};
  final stale = <String>[];
  final tooWide = <String>[];
  for (final key in reasons.keys) {
    final pattern = RegExp(
      '^${key.split('*').map(RegExp.escape).join('.*')}\$',
      caseSensitive: false,
    );
    final explained = gaps.where(pattern.hasMatch).toList();
    if (explained.isEmpty) stale.add(key);
    open.removeAll(explained);
    if (key.endsWith(' ? *') || key.endsWith(' : *')) continue;
    for (final s in sent) {
      if (pattern.hasMatch(s)) tooWide.add('$key hides $s');
    }
  }
  return (open: open.toList()..sort(), stale: stale, tooWide: tooWide);
}
