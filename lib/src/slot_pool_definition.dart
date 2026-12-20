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

import 'exceptions.dart';
import 'slot_normalization.dart';
import 'slot_template.dart';
import 'slot_validator.dart';

/// Append-only word-pool definition with per-revision slice lengths and
/// optional retired-word aliases.
///
/// NOTE on [poolAliases]: replacing a word in-place and recording the old
/// word in [poolAliases] preserves *backward* decoding (updated apps can
/// still decode old messages), but *older* apps on the same revision
/// cannot decode the new replacement word until updated. Audit banned or
/// sensitive words out before shipping rather than keeping them in
/// [poolAliases].
final class SlotPoolDefinition {
  final String id;
  final List<SlotTemplate> templates;
  final SlotNormalization normalization;
  final List<List<String>> pools;
  final Map<int, List<int>> revisionLengths;
  final List<Map<String, int>> poolAliases;
  final List<String> warnings;

  /// Primary (first) template in [templates].
  SlotTemplate get template => templates.first;

  SlotPoolDefinition._({
    required this.id,
    required this.templates,
    required this.normalization,
    required this.pools,
    required this.revisionLengths,
    required this.poolAliases,
    required this.warnings,
  });

  /// Validates and constructs an immutable single-template
  /// [SlotPoolDefinition].
  ///
  /// Throws [InvalidMapException] if [validateSlotPool] reports errors.
  factory SlotPoolDefinition({
    required String id,
    required SlotTemplate template,
    required SlotNormalization normalization,
    required List<List<String>> pools,
    required Map<int, List<int>> revisionLengths,
    List<Map<String, int>>? poolAliases,
  }) => SlotPoolDefinition.multiTemplate(
    id: id,
    templates: [template],
    normalization: normalization,
    pools: pools,
    revisionLengths: revisionLengths,
    poolAliases: poolAliases,
  );

  /// Validates and constructs an immutable [SlotPoolDefinition] that rotates
  /// across [templates] clause by clause.
  ///
  /// Throws [InvalidMapException] if [validateSlotPoolTemplates] reports
  /// errors.
  factory SlotPoolDefinition.multiTemplate({
    required String id,
    required List<SlotTemplate> templates,
    required SlotNormalization normalization,
    required List<List<String>> pools,
    required Map<int, List<int>> revisionLengths,
    List<Map<String, int>>? poolAliases,
  }) {
    final result = validateSlotPoolTemplates(
      id: id,
      templates: templates,
      normalization: normalization,
      pools: pools,
      revisionLengths: revisionLengths,
      poolAliases: poolAliases,
    );
    if (!result.isValid) {
      throw InvalidMapException(
        'Cannot build SlotPoolDefinition:\n${result.errors.join('\n')}',
      );
    }

    final frozenTemplates = List<SlotTemplate>.unmodifiable(templates);
    final slotCount = frozenTemplates.first.slotCount;
    final frozenPools = List<List<String>>.unmodifiable([
      for (final pool in pools) List<String>.unmodifiable(pool),
    ]);
    final frozenRevisions = Map<int, List<int>>.unmodifiable({
      for (final entry in revisionLengths.entries)
        entry.key: List<int>.unmodifiable(entry.value),
    });
    final frozenAliases = List<Map<String, int>>.unmodifiable(
      poolAliases != null
          ? [for (final map in poolAliases) Map<String, int>.unmodifiable(map)]
          : [for (var i = 0; i < slotCount; i++) const <String, int>{}],
    );

    return SlotPoolDefinition._(
      id: id,
      templates: frozenTemplates,
      normalization: normalization,
      pools: frozenPools,
      revisionLengths: frozenRevisions,
      poolAliases: frozenAliases,
      warnings: List<String>.unmodifiable(result.warnings),
    );
  }

  /// Highest registered revision key in [revisionLengths].
  int get latestRevision {
    var latest = 0;
    for (final rev in revisionLengths.keys) {
      if (rev > latest) latest = rev;
    }
    return latest;
  }
}
