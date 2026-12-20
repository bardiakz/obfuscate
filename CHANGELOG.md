## 1.3.0

**Added**
- Rotating multi-template support across `PositionalSlotCodec` and `SlotPoolDefinition`:
  - `SlotPoolDefinition.multiTemplate` and `PositionalSlotCodec.multiTemplate`, plus a `templates` getter (keeping single-template constructors and `template => templates.first` backward-compatible).
  - `PositionalSlotCodec.fromSeed` now uses `pool.templates` automatically, rotating clauses via `templates[clauseIndex % templates.length]`.
  - `validateSlotProfileTemplates()` and `validateSlotPoolTemplates()` (existing `validateSlotProfile()` / `validateSlotPool()` now delegate to them).
  - `estimateOutputWordCount()` now runs in O(`templates.length + slotCount`) time using precomputed clause/cycle counts.
  - `DecodingException` messages from `PositionalSlotCodec.deobfuscateBytes()` now include `clauseIndex`.

## 1.2.1
- Documentation: clarified in `README.md` that positional slot templates are custom (not fixed presets), added a template rules & ratio table, and documented partial trailing clause behavior.

## 1.2.0

**Added**
- `BinaryObfuscationMethod` interface, `NibbleBinaryAdapter`, and `VersionedBinaryObfuscationMethod` (strict runtime `ArgumentError` dispatch, `Map.unmodifiable`, no version guessing).
- `PositionalSlotCodec` — binary-native 1-byte-to-1-word positional slot codec supporting flat compaction (`"{0}"`, 1.0 word/byte) and N-slot grammatical clause templates (e.g. English SVO or Persian SOV), with strict fail-loud decoding and `estimateOutputWordCount()`.
- `SlotNormalization` (including `english` and `persian` presets), `SlotTemplate`, `SlotPoolDefinition` (append-only revisions and retired-word `poolAliases`), `SlotSeed` (`obfslot:v<ver>:<poolId>:r<rev>:<b64url>`), `validateSlotProfile()`, and `validateSlotPool()`.
- Platform-stable internal RFC 8439 ChaCha20 PRNG and partial Fisher-Yates sampler (not exported from `package:obfuscate/obfuscate.dart`), verified bit-identical across Dart VM, `dart2js`, and `dart2wasm`.

**Changed**
- Extracted shared Unicode combining/zero-width range checks into an internal helper reused by `map_validator.dart` and `slot_validator.dart` (no behavior change to `validateMap()`).

## 1.1.0
- Switched license from MIT to Apache License, Version 2.0. (Versions `1.0.1` and earlier remain MIT.)

## 1.0.1
- resolved Pub analyzer warning

## 1.0.0

Redesigned the codec architecture.Old data and old code both keep working:

**Added**
- `SubstitutionCodec` and `TokenSubstitutionCodec` — typed replacements for the old character-map obfuscation, split by whether a map goes char-to-char or char-to-word
- `NibbleCodec` — safely applies any codec to raw bytes, not just text.
- `validateMap()` — checks a map for duplicate values, empty entries, and risky characters (like combining marks) before you use it.
- `VersionedObfuscationMethod` — lets you decode both old- and new-format data through one call, based on an explicit version rather than guessing.
- Proper exceptions (`ObfuscationException` and subtypes) instead of silent failures.

**Fixed**
- XOR obfuscation could corrupt data when writing to UTF-8 (invalid surrogate sequences for some key/input combos). Now operates on bytes and outputs base64.
- Map-based obfuscation inserted a stray delimiter between every character and silently ate original whitespace on decode.
- `deobfuscateBase64` used to return the input unchanged on a bad decode instead of signaling failure.

**Deprecated**
- The old static `Obfuscate` class (`obfuscateBase64`, `obfuscateWithMap`, etc.) is deprecated but still works exactly as before — no code changes required.

**Compatibility**
- Data obfuscated with 0.0.1 still decodes correctly via `LegacyMapCodec` and the deprecated `Obfuscate` methods.
- New code should use the codec classes above instead.
- 
## 0.0.1

- Initial version.
