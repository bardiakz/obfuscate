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

import 'internal/unicode_checks.dart';
import 'obfuscation_method.dart';

/// Result of [validateMap]. [errors] are things that will cause
/// incorrect encode/decode and must be fixed. [warnings] are things
/// that are risky but not necessarily wrong (e.g. a combining mark
/// that might render oddly in some clients).
class MapValidationResult {
  final List<String> errors;
  final List<String> warnings;

  MapValidationResult(this.errors, this.warnings);

  bool get isValid => errors.isEmpty;

  @override
  String toString() {
    final b = StringBuffer();
    if (errors.isNotEmpty) {
      b.writeln('Errors:');
      for (final e in errors) {
        b.writeln('  - $e');
      }
    }
    if (warnings.isNotEmpty) {
      b.writeln('Warnings:');
      for (final w in warnings) {
        b.writeln('  - $w');
      }
    }
    if (errors.isEmpty && warnings.isEmpty) {
      b.writeln('Map OK, no issues found.');
    }
    return b.toString();
  }
}

/// Validates a character map before it's used to build a codec.
///
/// [kind] determines which checks apply:
/// - [MapKind.substitution]: checks bijectivity and empty values, and
///   flags combining/zero-width characters used as output values
///   (warning only — these can render invisibly or get merged into a
///   neighboring character by Unicode normalization on paste/copy).
/// - [MapKind.token]: additionally requires that no value contains
///   [delimiter], since that would make splitting on decode ambiguous.
///
/// [requiredDomain], if provided, checks that every character in it
/// has an entry in [map] — use this to enforce e.g. "must cover all
/// 16 hex digits" for maps intended for use with [NibbleCodec].
///
/// This function never throws; it always returns a result you inspect.
/// Codec constructors call this internally and throw on `!isValid`.
MapValidationResult validateMap(
  Map<String, String> map, {
  required MapKind kind,
  String delimiter = ' ',
  Iterable<String>? requiredDomain,
}) {
  final errors = <String>[];
  final warnings = <String>[];

  if (map.isEmpty) {
    errors.add('Map is empty.');
    return MapValidationResult(errors, warnings);
  }

  // 1. Bijectivity: every output value must come from exactly one key.
  //    This is the check that would have caught OBF_FA1_Q and OBF_FA1_9
  //    both mapping to 'ز' — instead of only surfacing as a runtime
  //    print() warning the first time someone happened to decode it.
  final seenBy = <String, String>{};
  map.forEach((key, value) {
    final firstKey = seenBy[value];
    if (firstKey != null) {
      errors.add('Collision: "$firstKey" and "$key" both map to "$value"');
    } else {
      seenBy[value] = key;
    }
  });

  // 2. Empty values are never valid.
  map.forEach((key, value) {
    if (value.isEmpty) {
      errors.add('Empty mapping for key "$key"');
    }
  });

  // 3. Kind-specific checks.
  if (kind == MapKind.substitution) {
    map.forEach((key, value) {
      if (looksLikeCombiningOrZeroWidth(value)) {
        warnings.add(
          '"$key" -> "$value" is a combining/zero-width character; '
          'may render invisibly, or merge into a neighboring character '
          'under Unicode normalization (e.g. NFC applied by some '
          'clipboard managers or messaging apps).',
        );
      }
    });
  } else {
    map.forEach((key, value) {
      if (value.contains(delimiter)) {
        errors.add(
          '"$key" -> "$value" contains the delimiter "$delimiter"; '
          'this will make decode ambiguous.',
        );
      }
    });
  }

  // 4. Domain coverage, if the caller specified one.
  if (requiredDomain != null) {
    for (final char in requiredDomain) {
      if (!map.containsKey(char)) {
        errors.add('Required character "$char" has no mapping.');
      }
    }
  }

  return MapValidationResult(errors, warnings);
}
