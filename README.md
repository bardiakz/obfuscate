# Obfuscate

Text obfuscation toolkit for Dart — CLI and library.

> Obfuscation, not encryption. Base64/ROT13/XOR/reverse/map ciphers give no real confidentiality — don't use this for anything that actually needs to stay secret.

## Features

- **CLI tool** for quick obfuscation from the command line
- **Dart library** to integrate into your own projects
- **Methods**: Base64, ROT13, XOR (byte-safe), string reversal, character-substitution maps, word-token maps
- **`validateMap()`** catches bad maps (collisions, empty values, risky characters) before you use them
- **`NibbleCodec`** applies any codec safely to raw bytes, not just text
- **`PositionalSlotCodec`** encodes raw bytes directly into words (1 byte → 1 word per 256-word slot) using flat or N-slot clause templates, with append-only `SlotPoolDefinition` pools, self-describing `obfslot:` `SlotSeed`s, `SlotNormalization` presets (`english`, `persian`), and `validateSlotProfile()` / `validateSlotPool()`
- **`BinaryObfuscationMethod`, `NibbleBinaryAdapter`, and `VersionedBinaryObfuscationMethod`** for explicit version-tagged binary obfuscation dispatch

## Install

```bash
dart pub global activate obfuscate
```

## Usage

```dart
import 'dart:typed_data';
import 'package:obfuscate/obfuscate.dart';

const codec = Base64ObfuscationCodec();
final encoded = codec.obfuscate('Hello, World!');
final decoded = codec.deobfuscate(encoded);

// character map
final substitution = SubstitutionCodec({'h': 'x', 'e': 'y'});

// word map
final tokens = TokenSubstitutionCodec({'h': 'house', 'e': 'energy'});

// binary positional slots (bring your own 256+ word pools per slot)
final pool = SlotPoolDefinition(
  id: 'en',
  template: SlotTemplate.parse('The {0}, {1} {2} the {3}.'),
  normalization: SlotNormalization.english,
  pools: [slot0Words, slot1Words, slot2Words, slot3Words], // length >= 256 each
  revisionLengths: {
    1: [slot0Words.length, slot1Words.length, slot2Words.length, slot3Words.length],
  },
);
final seed = SlotSeed.generate(pool: pool); // obfslot:v1:en:r1:...
final slotCodec = PositionalSlotCodec.fromSeed(seed: seed, pool: pool);
final phrase = slotCodec.obfuscateBytes(Uint8List.fromList([1, 2, 3, 4]));
final restored = slotCodec.deobfuscateBytes(phrase);
```

Compaction vs. `NibbleCodec` + `TokenSubstitutionCodec` (2.0 words/byte) depends on the template you define (see below). This package stays pure-engine and ships no bundled wordlists; obfuscation provides no confidentiality or integrity/MAC guarantees.

## Positional Slot Templates

Templates are **not** fixed or hardcoded — pass any pattern string to `SlotTemplate.parse(...)` with as many slots, filler words, or whatever language you want.

| Example template | Slots | Total words per full clause | Words per byte |
|---|---:|---:|---:|
| `"{0}"` | 1 | 1 | **1.0** |
| `"{0} and {1}"` | 2 | 3 | **1.5** |
| `"The {0}, {1} {2} the {3}."` | 4 | 6 | **1.5** |
| `"{0} {1} {2} و {3} را آورد."` | 4 | 7 | **1.75** |

Rules when writing a template:
- Placeholders must start at `{0}`, count up with no gaps (`{0}`, `{1}`, `{2}`, …), and each appear once.
- Put at least one space (or newline/tab) between slots — `"{0}, {1}"` works, `"{0},{1}"` is rejected.
- Only boundary punctuation (like `,`, `.`, `(`, `)`) may touch a slot directly — `"({0})"` works, `"The{0}"` is rejected.
- Supply one word list (`>= 256` unique words) per slot in your template.
- If the input byte count isn't a multiple of your slot count, the final clause stops right after the last byte's word (no unfinished ending filler words or trailing punctuation). This can make very short inputs slightly higher than the full-clause ratio (e.g. 1 byte with `"The {0}, {1} {2} the {3}."` outputs 2 words).

To avoid repeating the same sentence structure on long messages, rotate across multiple templates sharing the same slot count (clause `c` uses `templates[c % templates.length]`):

```dart
final pool = SlotPoolDefinition.multiTemplate(
  id: 'en',
  templates: [
    SlotTemplate.parse('The {0}, {1} {2} the {3}.'),
    SlotTemplate.parse('{0} {1} then {2} {3}.'),
  ],
  normalization: SlotNormalization.english,
  pools: [slot0Words, slot1Words, slot2Words, slot3Words],
  revisionLengths: {
    1: [slot0Words.length, slot1Words.length, slot2Words.length, slot3Words.length],
  },
);

final seed = SlotSeed.parse(SlotSeed.generate(pool: pool).encode());
final slotCodec = PositionalSlotCodec.fromSeed(seed: seed, pool: pool);

// Or wrap explicit 256-word slots directly with PositionalSlotCodec.multiTemplate(...)
// and dispatch across versions with VersionedBinaryObfuscationMethod.
```

Upgrading from an earlier version? The old `Obfuscate.obfuscateBase64()`-style static methods still work — deprecated, not removed, no code changes needed. See `CHANGELOG.md`.

## License

Licensed under the [Apache License, Version 2.0](LICENSE). Versions `1.0.1` and earlier were released under the MIT License.