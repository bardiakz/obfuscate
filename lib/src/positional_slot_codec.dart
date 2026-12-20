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

import 'dart:typed_data';

import 'binary_obfuscation_method.dart';
import 'exceptions.dart';
import 'internal/chacha20_prng.dart';
import 'slot_normalization.dart';
import 'slot_pool_definition.dart';
import 'slot_seed.dart';
import 'slot_template.dart';
import 'slot_validator.dart';

/// Binary-native, language-agnostic positional slot codec mapping 1 byte
/// (`0x00..0xFF`) to 1 word from the active slot's 256-word table.
///
/// The same engine supports both flat 1-slot compaction (`"{0}"`,
/// 1.0 word/byte) and N-slot grammatical templates (e.g. English SVO
/// `"The {0}, {1} {2} the {3}."`, 1.5 words/byte per full clause, or
/// Persian SOV `"{0} {1} {2} و {3} را آورد."`, 1.75 words/byte per full
/// clause).
///
/// NOTE: Provides obfuscation only — NOT encryption, confidentiality, or
/// integrity/MAC guarantees. Identical bytes at positions separated by
/// [SlotTemplate.slotCount] emit the same word.
final class PositionalSlotCodec implements BinaryObfuscationMethod {
  static final RegExp _whitespace = RegExp(r'\s+');

  final List<List<String>> slots;
  final List<SlotTemplate> templates;
  final SlotNormalization normalization;
  final List<String> warnings;
  final List<Map<String, int>> _reverseSlots;
  final List<List<List<String>>> _normalizedGlueByTemplate;
  final List<int> _fullClauseWordCounts;
  final int _cycleWordCount;

  /// Primary (first) template in [templates].
  SlotTemplate get template => templates.first;

  PositionalSlotCodec._({
    required this.slots,
    required this.templates,
    required this.normalization,
    required this.warnings,
    required List<Map<String, int>> reverseSlots,
    required List<List<List<String>>> normalizedGlueByTemplate,
    required List<int> fullClauseWordCounts,
    required int cycleWordCount,
  }) : _reverseSlots = reverseSlots,
       _normalizedGlueByTemplate = normalizedGlueByTemplate,
       _fullClauseWordCounts = fullClauseWordCounts,
       _cycleWordCount = cycleWordCount;

  /// Validates and builds a single-template [PositionalSlotCodec] from
  /// explicit 256-word slot tables.
  ///
  /// Throws [InvalidMapException] if [validateSlotProfile] reports errors.
  factory PositionalSlotCodec({
    required List<List<String>> slots,
    required SlotTemplate template,
    SlotNormalization normalization = const SlotNormalization(),
    List<Map<String, int>>? deprecatedAliases,
  }) => PositionalSlotCodec.multiTemplate(
    slots: slots,
    templates: [template],
    normalization: normalization,
    deprecatedAliases: deprecatedAliases,
  );

  /// Validates and builds a [PositionalSlotCodec] that rotates across
  /// [templates] clause by clause (`templates[clauseIndex % templates.length]`).
  ///
  /// Throws [InvalidMapException] if [validateSlotProfileTemplates] reports
  /// errors.
  factory PositionalSlotCodec.multiTemplate({
    required List<List<String>> slots,
    required List<SlotTemplate> templates,
    SlotNormalization normalization = const SlotNormalization(),
    List<Map<String, int>>? deprecatedAliases,
  }) {
    final result = validateSlotProfileTemplates(
      slots: slots,
      templates: templates,
      normalization: normalization,
      deprecatedAliases: deprecatedAliases,
    );
    if (!result.isValid) {
      throw InvalidMapException(
        'Cannot build PositionalSlotCodec:\n${result.errors.join('\n')}',
      );
    }

    final frozenTemplates = List<SlotTemplate>.unmodifiable(templates);
    final slotCount = frozenTemplates.first.slotCount;
    final frozenSlots = List<List<String>>.unmodifiable([
      for (final slot in slots) List<String>.unmodifiable(slot),
    ]);

    final reverseSlots = <Map<String, int>>[];
    for (var s = 0; s < frozenSlots.length; s++) {
      final reverse = <String, int>{};
      final slot = frozenSlots[s];
      for (var byte = 0; byte < slot.length; byte++) {
        reverse[normalization.normalizeToken(slot[byte])] = byte;
      }
      if (deprecatedAliases != null) {
        deprecatedAliases[s].forEach((aliasWord, byte) {
          final normalized = normalization.normalizeToken(aliasWord);
          // Validation already ensured no cross-index collision; self-aliases
          // safely keep the canonical mapping.
          reverse.putIfAbsent(normalized, () => byte);
        });
      }
      reverseSlots.add(Map<String, int>.unmodifiable(reverse));
    }

    final normalizedGlueByTemplate = List<List<List<String>>>.unmodifiable([
      for (final t in frozenTemplates)
        List<List<String>>.unmodifiable([
          for (final group in t.glueWords)
            List<String>.unmodifiable([
              for (final g in group) normalization.normalizeToken(g),
            ]),
        ]),
    ]);

    final fullClauseCounts = <int>[];
    var cycleWordCount = 0;
    for (final t in frozenTemplates) {
      var glueCount = 0;
      for (final group in t.glueWords) {
        glueCount += group.length;
      }
      final count = slotCount + glueCount;
      fullClauseCounts.add(count);
      cycleWordCount += count;
    }

    return PositionalSlotCodec._(
      slots: frozenSlots,
      templates: frozenTemplates,
      normalization: normalization,
      warnings: List<String>.unmodifiable(result.warnings),
      reverseSlots: List<Map<String, int>>.unmodifiable(reverseSlots),
      normalizedGlueByTemplate: normalizedGlueByTemplate,
      fullClauseWordCounts: List<int>.unmodifiable(fullClauseCounts),
      cycleWordCount: cycleWordCount,
    );
  }

  /// Deterministically derives a [PositionalSlotCodec] from [seed] and
  /// an append-only [pool] (supporting both single-template and
  /// multi-template pools).
  ///
  /// Throws [ObfuscationException] if `seed.codecVersion != 1`,
  /// `seed.poolId != pool.id`, or `seed.poolRevision` is not defined in
  /// `pool.revisionLengths`.
  factory PositionalSlotCodec.fromSeed({
    required SlotSeed seed,
    required SlotPoolDefinition pool,
  }) {
    if (seed.codecVersion != SlotSeed.currentCodecVersion) {
      throw ObfuscationException(
        'Unsupported SlotSeed codecVersion v${seed.codecVersion} '
        '(this library supports v${SlotSeed.currentCodecVersion}).',
      );
    }
    if (seed.poolId != pool.id) {
      throw ObfuscationException(
        'SlotSeed poolId "${seed.poolId}" does not match pool id "${pool.id}".',
      );
    }
    final sliceLengths = pool.revisionLengths[seed.poolRevision];
    if (sliceLengths == null) {
      throw ObfuscationException(
        'Pool "${pool.id}" does not define revision r${seed.poolRevision}. '
        'Known revisions: ${pool.revisionLengths.keys.toList()..sort()}.',
      );
    }

    final slots = <List<String>>[];
    final deprecatedAliases = <Map<String, int>>[];

    for (var s = 0; s < pool.template.slotCount; s++) {
      final sliceLength = sliceLengths[s];
      final prng = ChaCha20Prng.forSlot(
        seed16: seed.seedBytes,
        poolId: pool.id,
        slotIndex: s,
      );
      final indices = sampleUniqueIndices(
        poolLength: sliceLength,
        prng: prng,
        count: 256,
      );

      final slotWords = <String>[];
      final poolIndexToByte = <int, int>{};
      for (var byte = 0; byte < indices.length; byte++) {
        final poolIdx = indices[byte];
        slotWords.add(pool.pools[s][poolIdx]);
        poolIndexToByte[poolIdx] = byte;
      }
      slots.add(slotWords);

      final slotAliases = <String, int>{};
      pool.poolAliases[s].forEach((aliasWord, poolIdx) {
        final byte = poolIndexToByte[poolIdx];
        if (byte != null) {
          slotAliases[aliasWord] = byte;
        }
      });
      deprecatedAliases.add(slotAliases);
    }

    return PositionalSlotCodec.multiTemplate(
      slots: slots,
      templates: pool.templates,
      normalization: pool.normalization,
      deprecatedAliases: deprecatedAliases,
    );
  }

  /// Returns the exact number of whitespace-delimited words (glue words
  /// plus slot words, excluding attached punctuation) emitted for
  /// [byteLength] input bytes, in O(`templates.length + slotCount`) time.
  ///
  /// Throws [ArgumentError] if [byteLength] is negative.
  int estimateOutputWordCount(int byteLength) {
    if (byteLength < 0) {
      throw ArgumentError.value(
        byteLength,
        'byteLength',
        'byteLength must be non-negative.',
      );
    }
    if (byteLength == 0) return 0;

    final slotCount = templates.first.slotCount;
    final templateCount = templates.length;
    final fullClauses = byteLength ~/ slotCount;
    final remainder = byteLength % slotCount;
    final fullCycles = fullClauses ~/ templateCount;
    final extraFull = fullClauses % templateCount;

    var words = fullCycles * _cycleWordCount;
    for (var t = 0; t < extraFull; t++) {
      words += _fullClauseWordCounts[t];
    }
    if (remainder > 0) {
      final active = templates[fullClauses % templateCount];
      words += remainder;
      for (var s = 0; s < remainder; s++) {
        words += active.glueWords[s].length;
      }
    }
    return words;
  }

  @override
  String obfuscateBytes(Uint8List input) {
    if (input.isEmpty) return '';

    final slotCount = templates.first.slotCount;
    final templateCount = templates.length;
    final tokens = <String>[];

    for (var i = 0; i < input.length; i++) {
      final clauseIndex = i ~/ slotCount;
      final slotIdx = i % slotCount;
      final active = templates[clauseIndex % templateCount];
      final clauseStartTokenIdx = tokens.length;

      final leadingGlue = active.glueWords[slotIdx];
      tokens.addAll(leadingGlue);

      var word = slots[slotIdx][input[i]];
      if (active.capitalizeClauseStart && slotIdx == 0) {
        if (leadingGlue.isNotEmpty) {
          tokens[clauseStartTokenIdx] = _capitalizeFirstRune(
            tokens[clauseStartTokenIdx],
          );
        } else {
          word = _capitalizeFirstRune(word);
        }
      }

      final prefix = active.prefixPunctuation[slotIdx];
      final emitSuffix =
          (slotIdx < slotCount - 1 && i < input.length - 1) ||
          slotIdx == slotCount - 1;
      final suffix = emitSuffix ? active.suffixPunctuation[slotIdx] : '';

      tokens.add('$prefix$word$suffix');

      if (slotIdx == slotCount - 1) {
        tokens.addAll(active.glueWords[slotCount]);
      }
    }

    return tokens.join(' ');
  }

  @override
  Uint8List deobfuscateBytes(String input) {
    if (input.isEmpty) return Uint8List(0);

    final cleaned = normalization.stripInvisible(input).trim();
    if (cleaned.isEmpty) {
      throw DecodingException(
        'Input contains only whitespace or invisible formatting characters.',
      );
    }

    final tokens = cleaned.split(_whitespace);
    final slotCount = templates.first.slotCount;
    final templateCount = templates.length;
    final output = <int>[];
    var cursor = 0;
    var clauseIndex = 0;

    while (cursor < tokens.length) {
      final normalizedGlue =
          _normalizedGlueByTemplate[clauseIndex % templateCount];

      for (var slotIdx = 0; slotIdx < slotCount; slotIdx++) {
        if (slotIdx > 0 && cursor >= tokens.length) {
          return Uint8List.fromList(output);
        }

        for (final expectedGlue in normalizedGlue[slotIdx]) {
          if (cursor >= tokens.length) {
            throw DecodingException(
              'Unexpected end of input in clause $clauseIndex at token '
              '$cursor: expected glue token "$expectedGlue" before slot '
              '$slotIdx.',
            );
          }
          final rawGlue = tokens[cursor];
          final actualGlue = normalization.normalizeToken(rawGlue);
          if (actualGlue != expectedGlue) {
            throw DecodingException(
              'Expected glue token "$expectedGlue" before slot $slotIdx in '
              'clause $clauseIndex at token $cursor, got "$rawGlue" '
              '(normalized: "$actualGlue").',
            );
          }
          cursor++;
        }

        if (cursor >= tokens.length) {
          throw DecodingException(
            'Unexpected end of input in clause $clauseIndex at token $cursor: '
            'dangling glue before slot $slotIdx.',
          );
        }

        final rawWord = tokens[cursor];
        final normalizedWord = normalization.normalizeToken(rawWord);
        final byte = _reverseSlots[slotIdx][normalizedWord];
        if (byte == null) {
          throw DecodingException(
            'Unknown token "$rawWord" (normalized: "$normalizedWord") for '
            'slot $slotIdx in clause $clauseIndex at token $cursor.',
          );
        }
        output.add(byte);
        cursor++;
      }

      // Full clause completed: trailing clause glue is strictly required.
      for (final expectedGlue in normalizedGlue[slotCount]) {
        if (cursor >= tokens.length) {
          throw DecodingException(
            'Truncated trailing clause glue in clause $clauseIndex at token '
            '$cursor: expected "$expectedGlue".',
          );
        }
        final rawGlue = tokens[cursor];
        final actualGlue = normalization.normalizeToken(rawGlue);
        if (actualGlue != expectedGlue) {
          throw DecodingException(
            'Expected trailing glue token "$expectedGlue" in clause '
            '$clauseIndex at token $cursor, got "$rawGlue" '
            '(normalized: "$actualGlue").',
          );
        }
        cursor++;
      }

      clauseIndex++;
    }

    return Uint8List.fromList(output);
  }

  static String _capitalizeFirstRune(String value) {
    if (value.isEmpty) return value;
    final firstRune = value.runes.first;
    final firstLen = firstRune > 0xFFFF ? 2 : 1;
    final upper = String.fromCharCode(firstRune).toUpperCase();
    return upper + value.substring(firstLen);
  }
}
