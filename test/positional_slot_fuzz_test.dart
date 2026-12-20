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

import 'dart:math';
import 'dart:typed_data';

import 'package:obfuscate/obfuscate.dart';
import 'package:test/test.dart';

import 'fixtures/slot_test_fixtures.dart';

const List<String> _invisibleMarks = [
  '\u200B',
  '\u200E',
  '\u200F',
  '\u2066',
  '\u2069',
  '\uFEFF',
];

const List<String> _wsPool = [' ', '  ', '\t', '\n', ' \t '];

const List<String> _garbageRunes = [
  '🔐',
  '🔥',
  '✨',
  'ß',
  'é',
  '漢',
  '\u200C',
  '\u0301',
  '؟',
  '!',
  '§',
  '~',
  '`',
  '0',
  '9',
  'آ',
  'ئ',
];

Uint8List _randomBytes(Random rng, int length) {
  final out = Uint8List(length);
  for (var i = 0; i < length; i++) {
    out[i] = rng.nextInt(256);
  }
  return out;
}

SlotSeed _randomSeed(Random rng, String poolId, int revision) {
  return SlotSeed(
    codecVersion: 1,
    poolId: poolId,
    poolRevision: revision,
    seedBytes: _randomBytes(rng, 16),
  );
}

String _perturbText(
  Random rng,
  String text, {
  required bool isEnglish,
  required bool isPersian,
}) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    var ch = String.fromCharCode(rune);
    if (rng.nextInt(14) == 0) {
      out.write(_invisibleMarks[rng.nextInt(_invisibleMarks.length)]);
    }
    if (ch == ' ') {
      out.write(_wsPool[rng.nextInt(_wsPool.length)]);
      continue;
    }
    if (isEnglish) {
      ch = rng.nextBool() ? ch.toUpperCase() : ch.toLowerCase();
    } else if (isPersian) {
      if (ch == '\u06CC' && rng.nextInt(3) > 0) {
        ch = rng.nextBool() ? '\u064A' : '\u0649';
      } else if (ch == '\u06A9' && rng.nextBool()) {
        ch = '\u0643';
      }
    }
    out.write(ch);
  }
  if (rng.nextBool()) {
    return '${_wsPool[rng.nextInt(_wsPool.length)]}'
        '${_invisibleMarks[rng.nextInt(_invisibleMarks.length)]}'
        '${out.toString()}'
        '${_invisibleMarks[rng.nextInt(_invisibleMarks.length)]}'
        '${_wsPool[rng.nextInt(_wsPool.length)]}';
  }
  return out.toString();
}

String _randomGarbage(Random rng) {
  final len = 1 + rng.nextInt(24);
  final buf = StringBuffer();
  for (var i = 0; i < len; i++) {
    if (rng.nextInt(5) == 0) buf.write(' ');
    buf.write(_garbageRunes[rng.nextInt(_garbageRunes.length)]);
  }
  return buf.toString();
}

void main() {
  late SlotPoolDefinition enSinglePool;
  late SlotPoolDefinition faSinglePool;
  late SlotPoolDefinition enMultiPool;
  late SlotPoolDefinition faMultiPool;

  setUpAll(() {
    enSinglePool = SlotPoolDefinition(
      id: 'en1',
      template: SlotTemplate.parse('{0}'),
      normalization: SlotNormalization.english,
      pools: [buildEnglishFixtureWords(0, count: 360)],
      revisionLengths: {
        1: [300],
        2: [360],
      },
    );
    faSinglePool = SlotPoolDefinition(
      id: 'fa1',
      template: SlotTemplate.parse('{0}'),
      normalization: SlotNormalization.persian,
      pools: [buildPersianFixtureWords(0, count: 360)],
      revisionLengths: {
        1: [300],
        2: [360],
      },
    );
    enMultiPool = SlotPoolDefinition.multiTemplate(
      id: 'enm',
      templates: [
        SlotTemplate.parse(
          'The {0} {1} {2} the {3}.',
          capitalizeClauseStart: true,
        ),
        SlotTemplate.parse(
          'One {0} {1} a {2} near {3}.',
          capitalizeClauseStart: true,
        ),
        SlotTemplate.parse(
          'Each {0} {1} kept {2} beside {3}.',
          capitalizeClauseStart: true,
        ),
      ],
      normalization: SlotNormalization.english,
      pools: [
        for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s, count: 340),
      ],
      revisionLengths: {
        1: [280, 280, 280, 280],
        2: [340, 340, 340, 340],
      },
    );
    faMultiPool = SlotPoolDefinition.multiTemplate(
      id: 'fam',
      templates: [
        SlotTemplate.parse('{0} {1} و {2} را با {3} آورد.'),
        SlotTemplate.parse('امروز {0} {1} تا {2} کنار {3} دید.'),
      ],
      normalization: SlotNormalization.persian,
      pools: [
        for (var s = 0; s < 4; s++) buildPersianFixtureWords(s, count: 340),
      ],
      revisionLengths: {
        1: [280, 280, 280, 280],
        2: [340, 340, 340, 340],
      },
    );
  });

  group('PositionalSlotCodec deterministic fuzz tests', () {
    test(
      'round-trip & estimateOutputWordCount fuzzing (320 iterations, EN/FA, single/multi, r1/r2)',
      () {
        final rng = Random(0x4F424653);
        final pools = [enSinglePool, faSinglePool, enMultiPool, faMultiPool];

        for (var i = 0; i < 320; i++) {
          final pool = pools[i % pools.length];
          final revision = (i ~/ pools.length).isEven ? 1 : 2;
          final seed = _randomSeed(rng, pool.id, revision);
          final codec = PositionalSlotCodec.fromSeed(seed: seed, pool: pool);

          final len = i < 4 ? 0 : rng.nextInt(301);
          final bytes = _randomBytes(rng, len);
          final encoded = codec.obfuscateBytes(bytes);
          final expectedWords = codec.estimateOutputWordCount(bytes.length);

          final actualWords = encoded.isEmpty
              ? 0
              : encoded.trim().split(RegExp(r'\s+')).length;
          expect(
            actualWords,
            equals(expectedWords),
            reason:
                'Word count mismatch at i=$i pool=${pool.id} rev=$revision len=$len',
          );

          final decoded = codec.deobfuscateBytes(encoded);
          expect(
            decoded,
            equals(bytes),
            reason:
                'Round-trip mismatch at i=$i pool=${pool.id} rev=$revision len=$len',
          );
        }
      },
    );

    test(
      'copy-paste perturbation fuzzing (240 iterations: whitespace, bidi/ZWSP, casing, Arabic variants)',
      () {
        final rng = Random(0x4F424653 ^ 0x13572468);
        final entries = [
          (pool: enSinglePool, isEn: true, isFa: false),
          (pool: faSinglePool, isEn: false, isFa: true),
          (pool: enMultiPool, isEn: true, isFa: false),
          (pool: faMultiPool, isEn: false, isFa: true),
        ];

        for (var i = 0; i < 240; i++) {
          final entry = entries[i % entries.length];
          final revision = (i ~/ entries.length).isEven ? 1 : 2;
          final seed = _randomSeed(rng, entry.pool.id, revision);
          final codec = PositionalSlotCodec.fromSeed(
            seed: seed,
            pool: entry.pool,
          );

          final len = 1 + rng.nextInt(64);
          final bytes = _randomBytes(rng, len);
          final encoded = codec.obfuscateBytes(bytes);
          final perturbed = _perturbText(
            rng,
            encoded,
            isEnglish: entry.isEn,
            isPersian: entry.isFa,
          );

          final decoded = codec.deobfuscateBytes(perturbed);
          expect(
            decoded,
            equals(bytes),
            reason: 'Perturbation failed at i=$i pool=${entry.pool.id}',
          );
        }
      },
    );

    test(
      'adversarial fail-loud fuzzing (320 iterations: always throws DecodingException)',
      () {
        final rng = Random(0x4F424653 ^ 0x24681357);
        final multiPools = [enMultiPool, faMultiPool];
        final allPools = [enSinglePool, faSinglePool, enMultiPool, faMultiPool];

        for (var i = 0; i < 320; i++) {
          final mode = i % 5;
          switch (mode) {
            case 0:
              // Truncate 1..N tokens.
              final pool = allPools[rng.nextInt(allPools.length)];
              final codec = PositionalSlotCodec.fromSeed(
                seed: _randomSeed(rng, pool.id, 1 + rng.nextInt(2)),
                pool: pool,
              );
              final bytes = _randomBytes(rng, 8 + rng.nextInt(24));
              final tokens = codec.obfuscateBytes(bytes).split(RegExp(r'\s+'));
              final cut = 1 + rng.nextInt(tokens.length);
              final truncated = tokens
                  .sublist(0, tokens.length - cut)
                  .join(' ');
              if (truncated.isEmpty) {
                expect(codec.deobfuscateBytes(truncated), isEmpty);
              } else if (pool == enSinglePool || pool == faSinglePool) {
                // Single-slot truncation produces a shorter valid byte array.
                expect(
                  codec.deobfuscateBytes(truncated).length,
                  lessThan(bytes.length),
                );
              } else {
                // Multi-template truncation can either fail loudly (missing
                // glue / invalid word) or stop cleanly at an earlier slot
                // boundary on a partial final clause; never crash or return
                // RangeError/StateError.
                try {
                  final out = codec.deobfuscateBytes(truncated);
                  expect(out.length, lessThan(bytes.length));
                } on DecodingException {
                  // Expected fail-loud rejection.
                }
              }

            case 1:
              // Drop trailing glue on a complete multi-slot clause.
              final pool = multiPools[rng.nextInt(multiPools.length)];
              final codec = PositionalSlotCodec.fromSeed(
                seed: _randomSeed(rng, pool.id, 1 + rng.nextInt(2)),
                pool: pool,
              );
              final bytes = _randomBytes(rng, 4 * (1 + rng.nextInt(3)));
              final tokens = codec.obfuscateBytes(bytes).split(RegExp(r'\s+'));
              final dropped = tokens.sublist(0, tokens.length - 1).join(' ');
              expect(
                () => codec.deobfuscateBytes(dropped),
                throwsA(isA<DecodingException>()),
                reason: 'Expected DecodingException on dropped trailing glue',
              );

            case 2:
              // Swap clause 0 and clause 1 on distinct-glue multi-template codec.
              final pool = multiPools[rng.nextInt(multiPools.length)];
              final codec = PositionalSlotCodec.fromSeed(
                seed: _randomSeed(rng, pool.id, 1 + rng.nextInt(2)),
                pool: pool,
              );
              final clause0 = codec.obfuscateBytes(_randomBytes(rng, 4));
              final full8 = codec.obfuscateBytes(_randomBytes(rng, 8));
              final c0Tokens = clause0.split(RegExp(r'\s+')).length;
              final allTokens = full8.split(RegExp(r'\s+'));
              final first = allTokens.sublist(0, c0Tokens);
              final second = allTokens.sublist(c0Tokens);
              final swapped = [...second, ...first].join(' ');
              expect(
                () => codec.deobfuscateBytes(swapped),
                throwsA(isA<DecodingException>()),
                reason: 'Expected DecodingException on swapped clauses',
              );

            case 3:
              // Substitute an unknown token.
              final pool = allPools[rng.nextInt(allPools.length)];
              final codec = PositionalSlotCodec.fromSeed(
                seed: _randomSeed(rng, pool.id, 1 + rng.nextInt(2)),
                pool: pool,
              );
              final bytes = _randomBytes(rng, 4 + rng.nextInt(20));
              final tokens = codec.obfuscateBytes(bytes).split(RegExp(r'\s+'));
              final idx = rng.nextInt(tokens.length);
              tokens[idx] = 'zzunknownzz${rng.nextInt(999)}';
              expect(
                () => codec.deobfuscateBytes(tokens.join(' ')),
                throwsA(isA<DecodingException>()),
                reason: 'Expected DecodingException on unknown token',
              );

            case 4:
              // Pure garbage Unicode strings.
              final pool = allPools[rng.nextInt(allPools.length)];
              final codec = PositionalSlotCodec.fromSeed(
                seed: _randomSeed(rng, pool.id, 1),
                pool: pool,
              );
              expect(
                () => codec.deobfuscateBytes(_randomGarbage(rng)),
                throwsA(isA<DecodingException>()),
                reason: 'Expected DecodingException on garbage Unicode',
              );
          }
        }
      },
    );
  });
}
