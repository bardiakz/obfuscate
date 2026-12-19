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

import '../obfuscation_method.dart';

/// Reverses the order of a string's Unicode code points. Self-inverse.
///
/// Uses `.runes` rather than UTF-16 code units, so characters outside
/// the Basic Multilingual Plane (e.g. many emoji) survive intact
/// instead of being split into swapped surrogate halves. Combining
/// marks are still reversed as independent units from their base
/// character, which can look wrong for text that uses them — there is
/// no universally "correct" way to reverse a combining sequence, so
/// this is a known, documented limitation rather than a bug to fix
/// silently.
class ReverseCodec implements ObfuscationMethod {
  const ReverseCodec();

  @override
  String obfuscate(String input) =>
      String.fromCharCodes(input.runes.toList().reversed);

  @override
  String deobfuscate(String input) => obfuscate(input);
}
