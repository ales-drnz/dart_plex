// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The differences between two OpenAPI documents below the level of the
/// operation: parameters, body and answer fields, schema properties, enum
/// values. The same file in dart_plex and dart_jellyfin.
library;

/// What changed from [pinned] to [latest], one line each, sorted. An
/// operation or a named schema that only one of them has is one line, and
/// operations are left to the caller.
List<String> specDetailChanges(Object? pinned, Object? latest) {
  final before = _details(pinned);
  final after = _details(latest);
  final out = <String>[];
  for (final place in {...before.keys, ...after.keys}) {
    final a = before[place];
    final b = after[place];
    if (a == null || b == null) {
      if (!place.startsWith('schema ')) continue;
      out.add('${a == null ? '+' : '-'} $place');
      continue;
    }
    for (final field in {...a.keys, ...b.keys}) {
      final was = a[field];
      final now = b[field];
      if (was == now) continue;
      out.add(switch ((was, now)) {
        (null, _) => '+ $place: $field ($now)',
        (_, null) => '- $place: $field ($was)',
        _ => '~ $place: $field ($was → $now)',
      });
    }
  }
  return out..sort();
}

/// Every operation and named schema, with the type of each field in it.
Map<String, Map<String, String>> _details(Object? spec) {
  final out = <String, Map<String, String>>{};
  final root = _map(spec);
  final components = _map(root['components']);
  final sharedParameters = _map(components['parameters']);
  _map(root['paths']).forEach((path, item) {
    final operations = _map(item);
    for (final method in const ['get', 'post', 'put', 'delete', 'patch']) {
      if (operations[method] is! Map) continue;
      final operation = _map(operations[method]);
      final fields = out['${method.toUpperCase()} $path'] = {};
      if (operation['deprecated'] == true) fields['(deprecated)'] = 'yes';
      for (final list in [operations['parameters'], operation['parameters']]) {
        for (final entry in list is List ? list : const <Object?>[]) {
          var parameter = _map(entry);
          if (parameter[r'$ref'] case final String ref) {
            parameter = _map(sharedParameters[ref.split('/').last]);
          }
          final name = '${parameter['in']} parameter ${parameter['name']}';
          _walk(parameter['schema'], name, fields);
          if (parameter['required'] == true) {
            fields['$name (required)'] = 'yes';
          }
        }
      }
      _content(operation['requestBody'], 'body', fields);
      _map(operation['responses']).forEach(
        (status, response) => _content(response, 'answer $status', fields),
      );
    }
  });
  _map(components['schemas']).forEach((name, schema) {
    _walk(schema, '', out['schema $name'] = {});
  });
  return out;
}

void _content(Object? node, String place, Map<String, String> fields) {
  final content = _map(_map(node)['content']);
  // The media types of one body share their schema.
  if (content.isEmpty) return;
  _walk(_map(content.values.first)['schema'], place, fields);
}

/// Records the type of [schema] at [place], and of what it contains.
void _walk(Object? schema, String place, Map<String, String> fields) {
  final node = _map(schema);
  if (node.isEmpty) return;
  fields[place.isEmpty ? '(itself)' : place] = _type(node);
  _map(node['properties']).forEach(
    (name, child) =>
        _walk(child, place.isEmpty ? '$name' : '$place.$name', fields),
  );
  if (node['items'] is Map) _walk(node['items'], '$place[]', fields);
  if (node['additionalProperties'] is Map) {
    _walk(node['additionalProperties'], '$place{}', fields);
  }
  if (node['allOf'] case final List<Object?> parts) {
    for (final part in parts) {
      // A reference is the type of this field; the rest adds to it.
      if (!_map(part).containsKey(r'$ref')) _walk(part, place, fields);
    }
  }
}

/// One line for the type of [node], without what it contains.
String _type(Map<Object?, Object?> node) {
  if (node[r'$ref'] case final String ref) return ref.split('/').last;
  final type = node['type'];
  final parts = [
    if (type is List) type.join('|') else if (type != null) '$type',
    if (node['format'] != null) '${node['format']}',
    if (node['nullable'] == true) 'or null',
    if (node.containsKey('const')) '= ${node['const']}',
    if (node['enum'] case final List<Object?> values)
      '{${(values.map((v) => '$v').toList()..sort()).join(', ')}}',
    for (final key in const ['oneOf', 'anyOf', 'allOf'])
      if (node[key] case final List<Object?> options)
        '$key[${options.map((o) => _type(_map(o))).join(', ')}]',
  ];
  return parts.isEmpty ? 'any' : parts.join(' ');
}

Map<Object?, Object?> _map(Object? node) =>
    node is Map<Object?, Object?> ? node : const {};
