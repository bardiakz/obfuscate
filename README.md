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

Compaction vs. `NibbleCodec` + `TokenSubstitutionCodec` (2.0 words/byte): `"{0}"` uses **1.0 word/byte**; per full 4-byte clause, `"The {0}, {1} {2} the {3}."` uses **1.5 words/byte** and `"{0} {1} {2} و {3} را آورد."` uses **1.75 words/byte** (partial trailing clauses can be slightly higher, e.g. 1 byte in the English template emits 2 words). This package stays pure-engine and ships no bundled wordlists; obfuscation provides no confidentiality or integrity/MAC guarantees.

Upgrading from an earlier version? The old `Obfuscate.obfuscateBase64()`-style static methods still work — deprecated, not removed, no code changes needed. See `CHANGELOG.md`.

## License

Licensed under the [Apache License, Version 2.0](LICENSE). Versions `1.0.1` and earlier were released under the MIT License.