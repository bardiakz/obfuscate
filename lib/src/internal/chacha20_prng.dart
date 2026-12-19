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

/// Platform-stable deterministic PRNG backed by the RFC 8439 Section 2.3
/// ChaCha20 block function.
///
/// All arithmetic is strictly masked to unsigned 32-bit integers
/// (`& 0xFFFFFFFF`, `>>>`) and sampling avoids 64-bit multiplication so
/// native VM, `dart2js`, and Wasm targets produce bit-identical output.
///
/// NOTE: Used strictly for deterministic word-slot shuffling — NOT for
/// encryption, confidentiality, or message integrity.
final class ChaCha20Prng {
  static const int _mask32 = 0xFFFFFFFF;
  static const int _twoPow32 = 0x100000000;

  /// Fixed 16-byte domain separator appended to a 16-byte seed to derive
  /// the 32-byte ChaCha20 key in [ChaCha20Prng.forSlot].
  static const String _keyDomainSeparator = 'obf-slot-key-v01';

  static final RegExp _poolIdPattern = RegExp(r'^[a-z0-9_-]{1,8}$');

  static const List<int> _constants = [
    0x61707865, // "expa"
    0x3320646e, // "nd 3"
    0x79622d32, // "2-by"
    0x6b206574, // "te k"
  ];

  final Uint8List _key32;
  final Uint8List _nonce12;
  int _counter;
  ByteData _currentBlockData = ByteData(0);
  int _wordOffset = 16;

  /// Creates a PRNG directly from a 32-byte [key32], 12-byte [nonce12],
  /// and unsigned 32-bit [initialCounter].
  ChaCha20Prng.raw({
    required Uint8List key32,
    required Uint8List nonce12,
    int initialCounter = 0,
  }) : _key32 = Uint8List.fromList(key32),
       _nonce12 = Uint8List.fromList(nonce12),
       _counter = initialCounter {
    if (_key32.length != 32) {
      throw ArgumentError.value(
        _key32.length,
        'key32.length',
        'ChaCha20 key must be exactly 32 bytes.',
      );
    }
    if (_nonce12.length != 12) {
      throw ArgumentError.value(
        _nonce12.length,
        'nonce12.length',
        'ChaCha20 nonce must be exactly 12 bytes.',
      );
    }
    if (_counter < 0 || _counter > _mask32) {
      throw ArgumentError.value(
        _counter,
        'initialCounter',
        'ChaCha20 block counter must be between 0 and 0xFFFFFFFF.',
      );
    }
  }

  /// Creates a slot-scoped PRNG using the pinned `obfslot` derivation:
  /// - `key32`: `seed16[0..15]` followed by ASCII `"obf-slot-key-v01"`.
  /// - `nonce12`: UTF-8 bytes of [poolId] right-padded with zeros to 8 bytes,
  ///   followed by [slotIndex] as unsigned 32-bit little-endian.
  /// - Initial block counter: `0`.
  factory ChaCha20Prng.forSlot({
    required Uint8List seed16,
    required String poolId,
    required int slotIndex,
  }) {
    if (seed16.length != 16) {
      throw ArgumentError.value(
        seed16.length,
        'seed16.length',
        'Seed must be exactly 16 bytes.',
      );
    }
    if (!_poolIdPattern.hasMatch(poolId)) {
      throw ArgumentError.value(
        poolId,
        'poolId',
        'poolId must match ^[a-z0-9_-]{1,8}\$.',
      );
    }
    if (slotIndex < 0 || slotIndex > _mask32) {
      throw ArgumentError.value(
        slotIndex,
        'slotIndex',
        'slotIndex must be between 0 and 0xFFFFFFFF.',
      );
    }

    final key32 = Uint8List(32);
    key32.setRange(0, 16, seed16);
    final suffix = ascii.encode(_keyDomainSeparator);
    assert(suffix.length == 16);
    key32.setRange(16, 32, suffix);

    final nonce12 = Uint8List(12);
    final poolBytes = utf8.encode(poolId);
    nonce12.setRange(0, poolBytes.length, poolBytes);
    ByteData.sublistView(nonce12).setUint32(8, slotIndex, Endian.little);

    return ChaCha20Prng.raw(key32: key32, nonce12: nonce12, initialCounter: 0);
  }

  /// Computes a single 64-byte RFC 8439 Section 2.3 ChaCha20 block.
  static Uint8List block(Uint8List key32, Uint8List nonce12, int counter) {
    if (key32.length != 32) {
      throw ArgumentError.value(
        key32.length,
        'key32.length',
        'ChaCha20 key must be exactly 32 bytes.',
      );
    }
    if (nonce12.length != 12) {
      throw ArgumentError.value(
        nonce12.length,
        'nonce12.length',
        'ChaCha20 nonce must be exactly 12 bytes.',
      );
    }
    if (counter < 0 || counter > _mask32) {
      throw ArgumentError.value(
        counter,
        'counter',
        'ChaCha20 block counter must be between 0 and 0xFFFFFFFF.',
      );
    }

    final keyData = ByteData.sublistView(key32);
    final nonceData = ByteData.sublistView(nonce12);

    final initial = List<int>.filled(16, 0);
    initial[0] = _constants[0];
    initial[1] = _constants[1];
    initial[2] = _constants[2];
    initial[3] = _constants[3];
    for (var i = 0; i < 8; i++) {
      initial[4 + i] = keyData.getUint32(i * 4, Endian.little);
    }
    initial[12] = counter & _mask32;
    initial[13] = nonceData.getUint32(0, Endian.little);
    initial[14] = nonceData.getUint32(4, Endian.little);
    initial[15] = nonceData.getUint32(8, Endian.little);

    final working = List<int>.from(initial);
    for (var i = 0; i < 10; i++) {
      // Column rounds.
      _quarterRound(working, 0, 4, 8, 12);
      _quarterRound(working, 1, 5, 9, 13);
      _quarterRound(working, 2, 6, 10, 14);
      _quarterRound(working, 3, 7, 11, 15);
      // Diagonal rounds.
      _quarterRound(working, 0, 5, 10, 15);
      _quarterRound(working, 1, 6, 11, 12);
      _quarterRound(working, 2, 7, 8, 13);
      _quarterRound(working, 3, 4, 9, 14);
    }

    final out = Uint8List(64);
    final outData = ByteData.sublistView(out);
    for (var i = 0; i < 16; i++) {
      outData.setUint32(
        i * 4,
        (working[i] + initial[i]) & _mask32,
        Endian.little,
      );
    }
    return out;
  }

  static void _quarterRound(List<int> state, int a, int b, int c, int d) {
    state[a] = (state[a] + state[b]) & _mask32;
    state[d] = _rotl32(state[d] ^ state[a], 16);

    state[c] = (state[c] + state[d]) & _mask32;
    state[b] = _rotl32(state[b] ^ state[c], 12);

    state[a] = (state[a] + state[b]) & _mask32;
    state[d] = _rotl32(state[d] ^ state[a], 8);

    state[c] = (state[c] + state[d]) & _mask32;
    state[b] = _rotl32(state[b] ^ state[c], 7);
  }

  static int _rotl32(int value, int shift) {
    final v = value & _mask32;
    return ((v << shift) | (v >>> (32 - shift))) & _mask32;
  }

  /// Returns the next unsigned 32-bit integer from the keystream.
  ///
  /// Throws [StateError] if generating the next block would require a
  /// counter past `0xFFFFFFFF`.
  int nextUint32() {
    if (_wordOffset == 16) {
      if (_counter > _mask32) {
        throw StateError('ChaCha20 block counter overflowed past 0xFFFFFFFF.');
      }
      final nextBlock = block(_key32, _nonce12, _counter);
      _currentBlockData = ByteData.sublistView(nextBlock);
      _counter++;
      _wordOffset = 0;
    }
    final value = _currentBlockData.getUint32(_wordOffset * 4, Endian.little);
    _wordOffset++;
    return value;
  }

  /// Returns a uniformly distributed integer in `[0, max)` using modulo
  /// rejection sampling so all intermediate values fit safely in IEEE-754
  /// exact integers across VM, `dart2js`, and Wasm.
  int nextInt(int max) {
    if (max < 1 || max > _twoPow32) {
      throw ArgumentError.value(
        max,
        'max',
        'max must be between 1 and 0x100000000.',
      );
    }
    if (max == 1) return 0;
    if (max == _twoPow32) return nextUint32();

    final threshold = (_twoPow32 - max) % max;
    while (true) {
      final r = nextUint32();
      if (r >= threshold) return r % max;
    }
  }
}

/// Deterministically selects [count] unique indices from `[0, poolLength)`
/// in shuffled order using partial Fisher-Yates backed by [prng].
List<int> sampleUniqueIndices({
  required int poolLength,
  required ChaCha20Prng prng,
  int count = 256,
}) {
  if (poolLength < 0) {
    throw ArgumentError.value(
      poolLength,
      'poolLength',
      'poolLength must be non-negative.',
    );
  }
  if (count < 0 || count > poolLength) {
    throw ArgumentError.value(
      count,
      'count',
      'count must be between 0 and poolLength ($poolLength).',
    );
  }

  final indices = List<int>.generate(poolLength, (i) => i);
  for (var i = 0; i < count; i++) {
    final j = i + prng.nextInt(poolLength - i);
    final tmp = indices[i];
    indices[i] = indices[j];
    indices[j] = tmp;
  }
  return indices.sublist(0, count);
}
