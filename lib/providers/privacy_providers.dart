import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/repositories.dart';
import 'database_providers.dart';

/// Whether Rupiah amounts should be masked as `Rp****` across the app.
///
/// The preference is persisted in SQLite so the last choice survives app
/// restarts. Defaults to visible for a fresh install.
final amountsHiddenProvider =
    AsyncNotifierProvider<AmountsHiddenNotifier, bool>(
      AmountsHiddenNotifier.new,
    );

class AmountsHiddenNotifier extends AsyncNotifier<bool> {
  SettingsRepository get _repo => ref.read(settingsRepositoryProvider);

  @override
  Future<bool> build() => _repo.isAmountsHidden();

  Future<void> setHidden(bool hidden) async {
    final previous = state.value ?? false;
    if (previous == hidden) return;
    state = AsyncData(hidden);
    try {
      await _repo.setAmountsHidden(hidden);
    } catch (_) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> toggle() => setHidden(!(state.value ?? false));
}
