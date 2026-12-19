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

/// A reversible binary-to-text obfuscation transformation.
///
/// NOTE: Implementations provide obfuscation only — NOT confidentiality,
/// encryption, or integrity/MAC guarantees.
///
/// Implementations must guarantee that, for a correctly configured
/// instance, `deobfuscateBytes(obfuscateBytes(x))` equals `x` for all
/// valid byte sequences `x`, and must NEVER silently swallow decode
/// errors (throw an [ObfuscationException] subtype instead).
abstract interface class BinaryObfuscationMethod {
  /// Encodes arbitrary [input] bytes into an obfuscated text string.
  String obfuscateBytes(Uint8List input);

  /// Decodes an obfuscated text [input] back into its original bytes.
  ///
  /// Throws [DecodingException] on malformed, unknown, mispositioned,
  /// or truncated input.
  Uint8List deobfuscateBytes(String input);
}
