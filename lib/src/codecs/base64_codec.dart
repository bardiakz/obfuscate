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

import '../exceptions.dart';
import '../obfuscation_method.dart';

/// Standard Base64 encoding, wrapped as an [ObfuscationMethod]. Not
/// obfuscation in any meaningful security sense (no key, trivially
/// reversible by anyone) — provided for its original purpose of
/// producing safe-to-transmit ASCII text.
class Base64ObfuscationCodec implements ObfuscationMethod {
  const Base64ObfuscationCodec();

  @override
  String obfuscate(String input) => base64.encode(utf8.encode(input));

  @override
  String deobfuscate(String input) {
    try {
      return utf8.decode(base64.decode(input));
    } catch (e) {
      throw DecodingException('Invalid base64 or UTF-8 data: $e');
    }
  }
}
