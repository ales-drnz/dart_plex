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

  /// An operation that declares [parameters] and [body].
  const SpecOperation({required this.parameters, this.body});
}

/// What the wrappers sent to one operation.
final class SentToOperation {
  /// Names of the query parameters, in lower case.
  final Set<String> parameters = {};

  /// JSON bodies.
  final List<Object?> bodies = [];
}

/// The gaps between [operations] and [sent], a line each: `GET /a` for an
/// operation never called, `GET /a ? name` for a query parameter and
/// `POST /a : Field.Inner` for a field of the body never sent.
///
/// An object of a body that holds [freeFormKey] is a map of the caller's,
/// who can send any field of it. [resolve] follows a `$ref`.
Set<String> specGaps(
  Map<String, SpecOperation> operations,
  Map<String, SentToOperation> sent, {
  required String freeFormKey,
  required Map<String, Object?> Function(String ref) resolve,
}) {
  final gaps = <String>{};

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
    if (objects.any((o) => o.containsKey(freeFormKey))) return;
    // Where only a plain value or an empty object was ever sent, the whole
    // object is what is missing, not each of its fields.
    properties(schema).forEach((name, inner) {
      final values = [
        for (final o in objects)
          for (final e in o.entries)
            if (e.key.toLowerCase() == name.toLowerCase()) e.value,
      ];
      if (values.isEmpty) {
        gaps.add('$at$name');
      } else {
        walk('$at$name.', inner, values);
      }
    });
  }

  operations.forEach((operation, spec) {
    final got = sent[operation];
    if (got == null) {
      gaps.add(operation);
      return;
    }
    for (final p in spec.parameters) {
      if (!got.parameters.contains(p.toLowerCase())) {
        gaps.add('$operation ? $p');
      }
    }
    if (spec.body != null) walk('$operation : ', spec.body, got.bodies);
  });
  return gaps;
}

/// Splits [gaps] by [reasons], keyed like a gap. In a key, `*` stands for
/// any run of characters. Upper and lower case do not matter.
///
/// Answers the gaps without a reason, and the reasons that explain none:
/// something sends them now, or the document no longer has them.
({List<String> open, List<String> stale}) explainGaps(
  Set<String> gaps,
  Map<String, String> reasons,
) {
  final patterns = {
    for (final key in reasons.keys)
      key: RegExp(
        '^${key.split('*').map(RegExp.escape).join('.*')}\$',
        caseSensitive: false,
      ),
  };
  final used = <String>{};
  final open = <String>[];
  for (final gap in gaps) {
    final matching = patterns.entries.where((e) => e.value.hasMatch(gap));
    if (matching.isEmpty) open.add(gap);
    used.addAll(matching.map((e) => e.key));
  }
  return (
    open: open..sort(),
    stale: reasons.keys.where((k) => !used.contains(k)).toList(),
  );
}
