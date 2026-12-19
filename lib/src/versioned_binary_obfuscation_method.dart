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

import 'binary_obfuscation_method.dart';

/// Dispatches binary obfuscation/deobfuscation across explicit version
/// identifiers, mirroring [VersionedObfuscationMethod] for
/// [BinaryObfuscationMethod] implementations.
///
/// Unlike [VersionedObfuscationMethod]'s assert-only check, missing
/// [currentVersion] is rejected at runtime with [ArgumentError] and
/// [methods] is defensively copied via [Map.unmodifiable].
///
/// NOTE: Provides version-tagged obfuscation dispatch only — NOT
/// encryption, confidentiality, or integrity/MAC guarantees.
final class VersionedBinaryObfuscationMethod {
  final String currentVersion;
  final Map<String, BinaryObfuscationMethod> methods;
  final Uint8List Function(String input)? legacyFallback;

  VersionedBinaryObfuscationMethod({
    required this.currentVersion,
    required Map<String, BinaryObfuscationMethod> methods,
    this.legacyFallback,
  }) : methods = Map.unmodifiable(methods) {
    if (!this.methods.containsKey(currentVersion)) {
      throw ArgumentError.value(
        currentVersion,
        'currentVersion',
        'methods must contain an entry for currentVersion. Known versions: '
            '${this.methods.keys.join(', ')}',
      );
    }
  }

  /// Always encodes with the codec registered for [currentVersion].
  String obfuscateBytes(Uint8List input) =>
      methods[currentVersion]!.obfuscateBytes(input);

  /// Decodes using the codec registered for [version].
  ///
  /// Throws [ArgumentError] if [version] is not registered — never
  /// attempts trial-and-error version guessing.
  Uint8List deobfuscateBytes(String input, String version) {
    final method = methods[version];
    if (method == null) {
      throw ArgumentError.value(
        version,
        'version',
        'No codec registered for this version. Known versions: '
            '${methods.keys.join(', ')}',
      );
    }
    return method.deobfuscateBytes(input);
  }

  /// Decodes data that predates versioning via [legacyFallback].
  ///
  /// Throws [StateError] if no [legacyFallback] was configured.
  Uint8List deobfuscateLegacyBytes(String input) {
    final fallback = legacyFallback;
    if (fallback == null) {
      throw StateError(
        'No legacyFallback was configured for this '
        'VersionedBinaryObfuscationMethod.',
      );
    }
    return fallback(input);
  }
}
