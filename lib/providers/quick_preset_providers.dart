import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/quick_preset.dart';
import '../data/repositories/repositories.dart';
import 'database_providers.dart';

/// Editable quick-log presets (default: Parkir 2k, Bensin 20k, Sodaqoh 5k).
final quickPresetsProvider =
    AsyncNotifierProvider<QuickPresetsNotifier, List<QuickPreset>>(
      QuickPresetsNotifier.new,
    );

class QuickPresetsNotifier extends AsyncNotifier<List<QuickPreset>> {
  QuickPresetRepository get _repo => ref.read(quickPresetRepositoryProvider);

  @override
  Future<List<QuickPreset>> build() => _repo.getAll();

  Future<void> reload() async {
    state = await AsyncValue.guard(_repo.getAll);
  }

  Future<QuickPreset> addPreset({
    required String name,
    required int amount,
    required int walletId,
    int? categoryId,
    int? sortOrder,
  }) async {
    final preset = await _repo.create(
      name: name,
      amount: amount,
      walletId: walletId,
      categoryId: categoryId,
      sortOrder: sortOrder,
    );
    await reload();
    return preset;
  }

  Future<QuickPreset> updatePreset(QuickPreset preset) async {
    final updated = await _repo.update(preset);
    await reload();
    return updated;
  }

  /// Persists a new drag-and-drop order for quick-log presets.
  Future<void> reorderPresets(List<QuickPreset> ordered) async {
    final normalized = <QuickPreset>[
      for (var i = 0; i < ordered.length; i++)
        ordered[i].copyWith(sortOrder: i),
    ];
    await _repo.reorder(normalized);
    await reload();
  }

  Future<void> deletePreset(int id) async {
    await _repo.delete(id);
    await reload();
  }
}
