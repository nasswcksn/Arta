import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/theme.dart';
import '../../providers/providers.dart';
import '../analytics/analytics_screen.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../transactions/transaction_form_sheet.dart';
import '../wallets/wallets_screen.dart';

/// Root shell with four tabs and the centered emerald `+` action button,
/// wrapped by a floating glassmorphism navigation bar.
class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  Future<void> _openTransactionForm() {
    return showTransactionFormSheet(context);
  }

  Widget _screenFor(MainTab tab) {
    switch (tab) {
      case MainTab.home:
        return const HomeScreen();
      case MainTab.history:
        return const HistoryScreen();
      case MainTab.analytics:
        return const AnalyticsScreen();
      case MainTab.wallets:
        return const WalletsScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(navigationProvider.select((state) => state.tab));
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = AppMotion.reduced(context);

    return Scaffold(
      backgroundColor: AppColors.offWhiteSheet,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : AppMotion.standard,
              switchInCurve: AppMotion.easeOutSmooth,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  fit: StackFit.expand,
                  alignment: Alignment.topCenter,
                  children: [...previousChildren, ?currentChild],
                );
              },
              transitionBuilder: (child, animation) {
                return _TabTransition(animation: animation, child: child);
              },
              child: KeyedSubtree(
                key: ValueKey<MainTab>(tab),
                child: _screenFor(tab),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: bottomInset + 16,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _GlassNavBar(
                  selected: tab,
                  onSelect: (next) =>
                      ref.read(navigationProvider.notifier).selectTab(next),
                  onAdd: _openTransactionForm,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gentle cross-fade plus an 8px vertical slide between tabs.
class _TabTransition extends StatelessWidget {
  const _TabTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, inner) {
          return Transform.translate(
            offset: Offset(0, 8 * (1 - animation.value)),
            child: inner,
          );
        },
        child: child,
      ),
    );
  }
}

class _GlassNavBar extends StatelessWidget {
  const _GlassNavBar({
    required this.selected,
    required this.onSelect,
    required this.onAdd,
  });

  final MainTab selected;
  final ValueChanged<MainTab> onSelect;
  final VoidCallback onAdd;

  static const double _height = 60;
  static const double _radius = 32;

  int get _activeIndex => switch (selected) {
    MainTab.home => 0,
    MainTab.history => 1,
    MainTab.analytics => 3,
    MainTab.wallets => 4,
  };

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduced(context);
    final borderRadius = BorderRadius.circular(_radius);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return SizedBox(
          width: width,
          height: _height + 14,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    boxShadow: AppShadows.nav,
                  ),
                  child: ClipRRect(
                    borderRadius: borderRadius,
                    child: RepaintBoundary(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.76),
                            borderRadius: borderRadius,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.72),
                              width: 1,
                            ),
                          ),
                          child: LayoutBuilder(
                            builder: (context, inner) {
                              final slot = inner.maxWidth / 5;
                              return Stack(
                                children: [
                                  AnimatedPositioned(
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : AppMotion.standard,
                                    curve: AppMotion.easeOutSmooth,
                                    left: slot * _activeIndex,
                                    top: 0,
                                    bottom: 0,
                                    width: slot,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: AppColors.softMint,
                                        borderRadius: BorderRadius.circular(32),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _NavTabButton(
                                          label: 'Home',
                                          icon: Icons.home_rounded,
                                          active: selected == MainTab.home,
                                          onTap: () => onSelect(MainTab.home),
                                        ),
                                      ),
                                      Expanded(
                                        child: _NavTabButton(
                                          label: 'Riwayat',
                                          icon: Icons.receipt_long_rounded,
                                          active: selected == MainTab.history,
                                          onTap: () =>
                                              onSelect(MainTab.history),
                                        ),
                                      ),
                                      const Expanded(child: SizedBox.shrink()),
                                      Expanded(
                                        child: _NavTabButton(
                                          label: 'Analitik',
                                          icon: Icons.donut_small_rounded,
                                          active: selected == MainTab.analytics,
                                          onTap: () =>
                                              onSelect(MainTab.analytics),
                                        ),
                                      ),
                                      Expanded(
                                        child: _NavTabButton(
                                          label: 'Dompet',
                                          icon: Icons
                                              .account_balance_wallet_rounded,
                                          active: selected == MainTab.wallets,
                                          onTap: () =>
                                              onSelect(MainTab.wallets),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(child: _AddActionButton(onTap: onAdd)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? AppColors.deepHeading : AppColors.mutedText;
    final reduceMotion = AppMotion.reduced(context);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(32),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: active ? 1.06 : 1.0,
                duration: reduceMotion ? Duration.zero : AppMotion.fast,
                curve: AppMotion.easeOutSmooth,
                child: Icon(icon, size: 20, color: foreground),
              ),
              const SizedBox(height: 1),
              ExcludeSemantics(
                child: Text(
                  label,
                  style: AppTypography.labelSmall.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddActionButton extends StatefulWidget {
  const _AddActionButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_AddActionButton> createState() => _AddActionButtonState();
}

class _AddActionButtonState extends State<_AddActionButton> {
  bool _opening = false;

  Future<void> _handleTap() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await Future<void>.sync(widget.onTap);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduced(context);
    return Tooltip(
      message: 'Catat transaksi baru',
      child: Semantics(
        button: true,
        label: 'Catat transaksi baru',
        child: ArtaPressable(
          pressedScale: 0.92,
          haptic: ArtaHaptic.lightImpact,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x730E7C5B),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Material(
              color: AppColors.primary,
              shape: const CircleBorder(
                side: BorderSide(color: AppColors.pureWhite, width: 2),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _handleTap,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: AnimatedRotation(
                    turns: _opening && !reduceMotion ? 0.125 : 0,
                    duration: reduceMotion ? Duration.zero : AppMotion.fast,
                    curve: AppMotion.easeOutSmooth,
                    child: const Icon(
                      Icons.add_rounded,
                      size: 24,
                      color: AppColors.pureWhite,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
