import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Top-level destinations reachable from the floating bottom navigation bar.
enum MainTab { home, history, analytics, wallets }

/// Which panel of the Dompet screen is visible.
enum WalletPanel { wallets, reimburse }

/// Immutable navigation state shared by the shell and feature screens.
class NavigationState {
  const NavigationState({
    this.tab = MainTab.home,
    this.walletPanel = WalletPanel.wallets,
  });

  final MainTab tab;
  final WalletPanel walletPanel;

  NavigationState copyWith({MainTab? tab, WalletPanel? walletPanel}) {
    return NavigationState(
      tab: tab ?? this.tab,
      walletPanel: walletPanel ?? this.walletPanel,
    );
  }
}

class NavigationNotifier extends Notifier<NavigationState> {
  @override
  NavigationState build() => const NavigationState();

  void selectTab(MainTab tab) {
    if (state.tab == tab) return;
    state = state.copyWith(tab: tab);
  }

  void setWalletPanel(WalletPanel panel) {
    if (state.walletPanel == panel) return;
    state = state.copyWith(walletPanel: panel);
  }

  /// Jumps straight to Dompet → Reimburse (used by home banners/notifications).
  void openReimburse() {
    state = state.copyWith(
      tab: MainTab.wallets,
      walletPanel: WalletPanel.reimburse,
    );
  }
}

/// Shell navigation state (selected tab + wallet panel).
final navigationProvider =
    NotifierProvider<NavigationNotifier, NavigationState>(
      NavigationNotifier.new,
    );
