import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/wallet.dart';
import '../../providers/providers.dart';
import '../migration/migration_screen.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/wallet_visual.dart';
import '../shared/widgets/sheet_chrome.dart';

/// First-run setup: lets the user enter starting balances for the seeded
/// wallets, or skip straight to a zero-balance ledger.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final Map<int, TextEditingController> _controllers = {};
  final List<TextEditingController> _allControllers = [];
  bool _saving = false;
  String? _error;

  TextEditingController _controllerFor(int walletId) {
    return _controllers.putIfAbsent(walletId, () {
      final controller = TextEditingController();
      _allControllers.add(controller);
      return controller;
    });
  }

  @override
  void dispose() {
    for (final controller in _allControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _finish({required bool skip}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (!skip) {
        final wallets = ref.read(walletsProvider).value ?? const <Wallet>[];
        final balances = <int, int>{};
        for (final wallet in wallets) {
          final id = wallet.id;
          if (id == null) continue;
          balances[id] = parseRupiah(_controllers[id]?.text ?? '');
        }
        await ref
            .read(walletsProvider.notifier)
            .applyStartingBalances(balances);
      }
      await ref.read(settingsRepositoryProvider).markOnboardingComplete();
      if (!mounted) return;
      widget.onFinished();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyErrorMessage(error);
      });
    }
  }

  Future<void> _openMigration() async {
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const MigrationScreen()));
    if (!mounted) return;
    ref.invalidate(walletsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(transactionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsProvider);
    final wallets = walletsAsync.value;

    return Scaffold(
      backgroundColor: AppColors.offWhiteSheet,
      body: Column(
        children: [
          const _OnboardingHeader(),
          Expanded(
            child: wallets == null
                ? Center(
                    child: walletsAsync.hasError
                        ? _LoadError(
                            message: friendlyErrorMessage(walletsAsync.error!),
                            onRetry: () => ref.invalidate(walletsProvider),
                          )
                        : const CircularProgressIndicator(),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageX,
                      AppSpacing.cardPad,
                      AppSpacing.pageX,
                      AppSpacing.sectionGap,
                    ),
                    children: [
                      for (final group in WalletGroup.values)
                        ..._groupSection(
                          group,
                          wallets.where((wallet) => wallet.group == group),
                        ),
                    ],
                  ),
          ),
          _Footer(
            saving: _saving,
            error: _error,
            onSave: () => _finish(skip: false),
            onSkip: () => _finish(skip: true),
            onImport: _saving ? null : _openMigration,
          ),
        ],
      ),
    );
  }

  List<Widget> _groupSection(WalletGroup group, Iterable<Wallet> wallets) {
    final items = wallets.toList(growable: false);
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.xs,
          bottom: AppSpacing.sm,
        ),
        child: Text(
          group.label.toUpperCase(),
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.mutedText,
            letterSpacing: 0.8,
          ),
        ),
      ),
      Container(
        decoration: const BoxDecoration(
          color: AppColors.pureWhite,
          borderRadius: AppRadii.cardRadius,
          boxShadow: AppShadows.ambient,
        ),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.only(left: 66),
                  child: Divider(height: 1, thickness: 1),
                ),
              _WalletBalanceRow(
                wallet: items[i],
                controller: _controllerFor(items[i].id!),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.sectionGap),
    ];
  }
}

class _OnboardingHeader extends StatelessWidget {
  const _OnboardingHeader();

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageX,
        topInset + AppSpacing.cardPad,
        AppSpacing.pageX,
        AppSpacing.sectionGap + 4,
      ),
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: AppRadii.headerBottomRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SvgPicture.asset(
                  'assets/logo/arta_logo.svg',
                  width: 36,
                  height: 36,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Arta',
                style: AppTypography.headlineSmall.copyWith(
                  color: AppColors.pureWhite,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Atur saldo awal',
            style: AppTypography.headlineLarge.copyWith(
              color: AppColors.pureWhite,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Masukkan saldo tiap dompet saat ini supaya catatanmu langsung '
            'akurat. Kamu bisa menyesuaikannya kapan saja dari halaman Dompet.',
            style: AppTypography.bodyMedium.copyWith(
              color: const Color(0xD9FFFFFF),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletBalanceRow extends StatelessWidget {
  const _WalletBalanceRow({required this.wallet, required this.controller});

  final Wallet wallet;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final palette = walletPaletteForHex(wallet.colorHex);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.tint,
              borderRadius: BorderRadius.circular(AppRadii.iconBox),
            ),
            child: Icon(walletIcon(wallet), size: 20, color: palette.accent),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              wallet.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.titleMedium,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 132,
            child: TextField(
              key: ValueKey('onboarding-balance-${wallet.id}'),
              controller: controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              textInputAction: TextInputAction.next,
              inputFormatters: const [RupiahInputFormatter()],
              style: AppTypography.moneySmall,
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: AppTypography.moneySmall.copyWith(
                  color: AppColors.outline,
                ),
                prefixText: 'Rp ',
                prefixStyle: AppTypography.bodySmall.copyWith(
                  color: AppColors.mutedText,
                ),
                isDense: true,
                filled: true,
                fillColor: AppColors.offWhiteSheet,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                border: const OutlineInputBorder(
                  borderRadius: AppRadii.baseRadius,
                  borderSide: BorderSide(color: AppColors.outlineVariant),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: AppRadii.baseRadius,
                  borderSide: BorderSide(color: AppColors.outlineVariant),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: AppRadii.baseRadius,
                  borderSide: BorderSide(color: AppColors.primary, width: 1.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.saving,
    required this.error,
    required this.onSave,
    required this.onSkip,
    required this.onImport,
  });

  final bool saving;
  final String? error;
  final VoidCallback onSave;
  final VoidCallback onSkip;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.offWhiteSheet,
        boxShadow: [
          BoxShadow(
            color: Color(0x0D082E20),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageX,
            AppSpacing.md,
            AppSpacing.pageX,
            AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null) ...[
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.expenseText,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              PrimaryPillButton(
                label: 'Simpan & Mulai',
                icon: Icons.check_rounded,
                busy: saving,
                onTap: onSave,
              ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton.icon(
                onPressed: saving ? null : onImport,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Punya catatan lama? Impor riwayat'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.outlineVariant),
                  minimumSize: const Size.fromHeight(46),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.fullRadius,
                  ),
                  textStyle: AppTypography.labelLarge,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: saving ? null : onSkip,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.mutedText,
                  minimumSize: const Size.fromHeight(44),
                ),
                child: const Text('Lewati & Mulai Rp0'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.pageX),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.mutedText,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}
