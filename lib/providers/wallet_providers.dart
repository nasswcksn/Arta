import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/wallet.dart';
import '../data/repositories/repositories.dart';
import 'database_providers.dart';

/// All wallets with their live balances, ordered for display.
final walletsProvider = AsyncNotifierProvider<WalletsNotifier, List<Wallet>>(
  WalletsNotifier.new,
);

class WalletsNotifier extends AsyncNotifier<List<Wallet>> {
  WalletRepository get _repo => ref.read(walletRepositoryProvider);

  @override
  Future<List<Wallet>> build() => _repo.getAll();

  /// Reloads wallets from SQLite, capturing any error in state.
  Future<void> reload() async {
    state = await AsyncValue.guard(_repo.getAll);
  }

  Future<Wallet> addWallet({
    required String name,
    required WalletGroup group,
    String? colorHex,
    String? iconKey,
    int? sortOrder,
  }) async {
    final wallet = await _repo.create(
      name: name,
      group: group,
      colorHex: colorHex,
      iconKey: iconKey,
      sortOrder: sortOrder,
    );
    await reload();
    return wallet;
  }

  Future<Wallet> updateWallet(Wallet wallet) async {
    final updated = await _repo.update(wallet);
    await reload();
    return updated;
  }

  Future<void> applyStartingBalances(Map<int, int> balances) async {
    await _repo.applyStartingBalances(balances);
    await reload();
  }

  Future<void> deleteWallet(int id) async {
    await _repo.delete(id);
    await reload();
  }
}

/// Wallets grouped by [WalletGroup] (`cash` / `ewallet`) for the Dompet screen.
final walletsByGroupProvider =
    Provider<AsyncValue<Map<WalletGroup, List<Wallet>>>>((ref) {
      return ref.watch(walletsProvider).whenData((wallets) {
        final grouped = <WalletGroup, List<Wallet>>{
          for (final group in WalletGroup.values)
            if (group != WalletGroup.bank ||
                wallets.any((wallet) => wallet.group == group))
              group: <Wallet>[],
        };
        for (final wallet in wallets) {
          grouped[wallet.group]?.add(wallet);
        }
        return grouped;
      });
    });

/// Sum of all wallet balances (integer Rupiah).
final totalBalanceProvider = Provider<AsyncValue<int>>((ref) {
  return ref
      .watch(walletsProvider)
      .whenData(
        (wallets) =>
            wallets.fold<int>(0, (sum, wallet) => sum + wallet.balance),
      );
});
