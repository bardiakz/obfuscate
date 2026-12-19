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
import 'dart:math';
import 'dart:typed_data';

import 'exceptions.dart';
import 'slot_pool_definition.dart';

/// Self-describing seed for [PositionalSlotCodec.fromSeed].
///
/// Wire format:
/// `obfslot:v<codecVersion>:<poolId>:r<poolRevision>:<22-char-unpadded-base64url>`
///
/// NOTE: This seed personalizes word-slot permutations for obfuscation
/// only — NOT encryption, confidentiality, or message integrity.
final class SlotSeed {
  static const int currentCodecVersion = 1;
  static const String wirePrefix = 'obfslot';

  static final RegExp _poolIdPattern = RegExp(r'^[a-z0-9_-]{1,8}$');
  static final RegExp _versionPattern = RegExp(r'^v[1-9][0-9]*$');
  static final RegExp _revisionPattern = RegExp(r'^r[1-9][0-9]*$');
  static final RegExp _base64Url22Pattern = RegExp(r'^[A-Za-z0-9_-]{22}$');

  final int codecVersion;
  final String poolId;
  final int poolRevision;
  final Uint8List _seedBytes;

  /// Creates a validated [SlotSeed], defensively copying [seedBytes].
  ///
  /// Throws [ObfuscationException] if any field is invalid (matching
  /// `XorCodec`'s constructor convention).
  SlotSeed({
    required this.codecVersion,
    required this.poolId,
    required this.poolRevision,
    required Uint8List seedBytes,
  }) : _seedBytes = Uint8List.fromList(seedBytes) {
    if (codecVersion < 1) {
      throw ObfuscationException(
        'SlotSeed codecVersion must be >= 1, got $codecVersion.',
      );
    }
    if (!_poolIdPattern.hasMatch(poolId)) {
      throw ObfuscationException(
        'SlotSeed poolId "$poolId" must match ^[a-z0-9_-]{1,8}\$.',
      );
    }
    if (poolRevision < 1) {
      throw ObfuscationException(
        'SlotSeed poolRevision must be >= 1, got $poolRevision.',
      );
    }
    if (_seedBytes.length != 16) {
      throw ObfuscationException(
        'SlotSeed seedBytes must be exactly 16 bytes, got ${_seedBytes.length}.',
      );
    }
  }

  /// Unmodifiable view over the 16-byte seed payload.
  Uint8List get seedBytes => _seedBytes.asUnmodifiableView();

  /// Generates a fresh 16-byte seed for [pool] at [revision] (defaulting
  /// to [SlotPoolDefinition.latestRevision]).
  factory SlotSeed.generate({
    required SlotPoolDefinition pool,
    int? revision,
    Random? secureRandom,
  }) {
    final targetRevision = revision ?? pool.latestRevision;
    if (!pool.revisionLengths.containsKey(targetRevision)) {
      throw ObfuscationException(
        'Pool "${pool.id}" does not define revision $targetRevision.',
      );
    }
    final rng = secureRandom ?? Random.secure();
    final bytes = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return SlotSeed(
      codecVersion: currentCodecVersion,
      poolId: pool.id,
      poolRevision: targetRevision,
      seedBytes: bytes,
    );
  }

  /// Encodes this seed in the canonical compact URL/QR-safe format.
  String encode() {
    final b64 = base64Url.encode(_seedBytes).replaceAll('=', '');
    return '$wirePrefix:v$codecVersion:$poolId:r$poolRevision:$b64';
  }

  /// Strictly parses a canonical [SlotSeed] string.
  ///
  /// Allows any `codecVersion >= 1` so callers can inspect future version
  /// numbers before passing to [PositionalSlotCodec.fromSeed].
  ///
  /// Throws [DecodingException] on whitespace, malformed segments,
  /// leading zeros, integer overflow, invalid base64url, wrong byte
  /// length, or non-canonical trailing pad bits.
  factory SlotSeed.parse(String encoded) {
    if (encoded.isEmpty || encoded != encoded.trim()) {
      throw DecodingException(
        'SlotSeed must be non-empty without leading or trailing whitespace.',
      );
    }

    final parts = encoded.split(':');
    if (parts.length != 5) {
      throw DecodingException(
        'SlotSeed must have exactly 5 ":"-separated parts, got '
        '${parts.length}.',
      );
    }

    if (parts[0] != wirePrefix) {
      throw DecodingException(
        'SlotSeed must start with prefix "$wirePrefix:", got "${parts[0]}".',
      );
    }

    final versionPart = parts[1];
    if (!_versionPattern.hasMatch(versionPart)) {
      throw DecodingException(
        'Invalid SlotSeed version "$versionPart" (expected v<posInt> without '
        'leading zeros).',
      );
    }
    final codecVersion = int.tryParse(versionPart.substring(1));
    if (codecVersion == null || codecVersion < 1) {
      throw DecodingException(
        'SlotSeed version "$versionPart" overflows int or is < 1.',
      );
    }

    final poolId = parts[2];
    if (!_poolIdPattern.hasMatch(poolId)) {
      throw DecodingException(
        'Invalid SlotSeed poolId "$poolId" (must match ^[a-z0-9_-]{1,8}\$).',
      );
    }

    final revisionPart = parts[3];
    if (!_revisionPattern.hasMatch(revisionPart)) {
      throw DecodingException(
        'Invalid SlotSeed revision "$revisionPart" (expected r<posInt> '
        'without leading zeros).',
      );
    }
    final poolRevision = int.tryParse(revisionPart.substring(1));
    if (poolRevision == null || poolRevision < 1) {
      throw DecodingException(
        'SlotSeed revision "$revisionPart" overflows int or is < 1.',
      );
    }

    final rawSeed = parts[4];
    if (!_base64Url22Pattern.hasMatch(rawSeed)) {
      throw DecodingException(
        'Invalid SlotSeed payload "$rawSeed": expected 22 unpadded base64url '
        'characters.',
      );
    }

    final Uint8List bytes;
    try {
      bytes = base64Url.decode(base64Url.normalize(rawSeed));
    } on FormatException catch (e) {
      throw DecodingException('Invalid SlotSeed base64url payload: $e');
    }

    if (bytes.length != 16) {
      throw DecodingException(
        'SlotSeed payload decoded to ${bytes.length} bytes (expected 16).',
      );
    }

    final canonical = base64Url.encode(bytes).replaceAll('=', '');
    if (canonical != rawSeed) {
      throw DecodingException(
        'Non-canonical SlotSeed base64url payload (non-zero trailing pad '
        'bits).',
      );
    }

    return SlotSeed(
      codecVersion: codecVersion,
      poolId: poolId,
      poolRevision: poolRevision,
      seedBytes: bytes,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! SlotSeed) return false;
    if (codecVersion != other.codecVersion ||
        poolId != other.poolId ||
        poolRevision != other.poolRevision ||
        _seedBytes.length != other._seedBytes.length) {
      return false;
    }
    for (var i = 0; i < _seedBytes.length; i++) {
      if (_seedBytes[i] != other._seedBytes[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    codecVersion,
    poolId,
    poolRevision,
    Object.hashAll(_seedBytes),
  );

  @override
  String toString() => encode();
}
