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
import 'map_validator.dart';
import 'slot_normalization.dart';
import 'slot_template.dart';

final RegExp _whitespace = RegExp(r'\s');
final RegExp _slotPoolIdPattern = RegExp(r'^[a-z0-9_-]{1,8}$');

/// Validates a concrete 256-word-per-slot profile before constructing a
/// [PositionalSlotCodec]. Never throws; inspect [MapValidationResult.isValid].
MapValidationResult validateSlotProfile({
  required List<List<String>> slots,
  required SlotTemplate template,
  required SlotNormalization normalization,
  List<Map<String, int>>? deprecatedAliases,
}) => validateSlotProfileTemplates(
  slots: slots,
  templates: [template],
  normalization: normalization,
  deprecatedAliases: deprecatedAliases,
);

/// Validates a concrete 256-word-per-slot profile across one or more
/// rotating [templates] before constructing a
/// [PositionalSlotCodec.multiTemplate]. Never throws; inspect
/// [MapValidationResult.isValid].
MapValidationResult validateSlotProfileTemplates({
  required List<List<String>> slots,
  required List<SlotTemplate> templates,
  SlotNormalization normalization = const SlotNormalization(),
  List<Map<String, int>>? deprecatedAliases,
}) {
  final errors = <String>[];
  final warnings = <String>[];

  final expectedSlotCount = _validateTemplatesAndNormalization(
    templates,
    normalization,
    errors,
  );

  if (expectedSlotCount != null && slots.length != expectedSlotCount) {
    errors.add(
      'Slot count mismatch: templates expect $expectedSlotCount slot(s), '
      'got ${slots.length}.',
    );
  }

  final activeBySlot = <Map<String, int>>[];
  final wordToSlots = <String, Set<int>>{};

  for (var s = 0; s < slots.length; s++) {
    final slot = slots[s];
    if (slot.length != 256) {
      errors.add(
        'Slot $s must contain exactly 256 words (got ${slot.length}).',
      );
    }

    final seen = <String, int>{};
    for (var i = 0; i < slot.length; i++) {
      final word = slot[i];
      _validateWordToken(
        word: word,
        label: 'Slot $s index $i',
        normalization: normalization,
        errors: errors,
        warnings: warnings,
      );

      final normalized = normalization.normalizeToken(word);
      if (normalized.isEmpty) continue;

      final firstIdx = seen[normalized];
      if (firstIdx != null) {
        errors.add(
          'Slot $s duplicate normalized word "$normalized" at indices '
          '$firstIdx and $i.',
        );
      } else {
        seen[normalized] = i;
      }

      if (expectedSlotCount != null && s < expectedSlotCount) {
        wordToSlots.putIfAbsent(normalized, () => <int>{}).add(s);
      }
    }
    activeBySlot.add(seen);
  }

  _warnCrossSlotDuplicates(wordToSlots, warnings);

  if (deprecatedAliases != null) {
    _validateAliases(
      aliases: deprecatedAliases,
      expectedSlotCount: expectedSlotCount ?? slots.length,
      maxIndexForSlot: (s) => 255,
      activeBySlot: activeBySlot,
      normalization: normalization,
      labelPrefix: 'deprecatedAliases',
      errors: errors,
      warnings: warnings,
    );
  }

  return MapValidationResult(errors, warnings);
}

/// Validates raw append-only pool definition inputs before constructing a
/// [SlotPoolDefinition]. Never throws; inspect [MapValidationResult.isValid].
MapValidationResult validateSlotPool({
  required String id,
  required SlotTemplate template,
  required SlotNormalization normalization,
  required List<List<String>> pools,
  required Map<int, List<int>> revisionLengths,
  List<Map<String, int>>? poolAliases,
}) => validateSlotPoolTemplates(
  id: id,
  templates: [template],
  normalization: normalization,
  pools: pools,
  revisionLengths: revisionLengths,
  poolAliases: poolAliases,
);

/// Validates raw append-only pool definition inputs across one or more
/// rotating [templates] before constructing a
/// [SlotPoolDefinition.multiTemplate]. Never throws; inspect
/// [MapValidationResult.isValid].
MapValidationResult validateSlotPoolTemplates({
  required String id,
  required List<SlotTemplate> templates,
  required SlotNormalization normalization,
  required List<List<String>> pools,
  required Map<int, List<int>> revisionLengths,
  List<Map<String, int>>? poolAliases,
}) {
  final errors = <String>[];
  final warnings = <String>[];

  if (!_slotPoolIdPattern.hasMatch(id)) {
    errors.add('Invalid pool id "$id": must match ^[a-z0-9_-]{1,8}\$.');
  }

  final expectedSlotCount = _validateTemplatesAndNormalization(
    templates,
    normalization,
    errors,
  );

  if (expectedSlotCount != null && pools.length != expectedSlotCount) {
    errors.add(
      'Pool slot count mismatch: templates expect $expectedSlotCount '
      'slot(s), got ${pools.length}.',
    );
  }

  final activeBySlot = <Map<String, int>>[];
  final wordToSlots = <String, Set<int>>{};

  for (var s = 0; s < pools.length; s++) {
    final pool = pools[s];
    if (pool.length < 256) {
      errors.add(
        'Pool slot $s must contain at least 256 words (got ${pool.length}).',
      );
    }

    final seen = <String, int>{};
    for (var i = 0; i < pool.length; i++) {
      final word = pool[i];
      _validateWordToken(
        word: word,
        label: 'Pool slot $s index $i',
        normalization: normalization,
        errors: errors,
        warnings: warnings,
      );

      final normalized = normalization.normalizeToken(word);
      if (normalized.isEmpty) continue;

      final firstIdx = seen[normalized];
      if (firstIdx != null) {
        errors.add(
          'Pool slot $s duplicate normalized word "$normalized" at indices '
          '$firstIdx and $i.',
        );
      } else {
        seen[normalized] = i;
      }

      if (expectedSlotCount != null && s < expectedSlotCount) {
        wordToSlots.putIfAbsent(normalized, () => <int>{}).add(s);
      }
    }
    activeBySlot.add(seen);
  }

  _warnCrossSlotDuplicates(wordToSlots, warnings);

  if (revisionLengths.isEmpty) {
    errors.add('revisionLengths must contain at least one revision.');
  } else {
    final sortedRevisions = revisionLengths.keys.toList()..sort();
    List<int>? prevLengths;
    int? prevRevision;

    for (final rev in sortedRevisions) {
      if (rev < 1) {
        errors.add('Revision number must be >= 1 (got $rev).');
      }
      final lengths = revisionLengths[rev]!;
      if (expectedSlotCount != null && lengths.length != expectedSlotCount) {
        errors.add(
          'Revision $rev length list must have $expectedSlotCount '
          'entry/entries (got ${lengths.length}).',
        );
        continue;
      }

      for (var s = 0; s < lengths.length; s++) {
        final len = lengths[s];
        if (len < 256) {
          errors.add('Revision $rev slot $s length must be >= 256 (got $len).');
        }
        if (s < pools.length && len > pools[s].length) {
          errors.add(
            'Revision $rev slot $s length ($len) exceeds pool length '
            '(${pools[s].length}).',
          );
        }
        if (prevLengths != null &&
            s < prevLengths.length &&
            len < prevLengths[s]) {
          errors.add(
            'Revision $rev slot $s length ($len) decreases from revision '
            '$prevRevision (${prevLengths[s]}); pools must be append-only.',
          );
        }
      }

      prevLengths = lengths;
      prevRevision = rev;
    }
  }

  if (poolAliases != null) {
    _validateAliases(
      aliases: poolAliases,
      expectedSlotCount: expectedSlotCount ?? pools.length,
      maxIndexForSlot: (s) => s < pools.length ? pools[s].length - 1 : -1,
      activeBySlot: activeBySlot,
      normalization: normalization,
      labelPrefix: 'poolAliases',
      errors: errors,
      warnings: warnings,
    );
  }

  return MapValidationResult(errors, warnings);
}

int? _validateTemplatesAndNormalization(
  List<SlotTemplate> templates,
  SlotNormalization normalization,
  List<String> errors,
) {
  if (templates.isEmpty) {
    errors.add('templates must not be empty.');
    return null;
  }

  final expectedSlotCount = templates.first.slotCount;
  for (var t = 0; t < templates.length; t++) {
    final template = templates[t];
    if (template.slotCount != expectedSlotCount) {
      errors.add(
        'Template $t slotCount (${template.slotCount}) does not match '
        'template 0 slotCount ($expectedSlotCount).',
      );
    }

    if (template.capitalizeClauseStart && !normalization.lowercase) {
      errors.add(
        'Template $t uses capitalizeClauseStart: true, which requires '
        'normalization.lowercase: true to preserve round-trip decoding.',
      );
    }

    if (template.hasAttachedPunctuation &&
        !normalization.stripBoundaryPunctuation) {
      errors.add(
        'Template $t contains attached prefix/suffix punctuation, which '
        'requires normalization.stripBoundaryPunctuation: true to preserve '
        'round-trip decoding.',
      );
    }

    for (var k = 0; k < template.glueWords.length; k++) {
      for (final glue in template.glueWords[k]) {
        if (normalization.normalizeToken(glue).isEmpty) {
          errors.add(
            'Template $t glue token "$glue" at segment $k normalizes to an '
            'empty string under the configured SlotNormalization.',
          );
        }
      }
    }
  }

  return expectedSlotCount;
}

void _validateWordToken({
  required String word,
  required String label,
  required SlotNormalization normalization,
  required List<String> errors,
  required List<String> warnings,
}) {
  if (word.isEmpty) {
    errors.add('$label is empty.');
    return;
  }

  if (_whitespace.hasMatch(word)) {
    errors.add('$label ("$word") contains whitespace.');
  }

  if (SlotNormalization.containsBoundaryPunctuation(word)) {
    errors.add(
      '$label ("$word") contains boundary punctuation '
      '(${SlotNormalization.boundaryPunctuation}).',
    );
  }

  var hasInvisibleError = false;
  var hasWarning = false;
  for (final rune in word.runes) {
    final isInvisible = SlotNormalization.invisibleFormattingRunes.contains(
      rune,
    );
    final isExtraInvisible = SlotNormalization.extraInvisibleRunes.contains(
      rune,
    );
    if (isInvisible) {
      if (normalization.stripInvisibleFormatting) {
        hasInvisibleError = true;
      } else {
        hasWarning = true;
      }
    } else if (isExtraInvisible || isCombiningOrZeroWidth(rune)) {
      hasWarning = true;
    }
  }

  if (hasInvisibleError) {
    errors.add(
      '$label ("$word") contains invisible formatting characters stripped by '
      'normalization.',
    );
  }

  if (hasWarning) {
    warnings.add(
      '$label ("$word") contains combining, zero-width, ZWNJ, or bidi '
      'formatting characters that may render or copy-paste inconsistently.',
    );
  }

  if (normalization.normalizeToken(word).isEmpty) {
    errors.add('$label ("$word") normalizes to an empty string.');
  }
}

void _validateAliases({
  required List<Map<String, int>> aliases,
  required int expectedSlotCount,
  required int Function(int slotIndex) maxIndexForSlot,
  required List<Map<String, int>> activeBySlot,
  required SlotNormalization normalization,
  required String labelPrefix,
  required List<String> errors,
  required List<String> warnings,
}) {
  if (aliases.length != expectedSlotCount) {
    errors.add(
      '$labelPrefix length mismatch: expected $expectedSlotCount slot(s), '
      'got ${aliases.length}.',
    );
  }

  for (var s = 0; s < aliases.length; s++) {
    final maxIdx = maxIndexForSlot(s);
    final activeMap = s < activeBySlot.length
        ? activeBySlot[s]
        : const <String, int>{};
    final seenAliases = <String, int>{};

    aliases[s].forEach((aliasWord, targetIdx) {
      final label = '$labelPrefix[$s]["$aliasWord"]';
      if (targetIdx < 0 || targetIdx > maxIdx) {
        errors.add(
          '$label target index $targetIdx is out of range (0..$maxIdx).',
        );
      }

      _validateWordToken(
        word: aliasWord,
        label: label,
        normalization: normalization,
        errors: errors,
        warnings: warnings,
      );

      final normalized = normalization.normalizeToken(aliasWord);
      if (normalized.isEmpty) return;

      final activeIdx = activeMap[normalized];
      if (activeIdx != null && activeIdx != targetIdx) {
        errors.add(
          '$label normalizes to "$normalized", colliding with active word at '
          'index $activeIdx (target was $targetIdx).',
        );
      }

      final priorAliasIdx = seenAliases[normalized];
      if (priorAliasIdx != null && priorAliasIdx != targetIdx) {
        errors.add(
          '$label normalizes to "$normalized", colliding with another alias '
          'for index $priorAliasIdx (target was $targetIdx).',
        );
      } else {
        seenAliases[normalized] = targetIdx;
      }
    });
  }
}

void _warnCrossSlotDuplicates(
  Map<String, Set<int>> wordToSlots,
  List<String> warnings,
) {
  wordToSlots.forEach((word, slotSet) {
    if (slotSet.length > 1) {
      final sorted = slotSet.toList()..sort();
      warnings.add(
        'Normalized word "$word" appears in multiple slots '
        '(${sorted.join(', ')}); swapping it between those slots may not be '
        'detected during decode.',
      );
    }
  });
}
