import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../providers/providers.dart';
import '../onboarding/onboarding_screen.dart';
import '../shell/main_scaffold.dart';

/// Branded launch screen: forest gradient, mint aura, and the Arta logo.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const _SplashBackdrop(),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageX,
                  AppSpacing.sectionGap,
                  AppSpacing.pageX,
                  AppSpacing.sectionGap,
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 24),
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const _SplashLogo(),
                            const SizedBox(height: AppSpacing.cardPad),
                            Text(
                              'Arta',
                              style: AppTypography.displayLargeMobile.copyWith(
                                color: AppColors.pureWhite,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Catat cepat, arus kas rapi.',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodyMedium.copyWith(
                                color: const Color(0xCCFFFFFF),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const _SplashFooter(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplashBackdrop extends StatelessWidget {
  const _SplashBackdrop();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x33063F2A), Color(0x000B6E4A)],
              ),
            ),
          ),
          Align(
            alignment: Alignment.center,
            child: Container(
              width: 256,
              height: 256,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x40E4F2EC), Color(0x00E4F2EC)],
                  stops: [0, 0.7],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashLogo extends StatelessWidget {
  const _SplashLogo();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x47063F2A),
            blurRadius: 40,
            offset: Offset(0, 16),
            spreadRadius: -10,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SvgPicture.asset(
          'assets/logo/arta_logo.svg',
          width: 96,
          height: 96,
        ),
      ),
    );
  }
}

class _SplashFooter extends StatelessWidget {
  const _SplashFooter();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Memuat aplikasi Arta',
          child: Container(
            width: 96,
            height: 6,
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              color: Color(0x33FFFFFF),
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 0.66),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) {
                  return FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value,
                    child: child,
                  );
                },
                child: const DecoratedBox(
                  decoration: BoxDecoration(color: Color(0xFFA7F3D0)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text(
            'v1.0',
            style: AppTypography.labelSmall.copyWith(
              color: const Color(0x9EFFFFFF),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Decides whether to route to onboarding or straight to the main shell after
/// a brief splash, with a 350ms cross-fade.
class SplashGate extends ConsumerStatefulWidget {
  const SplashGate({super.key});

  @override
  ConsumerState<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends ConsumerState<SplashGate> {
  bool _showSplash = true;
  bool _showOnboarding = false;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    var onboardingComplete = false;
    try {
      onboardingComplete = await ref
          .read(settingsRepositoryProvider)
          .isOnboardingComplete();
    } catch (_) {
      onboardingComplete = false;
    }
    try {
      await ref.read(amountsHiddenProvider.future);
    } catch (_) {
      // Fall back to visible amounts when the preference cannot be read.
    }

    // Keep the splash visible long enough to read before the fade begins.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _showOnboarding = !onboardingComplete;
      _showSplash = false;
      _resolved = true;
    });
  }

  void _finishOnboarding() {
    if (!mounted) return;
    setState(() {
      _showOnboarding = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (_showSplash || !_resolved) {
      child = const SplashScreen(key: ValueKey('splash'));
    } else if (_showOnboarding) {
      child = OnboardingScreen(
        key: const ValueKey('onboarding'),
        onFinished: _finishOnboarding,
      );
    } else {
      child = const MainScaffold(key: ValueKey('main'));
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: child,
    );
  }
}
