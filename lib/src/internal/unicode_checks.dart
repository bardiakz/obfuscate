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

/// Heuristic, range-based check for Unicode combining marks (general
/// categories Mn/Mc/Me) and zero-width/directional characters.
///
/// This is NOT a full Unicode database lookup — it covers the ranges
/// most likely to show up in hand-authored maps (Arabic diacritics,
/// combining diacritical marks, zero-width joiners/spaces). For
/// exhaustive correctness across all of Unicode, consider the
/// `characters` or `unicode` pub packages.
bool looksLikeCombiningOrZeroWidth(String value) {
  for (final rune in value.runes) {
    if (isCombiningOrZeroWidth(rune)) return true;
  }
  return false;
}

/// Returns true if [rune] falls within the heuristic combining-mark or
/// zero-width/directional control ranges shared by validators.
bool isCombiningOrZeroWidth(int rune) {
  const ranges = [
    [0x0300, 0x036F], // Combining Diacritical Marks
    [0x0483, 0x0489], // Cyrillic combining marks
    [0x0591, 0x05BD], // Hebrew points
    [0x05BF, 0x05BF],
    [0x05C1, 0x05C2],
    [0x0610, 0x061A], // Arabic marks
    [0x064B, 0x065F], // Arabic tashkeel (diacritics)
    [0x0670, 0x0670], // Arabic letter superscript alef
    [0x06D6, 0x06DC], // Arabic small high marks
    [0x06DF, 0x06E4],
    [0x06E7, 0x06E8],
    [0x06EA, 0x06ED],
    [0x0711, 0x0711], // Syriac letter superscript alaph
    [0x0730, 0x074A], // Syriac diacritics
    [0x1AB0, 0x1AFF], // Combining Diacritical Marks Extended
    [0x1DC0, 0x1DFF], // Combining Diacritical Marks Supplement
    [0x20D0, 0x20FF], // Combining marks for symbols
    [0xFE20, 0xFE2F], // Combining half marks
    [0x200B, 0x200F], // zero-width space / ZWNJ / ZWJ / direction marks
    [0x202A, 0x202E], // directional formatting characters
    [0xFEFF, 0xFEFF], // BOM / zero-width no-break space
  ];
  for (final r in ranges) {
    if (rune >= r[0] && rune <= r[1]) return true;
  }
  return false;
}
