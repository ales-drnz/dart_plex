// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Values that travel as HTTP headers. Not exported.
library;

import 'plex_error_type.dart';
import 'plex_exception.dart';

/// [value] as a header can carry it, or `null` when nothing is left.
///
/// `dart:io` refuses a header with anything but printable ASCII in it,
/// and a browser one with a character past Latin-1: the request would
/// never leave. A Latin letter loses its accent, a curly quote or a long
/// dash becomes the plain one, and what has no plain form is dropped. Not
/// percent-encoded: PMS shows the `%C3%B2` as it is.
String? headerValue(String value) {
  if (_isPlain(value)) return value.isEmpty ? null : value;
  final out = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 0x20 && rune < 0x7F) {
      out.writeCharCode(rune);
    } else {
      out.write(_plain[rune] ?? '');
    }
  }
  final cleaned = out.toString().replaceAll(_spaces, ' ').trim();
  return cleaned.isEmpty ? null : cleaned;
}

/// [id] as it is, or `null` when empty. Throws a [PlexErrorType.state]
/// [PlexException] when a header cannot carry it.
String? checkedIdentifier(String id) {
  if (_isPlain(id)) return id.isEmpty ? null : id;
  throw const PlexException(
    'The clientIdentifier holds a character that a header cannot carry. Use '
    'a UUID that you make once per installation.',
    type: PlexErrorType.state,
  );
}

/// Throws a [PlexErrorType.state] [PlexException] when [token] cannot be
/// sent as a header (a line break read from a file with it, say). The
/// message does not hold the token.
void checkToken(String? token) {
  if (token == null || _isPlain(token)) return;
  throw const PlexException(
    'The token holds a character that a header cannot carry, such as a '
    'line break or an accented letter.',
    type: PlexErrorType.state,
  );
}

/// Whether [value] is printable ASCII throughout.
bool _isPlain(String value) {
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (unit < 0x20 || unit >= 0x7F) return false;
  }
  return true;
}

final RegExp _spaces = RegExp(' +');

/// The plain form of a character, by code point.
final Map<int, String> _plain = {
  for (final MapEntry(key: plain, value: characters) in _plainForms.entries)
    for (final rune in characters.runes) rune: plain,
};

const Map<String, String> _plainForms = {
  // Tab, line breaks, no-break and narrow spaces.
  ' ': '\t\n\r\u00A0\u2002\u2003\u2009\u202F',
  "'": '\u2018\u2019\u201A\u201B\u2032\u00B4',
  '"': '\u201C\u201D\u201E\u201F\u2033\u00AB\u00BB',
  '-': '\u2010\u2011\u2012\u2013\u2014\u2212',
  '...': '\u2026',
  'A': 'ÀÁÂÃÄÅĀĂĄǍǞǠǺȀȂȦḀẠẢẤẦẨẪẬẮẰẲẴẶ',
  'a': 'àáâãäåāăąǎǟǡǻȁȃȧḁạảấầẩẫậắằẳẵặ',
  'AE': 'Æ',
  'ae': 'æ',
  'B': 'ḂḄḆ',
  'b': 'ḃḅḇ',
  'C': 'ÇĆĈĊČḈ',
  'c': 'çćĉċčḉ',
  'D': 'ĎḊḌḎḐḒĐÐ',
  'd': 'ďḋḍḏḑḓđð',
  'E': 'ÈÉÊËĒĔĖĘĚȄȆȨḔḖḘḚḜẸẺẼẾỀỂỄỆ',
  'e': 'èéêëēĕėęěȅȇȩḕḗḙḛḝẹẻẽếềểễệ',
  'F': 'Ḟ',
  'f': 'ḟ',
  'G': 'ĜĞĠĢǦǴḠ',
  'g': 'ĝğġģǧǵḡ',
  'H': 'ĤȞḢḤḦḨḪĦ',
  'h': 'ĥȟḣḥḧḩḫẖħ',
  'I': 'ÌÍÎÏĨĪĬĮİǏȈȊḬḮỈỊ',
  'i': 'ìíîïĩīĭįǐȉȋḭḯỉịı',
  'J': 'Ĵ',
  'j': 'ĵǰ',
  'K': 'ĶǨḰḲḴ',
  'k': 'ķǩḱḳḵ',
  'L': 'ĹĻĽḶḸḺḼŁ',
  'l': 'ĺļľḷḹḻḽł',
  'M': 'ḾṀṂ',
  'm': 'ḿṁṃ',
  'N': 'ÑŃŅŇǸṄṆṈṊ',
  'n': 'ñńņňǹṅṇṉṋ',
  'O': 'ÒÓÔÕÖŌŎŐƠǑǪǬȌȎȪȬȮȰṌṎṐṒỌỎỐỒỔỖỘỚỜỞỠỢØ',
  'o': 'òóôõöōŏőơǒǫǭȍȏȫȭȯȱṍṏṑṓọỏốồổỗộớờởỡợø',
  'OE': 'Œ',
  'oe': 'œ',
  'P': 'ṔṖ',
  'p': 'ṕṗ',
  'R': 'ŔŖŘȐȒṘṚṜṞ',
  'r': 'ŕŗřȑȓṙṛṝṟ',
  'S': 'ŚŜŞŠȘṠṢṤṦṨ',
  's': 'śŝşšșṡṣṥṧṩ',
  'SS': 'ẞ',
  'ss': 'ß',
  'T': 'ŢŤȚṪṬṮṰŦ',
  't': 'ţťțṫṭṯṱẗŧ',
  'Th': 'Þ',
  'th': 'þ',
  'U': 'ÙÚÛÜŨŪŬŮŰŲƯǓǕǗǙǛȔȖṲṴṶṸṺỤỦỨỪỬỮỰ',
  'u': 'ùúûüũūŭůűųưǔǖǘǚǜȕȗṳṵṷṹṻụủứừửữự',
  'V': 'ṼṾ',
  'v': 'ṽṿ',
  'W': 'ŴẀẂẄẆẈ',
  'w': 'ŵẁẃẅẇẉẘ',
  'X': 'ẊẌ',
  'x': 'ẋẍ',
  'Y': 'ÝŶŸȲẎỲỴỶỸ',
  'y': 'ýÿŷȳẏẙỳỵỷỹ',
  'Z': 'ŹŻŽẐẒẔ',
  'z': 'źżžẑẓẕ',
};
