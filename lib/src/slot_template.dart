// Copyright 2025-2026 bardiakz
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'exceptions.dart';
import 'slot_normalization.dart';

/// Compiled clause template for [PositionalSlotCodec].
///
/// Parses patterns like `"{0}"`, `"The {0}, {1} {2} the {3}."`, or
/// `"{0} {1} {2} و {3} را آورد."` into immutable literal slices:
/// - [glueWords] (length `slotCount + 1`): standalone glue tokens before
///   slot `k` (and trailing clause glue at index `slotCount`).
/// - [prefixPunctuation] (length `slotCount`): boundary punctuation
///   attached directly before slot `k`.
/// - [suffixPunctuation] (length `slotCount`): boundary punctuation
///   attached directly after slot `k`.
final class SlotTemplate {
  static final RegExp _whitespace = RegExp(r'\s+');
  static final RegExp _singleWhitespace = RegExp(r'\s');
  static final RegExp _nonNegativeInt = RegExp(r'^[0-9]+$');

  final String pattern;
  final bool capitalizeClauseStart;
  final int slotCount;
  final List<List<String>> glueWords;
  final List<String> prefixPunctuation;
  final List<String> suffixPunctuation;

  SlotTemplate._({
    required this.pattern,
    required this.capitalizeClauseStart,
    required this.slotCount,
    required this.glueWords,
    required this.prefixPunctuation,
    required this.suffixPunctuation,
  });

  /// Parses and validates [pattern], throwing [InvalidMapException] on
  /// malformed braces, non-contiguous or out-of-order slot indices,
  /// missing whitespace between interior slots, or non-punctuation text
  /// fused directly onto a slot placeholder.
  factory SlotTemplate.parse(
    String pattern, {
    bool capitalizeClauseStart = false,
  }) {
    final literals = <String>[];
    var expectedSlot = 0;
    var i = 0;
    final current = StringBuffer();

    while (i < pattern.length) {
      final ch = pattern[i];
      if (ch == '}') {
        throw InvalidMapException(
          'Unmatched "}" at offset $i in template "$pattern".',
        );
      }
      if (ch == '{') {
        final close = pattern.indexOf('}', i + 1);
        if (close == -1) {
          throw InvalidMapException(
            'Unmatched "{" at offset $i in template "$pattern".',
          );
        }
        final inner = pattern.substring(i + 1, close);
        if (inner.contains('{')) {
          throw InvalidMapException(
            'Nested "{" in placeholder at offset $i of template "$pattern".',
          );
        }
        if (inner.isEmpty) {
          throw InvalidMapException(
            'Empty placeholder "{}" at offset $i in template "$pattern".',
          );
        }
        if (!_nonNegativeInt.hasMatch(inner)) {
          throw InvalidMapException(
            'Invalid slot placeholder "{$inner}" at offset $i in template '
            '"$pattern". Expected non-negative integer index.',
          );
        }
        final slotIdx = int.tryParse(inner);
        if (slotIdx == null) {
          throw InvalidMapException(
            'Slot placeholder "{$inner}" overflows int in template "$pattern".',
          );
        }
        if (slotIdx != expectedSlot) {
          throw InvalidMapException(
            'Slot placeholders must be contiguous 0..N-1 in strictly '
            'ascending order; expected {$expectedSlot} but found {$slotIdx} '
            'at offset $i in template "$pattern".',
          );
        }
        literals.add(current.toString());
        current.clear();
        expectedSlot++;
        i = close + 1;
        continue;
      }
      current.write(ch);
      i++;
    }

    if (expectedSlot == 0) {
      throw InvalidMapException(
        'Template "$pattern" must contain at least one slot placeholder "{0}".',
      );
    }

    literals.add(current.toString());
    final slotCount = expectedSlot;

    final glueWords = List<List<String>>.filled(slotCount + 1, const []);
    final prefixPunctuation = List<String>.filled(slotCount, '');
    final suffixPunctuation = List<String>.filled(slotCount, '');

    // literals[0]: leading clause glue and/or opening punctuation.
    final leading = literals[0];
    if (!_singleWhitespace.hasMatch(leading)) {
      if (leading.isNotEmpty) {
        if (!SlotNormalization.isOnlyBoundaryPunctuation(leading)) {
          throw InvalidMapException(
            'Leading text "$leading" fuses non-punctuation characters onto '
            '{0} in template "$pattern". Add whitespace after "$leading".',
          );
        }
        prefixPunctuation[0] = leading;
      }
    } else {
      final matches = _whitespace.allMatches(leading).toList(growable: false);
      final lastWs = matches.last;
      final prefixPart = leading.substring(lastWs.end);
      final gluePart = leading.substring(0, lastWs.start);
      if (prefixPart.isNotEmpty) {
        if (!SlotNormalization.isOnlyBoundaryPunctuation(prefixPart)) {
          throw InvalidMapException(
            'Text "$prefixPart" fuses non-punctuation characters onto {0} in '
            'template "$pattern". Add whitespace before {0}.',
          );
        }
        prefixPunctuation[0] = prefixPart;
      }
      glueWords[0] = _splitWords(gluePart);
    }

    // literals[1 .. slotCount - 1]: interior segments between slots.
    for (var k = 1; k < slotCount; k++) {
      final lit = literals[k];
      final matches = _whitespace.allMatches(lit).toList(growable: false);
      if (matches.isEmpty) {
        throw InvalidMapException(
          'Interior segment "$lit" between {${k - 1}} and {$k} must contain '
          'at least one whitespace character in template "$pattern".',
        );
      }
      final firstWs = matches.first;
      final lastWs = matches.last;

      final suffixPart = lit.substring(0, firstWs.start);
      final prefixPart = lit.substring(lastWs.end);
      final middlePart = firstWs.end < lastWs.start
          ? lit.substring(firstWs.end, lastWs.start)
          : '';

      if (suffixPart.isNotEmpty) {
        if (!SlotNormalization.isOnlyBoundaryPunctuation(suffixPart)) {
          throw InvalidMapException(
            'Text "$suffixPart" fuses non-punctuation characters onto '
            '{${k - 1}} in template "$pattern". Add whitespace after '
            '{${k - 1}}.',
          );
        }
        suffixPunctuation[k - 1] = suffixPart;
      }
      if (prefixPart.isNotEmpty) {
        if (!SlotNormalization.isOnlyBoundaryPunctuation(prefixPart)) {
          throw InvalidMapException(
            'Text "$prefixPart" fuses non-punctuation characters onto {$k} in '
            'template "$pattern". Add whitespace before {$k}.',
          );
        }
        prefixPunctuation[k] = prefixPart;
      }
      glueWords[k] = _splitWords(middlePart);
    }

    // literals[slotCount]: trailing clause glue and/or closing punctuation.
    final trailing = literals[slotCount];
    if (!_singleWhitespace.hasMatch(trailing)) {
      if (trailing.isNotEmpty) {
        if (!SlotNormalization.isOnlyBoundaryPunctuation(trailing)) {
          throw InvalidMapException(
            'Trailing text "$trailing" fuses non-punctuation characters onto '
            '{${slotCount - 1}} in template "$pattern". Add whitespace before '
            '"$trailing".',
          );
        }
        suffixPunctuation[slotCount - 1] = trailing;
      }
    } else {
      final matches = _whitespace.allMatches(trailing).toList(growable: false);
      final firstWs = matches.first;
      final suffixPart = trailing.substring(0, firstWs.start);
      final gluePart = trailing.substring(firstWs.end);
      if (suffixPart.isNotEmpty) {
        if (!SlotNormalization.isOnlyBoundaryPunctuation(suffixPart)) {
          throw InvalidMapException(
            'Text "$suffixPart" fuses non-punctuation characters onto '
            '{${slotCount - 1}} in template "$pattern". Add whitespace after '
            '{${slotCount - 1}}.',
          );
        }
        suffixPunctuation[slotCount - 1] = suffixPart;
      }
      glueWords[slotCount] = _splitWords(gluePart);
    }

    return SlotTemplate._(
      pattern: pattern,
      capitalizeClauseStart: capitalizeClauseStart,
      slotCount: slotCount,
      glueWords: List<List<String>>.unmodifiable([
        for (final words in glueWords) List<String>.unmodifiable(words),
      ]),
      prefixPunctuation: List<String>.unmodifiable(prefixPunctuation),
      suffixPunctuation: List<String>.unmodifiable(suffixPunctuation),
    );
  }

  static List<String> _splitWords(String segment) {
    final trimmed = segment.trim();
    if (trimmed.isEmpty) return const [];
    return trimmed.split(_whitespace);
  }

  /// Returns `true` if any slot has non-empty prefix or suffix punctuation
  /// attached directly to it.
  bool get hasAttachedPunctuation =>
      prefixPunctuation.any((p) => p.isNotEmpty) ||
      suffixPunctuation.any((p) => p.isNotEmpty);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SlotTemplate &&
          pattern == other.pattern &&
          capitalizeClauseStart == other.capitalizeClauseStart;

  @override
  int get hashCode => Object.hash(pattern, capitalizeClauseStart);

  @override
  String toString() =>
      'SlotTemplate(pattern: "$pattern", '
      'capitalizeClauseStart: $capitalizeClauseStart)';
}
