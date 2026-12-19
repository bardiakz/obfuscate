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

/// Generates [count] unique, pure-ASCII lowercase synthetic tokens for
/// [slotIndex], guaranteed disjoint across distinct slot indices.
List<String> buildEnglishFixtureWords(int slotIndex, {int count = 256}) {
  const letters = 'abcdefghijklmnopqrstuvwxyz';
  final prefix = letters[slotIndex % letters.length];
  return List<String>.generate(count, (i) {
    final c1 = letters[(i ~/ 26) % 26];
    final c2 = letters[i % 26];
    final c3 = letters[(i ~/ 676) % 26];
    return 's$prefix$c3$c1$c2';
  });
}

/// Generates [count] unique, pure-Persian synthetic tokens (no ZWNJ, no
/// combining marks, no Arabic ي/ى/ك) for [slotIndex], guaranteed disjoint
/// across distinct slot indices.
List<String> buildPersianFixtureWords(int slotIndex, {int count = 256}) {
  const prefixes = ['پ', 'ج', 'چ', 'خ', 'ژ', 'گ'];
  const alphabet = [
    'ا',
    'ب',
    'ت',
    'د',
    'ر',
    'ز',
    'س',
    'ش',
    'ف',
    'ق',
    'ک',
    'ل',
    'م',
    'ن',
    'و',
    'ه',
    'ی',
    'ص',
    'ط',
    'ع',
  ];
  final prefix = prefixes[slotIndex % prefixes.length];
  return List<String>.generate(count, (i) {
    final c1 = alphabet[(i ~/ alphabet.length) % alphabet.length];
    final c2 = alphabet[i % alphabet.length];
    return '$prefix$c1$c2';
  });
}
