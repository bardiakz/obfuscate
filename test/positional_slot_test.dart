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

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:obfuscate/obfuscate.dart';
import 'package:obfuscate/src/internal/chacha20_prng.dart';
import 'package:test/test.dart';

import 'fixtures/slot_test_fixtures.dart';

Uint8List _hexToBytes(String hex) {
  final cleaned = hex.replaceAll(RegExp(r'\s+'), '');
  final out = Uint8List(cleaned.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(cleaned.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

Uint8List _patternBytes(int length) =>
    Uint8List.fromList(List<int>.generate(length, (i) => i & 0xFF));

void main() {
  group('ChaCha20Prng & sampleUniqueIndices', () {
    test('matches RFC 8439 Section 2.3.2 block vector byte-for-byte', () {
      final key = _hexToBytes(
        '000102030405060708090a0b0c0d0e0f'
        '101112131415161718191a1b1c1d1e1f',
      );
      final nonce = _hexToBytes('000000090000004a00000000');
      final expected = _hexToBytes(
        '10 f1 e7 e4 d1 3b 59 15 50 0f dd 1f a3 20 71 c4'
        'c7 d1 f4 c7 33 c0 68 03 04 22 aa 9a c3 d4 6c 4e'
        'd2 82 64 46 07 9f aa 09 14 c2 d7 05 d9 8b 02 a2'
        'b5 12 9c d1 de 16 4e b9 cb d0 83 e8 a2 50 3c 4e',
      );

      final actual = ChaCha20Prng.block(key, nonce, 1);
      expect(actual, equals(expected));
    });

    test('forSlot derivation is deterministic and independent per slot', () {
      final seed = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
      final prngA = ChaCha20Prng.forSlot(
        seed16: seed,
        poolId: 'en',
        slotIndex: 0,
      );
      final prngB = ChaCha20Prng.forSlot(
        seed16: seed,
        poolId: 'en',
        slotIndex: 0,
      );
      final prngSlot1 = ChaCha20Prng.forSlot(
        seed16: seed,
        poolId: 'en',
        slotIndex: 1,
      );
      final prngOtherPool = ChaCha20Prng.forSlot(
        seed16: seed,
        poolId: 'fa',
        slotIndex: 0,
      );

      final wordsA = [for (var i = 0; i < 8; i++) prngA.nextUint32()];
      final wordsB = [for (var i = 0; i < 8; i++) prngB.nextUint32()];
      final wordsSlot1 = [for (var i = 0; i < 8; i++) prngSlot1.nextUint32()];
      final wordsOtherPool = [
        for (var i = 0; i < 8; i++) prngOtherPool.nextUint32(),
      ];

      expect(wordsA, equals(wordsB));
      expect(wordsA, isNot(equals(wordsSlot1)));
      expect(wordsA, isNot(equals(wordsOtherPool)));
    });

    test('sampleUniqueIndices returns unique deterministic subset', () {
      final seed = Uint8List.fromList(List<int>.generate(16, (i) => i * 7));
      final s1 = sampleUniqueIndices(
        poolLength: 400,
        prng: ChaCha20Prng.forSlot(seed16: seed, poolId: 'en', slotIndex: 0),
      );
      final s2 = sampleUniqueIndices(
        poolLength: 400,
        prng: ChaCha20Prng.forSlot(seed16: seed, poolId: 'en', slotIndex: 0),
      );

      expect(s1.length, equals(256));
      expect(s1.toSet().length, equals(256));
      expect(s1, equals(s2));
      expect(s1.every((i) => i >= 0 && i < 400), isTrue);

      final full = sampleUniqueIndices(
        poolLength: 256,
        prng: ChaCha20Prng.forSlot(seed16: seed, poolId: 'en', slotIndex: 2),
      );
      expect(full.toSet().length, equals(256));
    });

    test(
      'matches pinned golden vectors for forSlot and sampleUniqueIndices',
      () {
        final seed = Uint8List.fromList(List<int>.generate(16, (i) => i));

        final prngEn0 = ChaCha20Prng.forSlot(
          seed16: seed,
          poolId: 'en',
          slotIndex: 0,
        );
        expect(
          [for (var i = 0; i < 8; i++) prngEn0.nextUint32()],
          equals(const [
            0x3AC62521,
            0xE908D9D1,
            0xFF17DBC5,
            0x889FF762,
            0xD6721807,
            0xBBF4284E,
            0xF9F23F23,
            0x45F09D88,
          ]),
        );

        final indicesEn0 = sampleUniqueIndices(
          poolLength: 400,
          prng: ChaCha20Prng.forSlot(seed16: seed, poolId: 'en', slotIndex: 0),
          count: 256,
        );
        expect(
          indicesEn0.sublist(0, 16),
          equals(const [
            161,
            53,
            369,
            228,
            111,
            199,
            383,
            273,
            120,
            249,
            74,
            133,
            116,
            245,
            49,
            248,
          ]),
        );
        expect(
          indicesEn0.sublist(240, 256),
          equals(const [
            212,
            364,
            347,
            220,
            137,
            217,
            89,
            380,
            356,
            324,
            237,
            2,
            58,
            18,
            128,
            77,
          ]),
        );

        final indicesFa3 = sampleUniqueIndices(
          poolLength: 400,
          prng: ChaCha20Prng.forSlot(seed16: seed, poolId: 'fa', slotIndex: 3),
          count: 256,
        );
        expect(
          indicesFa3.sublist(0, 16),
          equals(const [
            158,
            5,
            157,
            313,
            171,
            40,
            216,
            15,
            21,
            219,
            327,
            239,
            267,
            26,
            342,
            142,
          ]),
        );

        final indices256 = sampleUniqueIndices(
          poolLength: 256,
          prng: ChaCha20Prng.forSlot(seed16: seed, poolId: 'en', slotIndex: 2),
          count: 256,
        );
        expect(
          indices256.sublist(0, 16),
          equals(const [
            152,
            209,
            85,
            121,
            199,
            204,
            224,
            136,
            79,
            195,
            43,
            6,
            27,
            194,
            160,
            186,
          ]),
        );
      },
    );

    test('handles counter 0xFFFFFFFF and throws only on overflow', () {
      final key = Uint8List(32);
      final nonce = Uint8List(12);
      final prng = ChaCha20Prng.raw(
        key32: key,
        nonce12: nonce,
        initialCounter: 0xFFFFFFFF,
      );
      // All 16 words from block 0xFFFFFFFF must succeed.
      for (var i = 0; i < 16; i++) {
        expect(prng.nextUint32(), inInclusiveRange(0, 0xFFFFFFFF));
      }
      // Requesting word 17 requires block 0x100000000 -> StateError.
      expect(() => prng.nextUint32(), throwsA(isA<StateError>()));
    });

    test('validates bounds on forSlot, nextInt, and sampleUniqueIndices', () {
      final seed = Uint8List(16);
      expect(
        () => ChaCha20Prng.forSlot(seed16: seed, poolId: 'en', slotIndex: -1),
        throwsArgumentError,
      );
      expect(
        () => ChaCha20Prng.forSlot(
          seed16: seed,
          poolId: 'en',
          slotIndex: 0x100000000,
        ),
        throwsArgumentError,
      );
      expect(
        () => ChaCha20Prng.forSlot(
          seed16: seed,
          poolId: 'too-long!',
          slotIndex: 0,
        ),
        throwsArgumentError,
      );

      final prng = ChaCha20Prng.forSlot(
        seed16: seed,
        poolId: 'en',
        slotIndex: 0,
      );
      expect(prng.nextInt(1), equals(0));
      expect(prng.nextInt(0x100000000), inInclusiveRange(0, 0xFFFFFFFF));
      expect(() => prng.nextInt(0), throwsArgumentError);
      expect(() => prng.nextInt(0x100000001), throwsArgumentError);
      expect(
        () => sampleUniqueIndices(poolLength: 10, prng: prng, count: 11),
        throwsArgumentError,
      );
      expect(
        () => sampleUniqueIndices(poolLength: 10, prng: prng, count: -1),
        throwsArgumentError,
      );
    });
  });

  group('PositionalSlotCodec round-trip', () {
    const lengths = [0, 1, 2, 3, 4, 5, 7, 8, 31, 32, 33, 64, 256, 512];

    test('1-slot flat compaction "{0}"', () {
      final codec = PositionalSlotCodec(
        slots: [buildEnglishFixtureWords(0)],
        template: SlotTemplate.parse('{0}'),
        normalization: SlotNormalization.english,
      );

      for (final len in lengths) {
        final input = _patternBytes(len);
        final encoded = codec.obfuscateBytes(input);
        final expectedWords = codec.estimateOutputWordCount(len);
        if (len == 0) {
          expect(encoded, isEmpty);
          expect(expectedWords, equals(0));
        } else {
          expect(encoded.split(' ').length, equals(expectedWords));
          expect(expectedWords, equals(len));
        }
        expect(codec.deobfuscateBytes(encoded), equals(input));
      }
      expect(() => codec.estimateOutputWordCount(-1), throwsArgumentError);
    });

    test('4-slot English SVO "The {0}, {1} {2} the {3}."', () {
      final codec = PositionalSlotCodec(
        slots: [for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s)],
        template: SlotTemplate.parse('The {0}, {1} {2} the {3}.'),
        normalization: SlotNormalization.english,
      );

      for (final len in lengths) {
        final input = _patternBytes(len);
        final encoded = codec.obfuscateBytes(input);
        final expectedWords = codec.estimateOutputWordCount(len);
        if (len == 0) {
          expect(encoded, isEmpty);
        } else {
          expect(encoded.split(' ').length, equals(expectedWords));
        }
        expect(codec.deobfuscateBytes(encoded), equals(input));
      }

      // Verify partial trailing clause stops before suffix punctuation.
      final oneByte = codec.obfuscateBytes(Uint8List.fromList([0]));
      expect(oneByte.endsWith(','), isFalse);
      final twoBytes = codec.obfuscateBytes(Uint8List.fromList([0, 1]));
      expect(twoBytes, contains(', '));
      expect(twoBytes.endsWith('.'), isFalse);
    });

    test('4-slot Persian SOV "{0} {1} {2} و {3} را آورد."', () {
      final codec = PositionalSlotCodec(
        slots: [for (var s = 0; s < 4; s++) buildPersianFixtureWords(s)],
        template: SlotTemplate.parse('{0} {1} {2} و {3} را آورد.'),
        normalization: SlotNormalization.persian,
      );

      for (final len in lengths) {
        final input = _patternBytes(len);
        final encoded = codec.obfuscateBytes(input);
        final expectedWords = codec.estimateOutputWordCount(len);
        if (len == 0) {
          expect(encoded, isEmpty);
        } else {
          expect(encoded.split(' ').length, equals(expectedWords));
        }
        expect(codec.deobfuscateBytes(encoded), equals(input));
      }
    });

    test(
      'single-space interior slice "{0}, ({1})" and capitalizeClauseStart',
      () {
        final codec = PositionalSlotCodec(
          slots: [buildEnglishFixtureWords(0), buildEnglishFixtureWords(1)],
          template: SlotTemplate.parse(
            '({0}),\t({1})',
            capitalizeClauseStart: true,
          ),
          normalization: SlotNormalization.english,
        );

        final encoded = codec.obfuscateBytes(Uint8List.fromList([0, 1]));
        final expectedFirst =
            '(${buildEnglishFixtureWords(0)[0][0].toUpperCase()}'
            '${buildEnglishFixtureWords(0)[0].substring(1)}),';
        expect(encoded.startsWith(expectedFirst), isTrue);
        expect(
          codec.deobfuscateBytes(encoded),
          equals(Uint8List.fromList([0, 1])),
        );
      },
    );
  });

  group('Copy-paste resilience & normalization', () {
    test('English mixed case, whitespace, bidi/ZWSP marks, and "؟"', () {
      final codec = PositionalSlotCodec(
        slots: [for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s)],
        template: SlotTemplate.parse('The {0}, {1} {2} the {3}.'),
        normalization: SlotNormalization.english,
      );

      final input = Uint8List.fromList([1, 2, 3, 4, 5]);
      final encoded = codec.obfuscateBytes(input);
      final mangled =
          '\u200E\u2066${encoded.toUpperCase().replaceAll(' ', '\n  \t')}\u200B\u200F\u061C\uFEFF؟';
      expect(codec.deobfuscateBytes(mangled), equals(input));
    });

    test('Persian ي/ى -> ی and ك -> ک without folding ة -> ه', () {
      const norm = SlotNormalization.persian;
      expect(norm.normalizeToken('كتاب'), equals('کتاب'));
      expect(norm.normalizeToken('ميلي'), equals('میلی'));
      expect(norm.normalizeToken('موس\u0649'), equals('موسی'));
      expect(norm.normalizeToken('مدرسة'), equals('مدرسة'));

      final slots = [for (var s = 0; s < 4; s++) buildPersianFixtureWords(s)];
      slots[0][0] = 'پک';
      slots[1][0] = 'جی';
      slots[2][2] = 'چی';
      final codec = PositionalSlotCodec(
        slots: slots,
        template: SlotTemplate.parse('{0} {1} {2} و {3} را آورد.'),
        normalization: norm,
      );

      final input = Uint8List.fromList([0, 0, 2, 3]);
      final encoded = codec.obfuscateBytes(input);
      final arabicVariant = encoded
          .replaceFirst('پک', 'پ\u0643')
          .replaceFirst('جی', 'ج\u064A')
          .replaceFirst('چی', 'چ\u0649');
      expect(codec.deobfuscateBytes(arabicVariant), equals(input));
    });

    test(
      'normalizeToken order strips invisible before boundary punctuation',
      () {
        expect(
          SlotNormalization.english.normalizeToken('\u200E.Hello!\u200F'),
          equals('hello'),
        );
      },
    );
  });

  group('Fail-loud decoding', () {
    late PositionalSlotCodec enCodec;
    late PositionalSlotCodec faCodec;

    setUp(() {
      enCodec = PositionalSlotCodec(
        slots: [for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s)],
        template: SlotTemplate.parse('The {0}, {1} {2} the {3}.'),
        normalization: SlotNormalization.english,
      );
      faCodec = PositionalSlotCodec(
        slots: [for (var s = 0; s < 4; s++) buildPersianFixtureWords(s)],
        template: SlotTemplate.parse('{0} {1} {2} و {3} را آورد.'),
        normalization: SlotNormalization.persian,
      );
    });

    test('rejects whitespace-only and invisible-only input', () {
      expect(
        () => enCodec.deobfuscateBytes('   \n\t  '),
        throwsA(isA<DecodingException>()),
      );
      expect(
        () => enCodec.deobfuscateBytes('\u200B\u200E\u200F\u2066'),
        throwsA(isA<DecodingException>()),
      );
    });

    test('rejects unknown word, wrong slot, missing/corrupt/dangling glue', () {
      final words = [
        buildEnglishFixtureWords(0)[0],
        buildEnglishFixtureWords(1)[0],
        buildEnglishFixtureWords(2)[0],
        buildEnglishFixtureWords(3)[0],
      ];

      expect(
        () => enCodec.deobfuscateBytes(
          'The unknown, ${words[1]} ${words[2]} the ${words[3]}.',
        ),
        throwsA(isA<DecodingException>()),
      );
      // Valid word placed in the wrong slot.
      expect(
        () => enCodec.deobfuscateBytes(
          'The ${words[1]}, ${words[0]} ${words[2]} the ${words[3]}.',
        ),
        throwsA(isA<DecodingException>()),
      );
      // Missing glue word.
      expect(
        () => enCodec.deobfuscateBytes(
          '${words[0]}, ${words[1]} ${words[2]} the ${words[3]}.',
        ),
        throwsA(isA<DecodingException>()),
      );
      // Corrupted glue word.
      expect(
        () => enCodec.deobfuscateBytes(
          'The ${words[0]}, ${words[1]} ${words[2]} a ${words[3]}.',
        ),
        throwsA(isA<DecodingException>()),
      );
      // Dangling leading glue.
      expect(
        () => enCodec.deobfuscateBytes('The'),
        throwsA(isA<DecodingException>()),
      );
      expect(
        () => enCodec.deobfuscateBytes(
          'The ${words[0]}, ${words[1]} ${words[2]} the',
        ),
        throwsA(isA<DecodingException>()),
      );
    });

    test(
      'rejects both partial and full truncation of trailing clause glue',
      () {
        final w = [
          buildPersianFixtureWords(0)[0],
          buildPersianFixtureWords(1)[0],
          buildPersianFixtureWords(2)[0],
          buildPersianFixtureWords(3)[0],
        ];
        // Partial trailing glue truncation (missing "آورد.").
        expect(
          () =>
              faCodec.deobfuscateBytes('${w[0]} ${w[1]} ${w[2]} و ${w[3]} را'),
          throwsA(isA<DecodingException>()),
        );
        // Full trailing glue truncation (missing "را آورد.").
        expect(
          () => faCodec.deobfuscateBytes('${w[0]} ${w[1]} ${w[2]} و ${w[3]}'),
          throwsA(isA<DecodingException>()),
        );
      },
    );
  });

  group('Validation & immutability', () {
    test('SlotTemplate.parse rejects malformed templates', () {
      for (final bad in [
        '',
        'no placeholders',
        '{1}',
        '{0} {2}',
        '{1} {0}',
        '{0} {0}',
        '{{0}}',
        '{}',
        '{bad}',
        '{0} }',
        '{0} {',
        '{0},{1}',
        '{0}{1}',
        'The{0}',
        '{0}end',
      ]) {
        expect(
          () => SlotTemplate.parse(bad),
          throwsA(isA<InvalidMapException>()),
          reason: 'Expected InvalidMapException for "$bad"',
        );
      }
    });

    test('rejects incompatible template and normalization flags', () {
      final slot = buildEnglishFixtureWords(0);
      expect(
        () => PositionalSlotCodec(
          slots: [slot],
          template: SlotTemplate.parse('{0}', capitalizeClauseStart: true),
          normalization: const SlotNormalization(lowercase: false),
        ),
        throwsA(isA<InvalidMapException>()),
      );
      expect(
        () => PositionalSlotCodec(
          slots: [slot],
          template: SlotTemplate.parse('({0})'),
          normalization: const SlotNormalization(
            stripBoundaryPunctuation: false,
          ),
        ),
        throwsA(isA<InvalidMapException>()),
      );
      // Glue normalizing to empty string.
      expect(
        () => PositionalSlotCodec(
          slots: [slot, buildEnglishFixtureWords(1)],
          template: SlotTemplate.parse('{0} , {1}'),
          normalization: SlotNormalization.english,
        ),
        throwsA(isA<InvalidMapException>()),
      );
    });

    test(
      'validates words, duplicates, aliases, hyphens/underscores, and warnings',
      () {
        final good = buildEnglishFixtureWords(0);
        final badPunc = List<String>.from(good)..[0] = 'foo,bar';
        final badApostrophe = List<String>.from(good)..[0] = "it's";
        final badWs = List<String>.from(good)..[0] = 'two words';
        final dup = List<String>.from(good)..[1] = good[0].toUpperCase();
        final hyphenOk = List<String>.from(good)
          ..[0] = 'co-op'
          ..[1] = 're_use';

        for (final slot in [badPunc, badApostrophe, badWs, dup]) {
          final r = validateSlotProfile(
            slots: [slot],
            template: SlotTemplate.parse('{0}'),
            normalization: SlotNormalization.english,
          );
          expect(r.isValid, isFalse);
        }

        // Hyphen and underscore are allowed inside words.
        final hyphenResult = validateSlotProfile(
          slots: [hyphenOk],
          template: SlotTemplate.parse('{0}'),
          normalization: SlotNormalization.english,
        );
        expect(hyphenResult.isValid, isTrue);

        // Cross-slot duplicate emits warning (not error).
        final crossDup = validateSlotProfile(
          slots: [good, List<String>.from(good)],
          template: SlotTemplate.parse('{0} {1}'),
          normalization: SlotNormalization.english,
        );
        expect(crossDup.isValid, isTrue);
        expect(crossDup.warnings, isNotEmpty);

        // Self-alias tolerated; cross-index collision rejected.
        final selfAlias = validateSlotProfile(
          slots: [good],
          template: SlotTemplate.parse('{0}'),
          normalization: SlotNormalization.english,
          deprecatedAliases: [
            {good[0].toUpperCase(): 0},
          ],
        );
        expect(selfAlias.isValid, isTrue);

        final badAlias = validateSlotProfile(
          slots: [good],
          template: SlotTemplate.parse('{0}'),
          normalization: SlotNormalization.english,
          deprecatedAliases: [
            {good[0]: 1},
          ],
        );
        expect(badAlias.isValid, isFalse);

        // ZWNJ warns; extra invisible chars error when stripping is on, warn when off.
        final zwnj = List<String>.from(good)..[0] = 'ab\u200Ccd';
        final zwnjResult = validateSlotProfile(
          slots: [zwnj],
          template: SlotTemplate.parse('{0}'),
          normalization: SlotNormalization.english,
        );
        expect(zwnjResult.isValid, isTrue);
        expect(zwnjResult.warnings, isNotEmpty);

        final extraInv = List<String>.from(good)..[0] = 'ab\u061Ccd';
        final invErr = validateSlotProfile(
          slots: [extraInv],
          template: SlotTemplate.parse('{0}'),
          normalization: const SlotNormalization(
            stripInvisibleFormatting: true,
          ),
        );
        expect(invErr.isValid, isFalse);

        final invWarn = validateSlotProfile(
          slots: [extraInv],
          template: SlotTemplate.parse('{0}'),
          normalization: const SlotNormalization(
            stripInvisibleFormatting: false,
          ),
        );
        expect(invWarn.isValid, isTrue);
        expect(invWarn.warnings, isNotEmpty);
      },
    );

    test(
      'validateSlotPool checks id, unconditional length, and revision monotonicity',
      () {
        final tmpl = SlotTemplate.parse('{0}');
        expect(
          validateSlotPool(
            id: 'BAD!',
            template: tmpl,
            normalization: SlotNormalization.english,
            pools: [buildEnglishFixtureWords(0)],
            revisionLengths: {
              1: [256],
            },
          ).isValid,
          isFalse,
        );
        expect(
          validateSlotPool(
            id: 'en',
            template: tmpl,
            normalization: SlotNormalization.english,
            pools: [buildEnglishFixtureWords(0, count: 255)],
            revisionLengths: {},
          ).isValid,
          isFalse,
        );
        expect(
          validateSlotPool(
            id: 'en',
            template: tmpl,
            normalization: SlotNormalization.english,
            pools: [buildEnglishFixtureWords(0, count: 300)],
            revisionLengths: {
              1: [280],
              2: [270],
            },
          ).isValid,
          isFalse,
        );
      },
    );

    test('deep immutability prevents post-construction mutation', () {
      final rawSlot = buildEnglishFixtureWords(0);
      final rawAlias = <String, int>{'retired': 0};
      final codec = PositionalSlotCodec(
        slots: [rawSlot],
        template: SlotTemplate.parse('{0}'),
        normalization: SlotNormalization.english,
        deprecatedAliases: [rawAlias],
      );

      final original = rawSlot[0];
      rawSlot[0] = 'tampered';
      rawAlias['extra'] = 1;

      expect(codec.slots[0][0], equals(original));
      expect(codec.obfuscateBytes(Uint8List.fromList([0])), equals(original));
      expect(
        () => codec.deobfuscateBytes('extra'),
        throwsA(isA<DecodingException>()),
      );
      expect(() => codec.slots[0][0] = 'x', throwsUnsupportedError);
    });
  });

  group('SlotSeed & pool evolution', () {
    test('SlotSeed constructor, parse, canonical base64url, and equality', () {
      final rawBytes = Uint8List.fromList(List<int>.generate(16, (i) => i));
      final seed = SlotSeed(
        codecVersion: 1,
        poolId: 'en-svo',
        poolRevision: 2,
        seedBytes: rawBytes,
      );
      // Mutate original buffer; seed must stay unchanged.
      rawBytes[0] = 0xFF;
      expect(seed.seedBytes[0], equals(0));
      expect(() => seed.seedBytes[0] = 9, throwsUnsupportedError);

      final encoded = seed.encode();
      expect(encoded.startsWith('obfslot:v1:en-svo:r2:'), isTrue);
      final parsed = SlotSeed.parse(encoded);
      expect(parsed, equals(seed));
      expect(parsed.hashCode, equals(seed.hashCode));

      // Value equality on normalization & template.
      expect(const SlotNormalization(), equals(SlotNormalization.english));
      expect(SlotTemplate.parse('{0}'), equals(SlotTemplate.parse('{0}')));

      // Invalid direct construction throws ObfuscationException.
      expect(
        () => SlotSeed(
          codecVersion: 0,
          poolId: 'en',
          poolRevision: 1,
          seedBytes: Uint8List(16),
        ),
        throwsA(isA<ObfuscationException>()),
      );
      expect(
        () => SlotSeed(
          codecVersion: 1,
          poolId: 'en',
          poolRevision: 1,
          seedBytes: Uint8List(15),
        ),
        throwsA(isA<ObfuscationException>()),
      );

      // Non-canonical trailing pad bit rejected.
      final zeroBytes = Uint8List(16);
      final zeroB64 = base64Url.encode(zeroBytes).replaceAll('=', '');
      final nonCanonical = '${zeroB64.substring(0, 21)}B';
      for (final bad in [
        ' $encoded',
        '$encoded ',
        'qslot:v1:en-svo:r2:$zeroB64',
        'obfslot:v01:en-svo:r2:$zeroB64',
        'obfslot:v1:en-svo:r02:$zeroB64',
        'obfslot:v99999999999999999999999:en:r1:$zeroB64',
        'obfslot:v1:en:r1:$nonCanonical',
        'obfslot:v1:en:r1:$zeroB64=',
      ]) {
        expect(
          () => SlotSeed.parse(bad),
          throwsA(isA<DecodingException>()),
          reason: 'Expected DecodingException for "$bad"',
        );
      }

      // Future codecVersion parses cleanly so callers can inspect it.
      final futureSeed = SlotSeed.parse('obfslot:v2:en:r1:$zeroB64');
      expect(futureSeed.codecVersion, equals(2));
    });

    test('append-only revisions, aliases, and fromSeed mismatch checks', () {
      final tmpl = SlotTemplate.parse('{0} {1}');
      final words0 = buildEnglishFixtureWords(0, count: 400);
      final words1 = buildEnglishFixtureWords(1, count: 400);

      final poolR1 = SlotPoolDefinition(
        id: 'en',
        template: tmpl,
        normalization: SlotNormalization.english,
        pools: [words0, words1],
        revisionLengths: {
          1: [300, 300],
        },
      );

      final seedR1 = SlotSeed.generate(pool: poolR1, secureRandom: Random(42));
      final codecR1Before = PositionalSlotCodec.fromSeed(
        seed: seedR1,
        pool: poolR1,
      );
      final sample = _patternBytes(16);
      final oldCipher = codecR1Before.obfuscateBytes(sample);

      // Append words and register r2.
      final poolR2 = SlotPoolDefinition(
        id: 'en',
        template: tmpl,
        normalization: SlotNormalization.english,
        pools: [words0, words1],
        revisionLengths: {
          1: [300, 300],
          2: [400, 400],
        },
      );
      final codecR1After = PositionalSlotCodec.fromSeed(
        seed: seedR1,
        pool: poolR2,
      );
      expect(codecR1After.slots, equals(codecR1Before.slots));
      expect(codecR1After.deobfuscateBytes(oldCipher), equals(sample));

      final seedR2 = SlotSeed(
        codecVersion: 1,
        poolId: 'en',
        poolRevision: 2,
        seedBytes: seedR1.seedBytes,
      );
      final codecR2 = PositionalSlotCodec.fromSeed(seed: seedR2, pool: poolR2);
      expect(codecR2.slots, isNot(equals(codecR1Before.slots)));

      // In-place replacement with alias: new encode emits replacement, old decodes.
      final replacedWord = codecR1Before.slots[0][5];
      final replacedIdx = words0.indexOf(replacedWord);
      final words0Aliased = List<String>.from(words0)
        ..[replacedIdx] = 'freshword';
      final poolAliased = SlotPoolDefinition(
        id: 'en',
        template: tmpl,
        normalization: SlotNormalization.english,
        pools: [words0Aliased, words1],
        revisionLengths: {
          1: [300, 300],
          2: [400, 400],
        },
        poolAliases: [
          {replacedWord: replacedIdx},
          const {},
        ],
      );
      final codecAliased = PositionalSlotCodec.fromSeed(
        seed: seedR1,
        pool: poolAliased,
      );
      final msgWithByte5 = Uint8List.fromList([5, 0]);
      final oldMsg = codecR1Before.obfuscateBytes(msgWithByte5);
      final newMsg = codecAliased.obfuscateBytes(msgWithByte5);
      expect(newMsg.startsWith('freshword '), isTrue);
      expect(codecAliased.deobfuscateBytes(oldMsg), equals(msgWithByte5));
      expect(codecAliased.deobfuscateBytes(newMsg), equals(msgWithByte5));

      // Future codecVersion, wrong poolId, and unknown revision fail loud.
      final v2Seed = SlotSeed(
        codecVersion: 2,
        poolId: 'en',
        poolRevision: 1,
        seedBytes: seedR1.seedBytes,
      );
      final wrongPoolSeed = SlotSeed(
        codecVersion: 1,
        poolId: 'fa',
        poolRevision: 1,
        seedBytes: seedR1.seedBytes,
      );
      final futureRevSeed = SlotSeed(
        codecVersion: 1,
        poolId: 'en',
        poolRevision: 99,
        seedBytes: seedR1.seedBytes,
      );
      expect(
        () => PositionalSlotCodec.fromSeed(seed: v2Seed, pool: poolR1),
        throwsA(isA<ObfuscationException>()),
      );
      expect(
        () => PositionalSlotCodec.fromSeed(seed: wrongPoolSeed, pool: poolR1),
        throwsA(isA<ObfuscationException>()),
      );
      expect(
        () => PositionalSlotCodec.fromSeed(seed: futureRevSeed, pool: poolR1),
        throwsA(isA<ObfuscationException>()),
      );
    });
  });

  group('VersionedBinaryObfuscationMethod & NibbleBinaryAdapter', () {
    test(
      'strict dispatch across v1 nibble adapter and v2 positional slots',
      () {
        const hexWords = {
          '0': 'zero',
          '1': 'one',
          '2': 'two',
          '3': 'three',
          '4': 'four',
          '5': 'five',
          '6': 'six',
          '7': 'seven',
          '8': 'eight',
          '9': 'nine',
          'a': 'alpha',
          'b': 'beta',
          'c': 'gamma',
          'd': 'delta',
          'e': 'echo',
          'f': 'foxtrot',
        };
        final v1 = NibbleBinaryAdapter(
          NibbleCodec(TokenSubstitutionCodec(hexWords)),
        );
        final v2 = PositionalSlotCodec(
          slots: [buildEnglishFixtureWords(0)],
          template: SlotTemplate.parse('{0}'),
          normalization: SlotNormalization.english,
        );

        final methods = <String, BinaryObfuscationMethod>{'v1': v1, 'v2': v2};
        final versioned = VersionedBinaryObfuscationMethod(
          currentVersion: 'v2',
          methods: methods,
          legacyFallback: (input) => Uint8List.fromList(utf8.encode(input)),
        );

        // Mutating caller's map must not affect dispatcher.
        methods['v3'] = v2;
        expect(versioned.methods.containsKey('v3'), isFalse);

        final payload = Uint8List.fromList([0xDE, 0xAD, 0xBE, 0xEF]);
        final v1Encoded = v1.obfuscateBytes(payload);
        final v2Encoded = versioned.obfuscateBytes(payload);

        expect(versioned.deobfuscateBytes(v1Encoded, 'v1'), equals(payload));
        expect(versioned.deobfuscateBytes(v2Encoded, 'v2'), equals(payload));
        expect(
          () => versioned.deobfuscateBytes(v2Encoded, 'v99'),
          throwsArgumentError,
        );
        expect(
          () => versioned.deobfuscateBytes(v2Encoded, 'v3'),
          throwsArgumentError,
        );
        expect(
          versioned.deobfuscateLegacyBytes('ok'),
          equals(Uint8List.fromList(utf8.encode('ok'))),
        );

        // Runtime ArgumentError on missing currentVersion (not assert-only).
        expect(
          () => VersionedBinaryObfuscationMethod(
            currentVersion: 'missing',
            methods: {'v1': v1},
          ),
          throwsArgumentError,
        );

        final noLegacy = VersionedBinaryObfuscationMethod(
          currentVersion: 'v1',
          methods: {'v1': v1},
        );
        expect(() => noLegacy.deobfuscateLegacyBytes('x'), throwsStateError);
      },
    );
  });

  group('Rotating multi-template support', () {
    const multiLengths = [
      0,
      1,
      2,
      3,
      4,
      5,
      7,
      8,
      10,
      12,
      13,
      16,
      17,
      25,
      64,
      256,
    ];

    test(
      'English rotating templates with differing glue counts round-trip and match exact word counts',
      () {
        final t0 = SlotTemplate.parse('The {0}, {1} {2} the {3}.'); // 6 words
        final t1 = SlotTemplate.parse('A {0} {1} near {2} and {3}.'); // 7 words
        final t2 = SlotTemplate.parse('{0} {1} {2} {3}.'); // 4 words
        final codec = PositionalSlotCodec.multiTemplate(
          slots: [for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s)],
          templates: [t0, t1, t2],
          normalization: SlotNormalization.english,
        );

        expect(codec.template, equals(t0));
        expect(codec.templates, equals([t0, t1, t2]));

        for (final len in multiLengths) {
          final input = _patternBytes(len);
          final encoded = codec.obfuscateBytes(input);
          final expected = codec.estimateOutputWordCount(len);
          if (len == 0) {
            expect(encoded, isEmpty);
            expect(expected, equals(0));
          } else {
            expect(encoded.split(' ').length, equals(expected));
          }
          expect(codec.deobfuscateBytes(encoded), equals(input));
        }

        // Large byteLength uses O(templates.length + slotCount) math.
        // 1_000_000 bytes = 250_000 full clauses.
        // 250_000 = 83_333 * 3 + 1 -> 83_333 * (6 + 7 + 4) + 6 = 1_416_667.
        expect(codec.estimateOutputWordCount(1000000), equals(1416667));
      },
    );

    test(
      'Persian rotating templates with differing glue counts round-trip',
      () {
        final t0 = SlotTemplate.parse('{0} {1} {2} و {3} را آورد.'); // 7 words
        final t1 = SlotTemplate.parse('این {0} {1} {2} {3} است.'); // 6 words
        final t2 = SlotTemplate.parse('{0} {1} در {2} با {3} ماند.'); // 7 words
        final codec = PositionalSlotCodec.multiTemplate(
          slots: [for (var s = 0; s < 4; s++) buildPersianFixtureWords(s)],
          templates: [t0, t1, t2],
          normalization: SlotNormalization.persian,
        );

        for (final len in multiLengths) {
          final input = _patternBytes(len);
          final encoded = codec.obfuscateBytes(input);
          final expected = codec.estimateOutputWordCount(len);
          if (len == 0) {
            expect(encoded, isEmpty);
          } else {
            expect(encoded.split(' ').length, equals(expected));
          }
          expect(codec.deobfuscateBytes(encoded), equals(input));
        }
      },
    );

    test(
      'fails loud with clause index on swapped clauses, truncated trailing glue, and dangling glue',
      () {
        final t0 = SlotTemplate.parse('The {0}, {1} {2} the {3}.');
        final t1 = SlotTemplate.parse('{0} {1} {2} and {3} end.');
        final codec = PositionalSlotCodec.multiTemplate(
          slots: [for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s)],
          templates: [t0, t1],
          normalization: SlotNormalization.english,
        );

        final clause0 = codec.obfuscateBytes(Uint8List.fromList([0, 1, 2, 3]));
        final clause1Full = codec.obfuscateBytes(
          Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7]),
        );
        final clause1Only = clause1Full.substring(clause0.length + 1);

        // Swapped clause order (clause 1 before clause 0).
        expect(
          () => codec.deobfuscateBytes('$clause1Only $clause0'),
          throwsA(
            isA<DecodingException>().having(
              (e) => e.message,
              'message',
              contains('clause 0'),
            ),
          ),
        );

        // Truncated trailing glue on clause 1 ("end." removed).
        final truncatedTrailing = clause1Full.substring(
          0,
          clause1Full.length - ' end.'.length,
        );
        expect(
          () => codec.deobfuscateBytes(truncatedTrailing),
          throwsA(
            isA<DecodingException>().having(
              (e) => e.message,
              'message',
              contains('clause 1'),
            ),
          ),
        );

        // Dangling glue on template t > 0 ("and" with no slot 3 word).
        final w = [for (var s = 0; s < 4; s++) buildEnglishFixtureWords(s)[s]];
        expect(
          () => codec.deobfuscateBytes('$clause0 ${w[0]} ${w[1]} ${w[2]} and'),
          throwsA(
            isA<DecodingException>().having(
              (e) => e.message,
              'message',
              contains('clause 1'),
            ),
          ),
        );
      },
    );

    test(
      'validates empty templates, slotCount mismatch, per-template checks, duplicates, and immutability',
      () {
        final slots = [for (var s = 0; s < 2; s++) buildEnglishFixtureWords(s)];
        final t0 = SlotTemplate.parse('{0} {1}');
        final t1 = SlotTemplate.parse('And {0} {1}.');
        final t3Slot = SlotTemplate.parse('{0} {1} {2}');

        // Empty templates (must not throw StateError).
        final emptyProfile = validateSlotProfileTemplates(
          slots: slots,
          templates: const [],
        );
        expect(emptyProfile.isValid, isFalse);

        final emptyPool = validateSlotPoolTemplates(
          id: 'en',
          templates: const [],
          normalization: SlotNormalization.english,
          pools: slots,
          revisionLengths: {
            1: [256, 256],
          },
        );
        expect(emptyPool.isValid, isFalse);

        // Mismatched slotCount on template 1.
        final mismatch = validateSlotProfileTemplates(
          slots: slots,
          templates: [t0, t3Slot],
        );
        expect(mismatch.isValid, isFalse);
        expect(mismatch.errors.join('\n'), contains('Template 1'));

        // Template 1 fails capitalizeClauseStart + lowercase: false.
        final badCap = validateSlotProfileTemplates(
          slots: slots,
          templates: [
            t0,
            SlotTemplate.parse('{0} {1}', capitalizeClauseStart: true),
          ],
          normalization: const SlotNormalization(lowercase: false),
        );
        expect(badCap.isValid, isFalse);
        expect(badCap.errors.join('\n'), contains('Template 1'));

        // Template 1 fails attached punctuation + stripBoundaryPunctuation: false.
        final badPunc = validateSlotProfileTemplates(
          slots: slots,
          templates: [t0, t1],
          normalization: const SlotNormalization(
            stripBoundaryPunctuation: false,
          ),
        );
        expect(badPunc.isValid, isFalse);
        expect(badPunc.errors.join('\n'), contains('Template 1'));

        // Template 1 fails empty normalized glue.
        final badGlue = validateSlotProfileTemplates(
          slots: slots,
          templates: [t0, SlotTemplate.parse('{0} , {1}')],
          normalization: SlotNormalization.english,
        );
        expect(badGlue.isValid, isFalse);
        expect(badGlue.errors.join('\n'), contains('Template 1'));

        // Intentional duplicate templates allowed for weighting.
        final weighted = [t0, t1, t0];
        final codec = PositionalSlotCodec.multiTemplate(
          slots: slots,
          templates: weighted,
          normalization: SlotNormalization.english,
        );
        expect(codec.templates.length, equals(3));

        // Mutating caller's templates list has no effect.
        weighted.add(t1);
        expect(codec.templates.length, equals(3));
        expect(() => codec.templates.add(t1), throwsUnsupportedError);
      },
    );

    test(
      'fromSeed works with SlotPoolDefinition.multiTemplate, r1/r2 evolution, and aliases',
      () {
        final t0 = SlotTemplate.parse('The {0} {1}.');
        final t1 = SlotTemplate.parse('{0} and {1} end.');
        final words0 = buildEnglishFixtureWords(0, count: 400);
        final words1 = buildEnglishFixtureWords(1, count: 400);

        final rawTemplates = [t0, t1];
        final poolR1 = SlotPoolDefinition.multiTemplate(
          id: 'en',
          templates: rawTemplates,
          normalization: SlotNormalization.english,
          pools: [words0, words1],
          revisionLengths: {
            1: [300, 300],
          },
        );
        rawTemplates.clear();
        expect(poolR1.template, equals(t0));
        expect(poolR1.templates, equals([t0, t1]));
        expect(() => poolR1.templates.add(t0), throwsUnsupportedError);

        final seedR1 = SlotSeed.generate(
          pool: poolR1,
          secureRandom: Random(99),
        );
        final codecR1 = PositionalSlotCodec.fromSeed(
          seed: seedR1,
          pool: poolR1,
        );
        expect(codecR1.templates, equals([t0, t1]));

        final payload = _patternBytes(9);
        final encodedR1 = codecR1.obfuscateBytes(payload);
        expect(codecR1.deobfuscateBytes(encodedR1), equals(payload));

        // Replace a word used in byte 0 of slot 0 and add r2.
        final oldWord = codecR1.slots[0][0];
        final oldIdx = words0.indexOf(oldWord);
        final words0Aliased = List<String>.from(words0)..[oldIdx] = 'newword';
        final poolR2 = SlotPoolDefinition.multiTemplate(
          id: 'en',
          templates: [t0, t1],
          normalization: SlotNormalization.english,
          pools: [words0Aliased, words1],
          revisionLengths: {
            1: [300, 300],
            2: [400, 400],
          },
          poolAliases: [
            {oldWord: oldIdx},
            const {},
          ],
        );

        final codecR1Aliased = PositionalSlotCodec.fromSeed(
          seed: seedR1,
          pool: poolR2,
        );
        expect(codecR1Aliased.deobfuscateBytes(encodedR1), equals(payload));
        expect(codecR1Aliased.obfuscateBytes(payload), contains('newword'));

        final seedR2 = SlotSeed(
          codecVersion: 1,
          poolId: 'en',
          poolRevision: 2,
          seedBytes: seedR1.seedBytes,
        );
        final codecR2 = PositionalSlotCodec.fromSeed(
          seed: seedR2,
          pool: poolR2,
        );
        expect(codecR2.slots, isNot(equals(codecR1.slots)));
        expect(
          codecR2.deobfuscateBytes(codecR2.obfuscateBytes(payload)),
          equals(payload),
        );
      },
    );
  });
}
