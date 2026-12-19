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

/// A reversible text transformation.
///
/// Implementations should guarantee that, for a correctly-configured
/// instance, `deobfuscate(obfuscate(x)) == x` for all valid input `x`.
///
/// IMPORTANT: implementations must NEVER silently swallow decode
/// errors — throw an [ObfuscationException] instead of
/// returning the input unchanged or an empty string.
abstract class ObfuscationMethod {
  String obfuscate(String input);
  String deobfuscate(String input);
}

/// Kind of character map, used by [validateMap] to select which
/// checks apply.
enum MapKind {
  /// One character maps to exactly one character. No delimiter is
  /// needed since input length (in code points) always equals output
  /// length. See [SubstitutionCodec].
  substitution,

  /// One character maps to a token (a word or any multi-character
  /// string). Requires a delimiter and full domain coverage, since an
  /// unmapped raw character sitting next to word-tokens would be
  /// ambiguous on decode. See [TokenSubstitutionCodec].
  token,
}
