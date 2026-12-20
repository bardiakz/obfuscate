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

/// A library for text and byte obfuscation (NOT encryption — no
/// confidentiality guarantees). Provides:
///
/// - [SubstitutionCodec]: 1 character -> 1 character maps.
/// - [TokenSubstitutionCodec]: 1 character -> 1 word/token maps.
/// - [NibbleCodec]: wraps either of the above so it can be safely
///   applied to arbitrary binary data.
/// - [Base64ObfuscationCodec], [Rot13Codec], [XorCodec], [ReverseCodec]:
///   simple standalone codecs.
/// - [validateMap]: checks a map for collisions, empty values, and
///   risky characters before you build a codec from it.
/// - [LegacyMapCodec]: frozen copy of the pre-refactor map codec, for
///   decoding data obfuscated by older versions only. Never use for
///   new code.
/// - `Obfuscate` (deprecated): static-method compatibility shim
///   reproducing the exact pre-0.1.0 API and behavior, so existing
///   call sites keep compiling unchanged. New code should not use it.
/// - [BinaryObfuscationMethod], [NibbleBinaryAdapter],
///   [VersionedBinaryObfuscationMethod], [PositionalSlotCodec],
///   [SlotTemplate], [SlotNormalization], [SlotPoolDefinition],
///   [SlotSeed], [validateSlotProfile], [validateSlotProfileTemplates],
///   [validateSlotPool], [validateSlotPoolTemplates]: binary-native
///   positional slot obfuscation (single- or rotating multi-template) and
///   explicit version dispatch.
///
/// NOTE: Everything in this package provides obfuscation only — NOT
/// confidentiality, encryption, or integrity/MAC guarantees.
///
/// Codecs throw [ObfuscationException] subtypes on invalid input rather
/// than silently returning wrong or empty data.
library;

export 'src/binary_obfuscation_method.dart';
export 'src/codecs/base64_codec.dart';
export 'src/codecs/reverse_codec.dart';
export 'src/codecs/rot13_codec.dart';
export 'src/codecs/xor_codec.dart';
export 'src/exceptions.dart';
export 'src/legacy/legacy_map_codec.dart';
export 'src/legacy/obfuscate_compat.dart';
export 'src/map_validator.dart';
export 'src/nibble_binary_adapter.dart';
export 'src/nibble_codec.dart';
export 'src/obfuscation_method.dart';
export 'src/positional_slot_codec.dart';
export 'src/slot_normalization.dart';
export 'src/slot_pool_definition.dart';
export 'src/slot_seed.dart';
export 'src/slot_template.dart';
export 'src/slot_validator.dart';
export 'src/substitution_codec.dart';
export 'src/token_substitution_codec.dart';
export 'src/versioned_binary_obfuscation_method.dart';
export 'src/versioned_obfuscation_method.dart';
