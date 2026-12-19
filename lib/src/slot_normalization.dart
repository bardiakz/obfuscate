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

/// Immutable token-normalization configuration shared identically by
/// slot validation and decoding so encode, validate, and decode never
/// drift.
final class SlotNormalization {
  /// Exact pinned set of boundary punctuation characters stripped when
  /// [stripBoundaryPunctuation] is `true`, and prohibited inside slot
  /// words during validation.
  static const String boundaryPunctuation = '. , ! ? ; : ، ؛ ؟ " \' ( ) « »';

  static const Set<int> _boundaryPunctuationRunes = {
    0x002E, // .
    0x002C, // ,
    0x0021, // !
    0x003F, // ?
    0x003B, // ;
    0x003A, // :
    0x060C, // ،
    0x061B, // ؛
    0x061F, // ؟
    0x0022, // "
    0x0027, // '
    0x0028, // (
    0x0029, // )
    0x00AB, // «
    0x00BB, // »
  };

  /// Exact pinned set of invisible bidi/control formatting characters
  /// stripped when [stripInvisibleFormatting] is `true`.
  ///
  /// Deliberately excludes U+200C (ZWNJ), which remains a validation
  /// warning rather than being silently removed.
  static const Set<int> invisibleFormattingRunes = {
    0x200B, // ZERO WIDTH SPACE
    0x200E, // LEFT-TO-RIGHT MARK
    0x200F, // RIGHT-TO-LEFT MARK
    0x061C, // ARABIC LETTER MARK
    0x2066, // LEFT-TO-RIGHT ISOLATE
    0x2067, // RIGHT-TO-LEFT ISOLATE
    0x2068, // FIRST STRONG ISOLATE
    0x2069, // POP DIRECTIONAL ISOLATE
    0xFEFF, // ZERO WIDTH NO-BREAK SPACE / BOM
  };

  /// Extra invisible bidi/control code points not covered by the legacy
  /// `map_validator.dart` heuristic range table.
  static const Set<int> extraInvisibleRunes = {
    0x061C, // ARABIC LETTER MARK
    0x2066, // LEFT-TO-RIGHT ISOLATE
    0x2067, // RIGHT-TO-LEFT ISOLATE
    0x2068, // FIRST STRONG ISOLATE
    0x2069, // POP DIRECTIONAL ISOLATE
  };

  final bool lowercase;
  final bool stripBoundaryPunctuation;
  final bool stripInvisibleFormatting;
  final bool normalizePersian;

  const SlotNormalization({
    this.lowercase = true,
    this.stripBoundaryPunctuation = true,
    this.stripInvisibleFormatting = true,
    this.normalizePersian = false,
  });

  /// Preset for English / Latin word slots.
  static const SlotNormalization english = SlotNormalization(
    lowercase: true,
    stripBoundaryPunctuation: true,
    stripInvisibleFormatting: true,
    normalizePersian: false,
  );

  /// Preset for Persian word slots (maps Arabic `ي`/`ى` -> `ی` and
  /// `ك` -> `ک`; does not fold `ة` -> `ه`).
  static const SlotNormalization persian = SlotNormalization(
    lowercase: false,
    stripBoundaryPunctuation: true,
    stripInvisibleFormatting: true,
    normalizePersian: true,
  );

  /// Returns `true` if [rune] is in the pinned boundary-punctuation set.
  static bool isBoundaryPunctuationRune(int rune) =>
      _boundaryPunctuationRunes.contains(rune);

  /// Returns `true` if [text] contains any character in the pinned
  /// boundary-punctuation set.
  static bool containsBoundaryPunctuation(String text) {
    for (final rune in text.runes) {
      if (_boundaryPunctuationRunes.contains(rune)) return true;
    }
    return false;
  }

  /// Returns `true` if [text] is non-empty and every character is in the
  /// pinned boundary-punctuation set.
  static bool isOnlyBoundaryPunctuation(String text) {
    if (text.isEmpty) return false;
    for (final rune in text.runes) {
      if (!_boundaryPunctuationRunes.contains(rune)) return false;
    }
    return true;
  }

  /// Returns `true` if [text] contains any character in
  /// [invisibleFormattingRunes].
  static bool containsInvisibleFormatting(String text) {
    for (final rune in text.runes) {
      if (invisibleFormattingRunes.contains(rune)) return true;
    }
    return false;
  }

  /// Returns `true` if [text] contains any code point in
  /// [extraInvisibleRunes].
  static bool containsExtraInvisibleFormatting(String text) {
    for (final rune in text.runes) {
      if (extraInvisibleRunes.contains(rune)) return true;
    }
    return false;
  }

  /// Strips pinned invisible bidi/control formatting characters when
  /// [stripInvisibleFormatting] is `true`.
  String stripInvisible(String text) {
    if (!stripInvisibleFormatting || text.isEmpty) return text;
    final buffer = StringBuffer();
    var changed = false;
    for (final rune in text.runes) {
      if (invisibleFormattingRunes.contains(rune)) {
        changed = true;
        continue;
      }
      buffer.writeCharCode(rune);
    }
    return changed ? buffer.toString() : text;
  }

  /// Normalizes a single token using the exact pinned order:
  /// 1. [stripInvisible]
  /// 2. `trim`
  /// 3. Strip leading/trailing boundary punctuation (if enabled)
  /// 4. Persian character folding (if enabled): `ي`/`ى` -> `ی`, `ك` -> `ک`
  /// 5. `toLowerCase` (if enabled)
  String normalizeToken(String raw) {
    var result = stripInvisible(raw).trim();
    if (result.isEmpty) return result;

    if (stripBoundaryPunctuation) {
      result = _stripBoundaryPunctuation(result);
      if (result.isEmpty) return result;
    }

    if (normalizePersian) {
      result = _foldPersian(result);
    }

    if (lowercase) {
      result = result.toLowerCase();
    }

    return result;
  }

  static String _stripBoundaryPunctuation(String text) {
    final runes = text.runes.toList(growable: false);
    var start = 0;
    var end = runes.length;
    while (start < end && _boundaryPunctuationRunes.contains(runes[start])) {
      start++;
    }
    while (end > start && _boundaryPunctuationRunes.contains(runes[end - 1])) {
      end--;
    }
    if (start == 0 && end == runes.length) return text;
    if (start == end) return '';
    return String.fromCharCodes(runes, start, end);
  }

  static String _foldPersian(String text) {
    final buffer = StringBuffer();
    var changed = false;
    for (final rune in text.runes) {
      switch (rune) {
        case 0x064A: // ي -> ی
        case 0x0649: // ى -> ی
          buffer.writeCharCode(0x06CC);
          changed = true;
        case 0x0643: // ك -> ک
          buffer.writeCharCode(0x06A9);
          changed = true;
        default:
          buffer.writeCharCode(rune);
      }
    }
    return changed ? buffer.toString() : text;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SlotNormalization &&
          lowercase == other.lowercase &&
          stripBoundaryPunctuation == other.stripBoundaryPunctuation &&
          stripInvisibleFormatting == other.stripInvisibleFormatting &&
          normalizePersian == other.normalizePersian;

  @override
  int get hashCode => Object.hash(
    lowercase,
    stripBoundaryPunctuation,
    stripInvisibleFormatting,
    normalizePersian,
  );

  @override
  String toString() =>
      'SlotNormalization(lowercase: $lowercase, '
      'stripBoundaryPunctuation: $stripBoundaryPunctuation, '
      'stripInvisibleFormatting: $stripInvisibleFormatting, '
      'normalizePersian: $normalizePersian)';
}
