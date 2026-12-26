// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The field-level half of the upstream spec check
/// (`spec_drift_watchdog_test.dart`), offline.
library;

import 'package:test/test.dart';

import '_helpers/spec_details.dart';

Map<String, Object?> _spec({
  Map<String, Object?> parameter = const {'type': 'boolean'},
  String name = 'sort',
  Map<String, Object?> properties = const {},
}) => {
  'paths': {
    '/items': {
      'get': {
        'parameters': [
          {'name': name, 'in': 'query', 'schema': parameter},
        ],
        'responses': {
          '200': {
            'content': {
              'application/json': {
                'schema': {
                  'type': 'array',
                  'items': {'type': 'object', 'properties': properties},
                },
              },
            },
          },
        },
      },
    },
  },
  'components': {
    'schemas': {
      'Item': {'type': 'object', 'properties': properties},
    },
  },
};

void main() {
  test('equal documents have no differences', () {
    expect(specDetailChanges(_spec(), _spec()), isEmpty);
  });

  test('a parameter that takes another type is a change', () {
    expect(
      specDetailChanges(
        _spec(),
        _spec(
          parameter: {
            'oneOf': [
              {'type': 'boolean'},
              {
                'type': 'string',
                'enum': ['1', '0'],
              },
            ],
          },
        ),
      ),
      [
        // ignore: no_adjacent_strings_in_list
        '~ GET /items: query parameter sort '
            '(boolean → oneOf[boolean, string {0, 1}])',
      ],
    );
  });

  test('a renamed parameter is one gone and one new', () {
    expect(specDetailChanges(_spec(), _spec(name: 'order')), [
      '+ GET /items: query parameter order (boolean)',
      '- GET /items: query parameter sort (boolean)',
    ]);
  });

  test('a new field shows in the answer and in the schema', () {
    expect(
      specDetailChanges(
        _spec(),
        _spec(
          properties: {
            'SkipCount': {'type': 'integer', 'format': 'int32'},
          },
        ),
      ),
      [
        '+ GET /items: answer 200[].SkipCount (integer int32)',
        '+ schema Item: SkipCount (integer int32)',
      ],
    );
  });
}
