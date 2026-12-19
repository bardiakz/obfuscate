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
import 'dart:typed_data';

import 'binary_obfuscation_method.dart';
import 'exceptions.dart';
import 'nibble_codec.dart';

/// Adapts an existing [NibbleCodec] to [BinaryObfuscationMethod] so
/// legacy hex-nibble codecs can be registered under historical version
/// keys in [VersionedBinaryObfuscationMethod].
final class NibbleBinaryAdapter implements BinaryObfuscationMethod {
  final NibbleCodec inner;

  const NibbleBinaryAdapter(this.inner);

  @override
  String obfuscateBytes(Uint8List input) {
    final utf8Bytes = inner.obfuscate(input);
    try {
      return utf8.decode(utf8Bytes);
    } on FormatException catch (e) {
      throw ObfuscationException(
        'NibbleCodec produced invalid UTF-8 output: $e',
      );
    }
  }

  @override
  Uint8List deobfuscateBytes(String input) {
    return inner.deobfuscate(Uint8List.fromList(utf8.encode(input)));
  }
}
