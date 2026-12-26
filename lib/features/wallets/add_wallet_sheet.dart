import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/utils/utils.dart';
import '../../../data/models/wallet.dart';
import '../../../providers/providers.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/wallet_visual.dart';
import '../shared/widgets/sheet_chrome.dart';

/// Opens the Tambah Dompet sheet; resolves to the created wallet or null.
Future<Wallet?> showAddWalletSheet(BuildContext context) {
  return showArtaBottomSheet<Wallet>(
    context,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.paddingOf(sheetContext).bottom;
      return AppSheetSurface(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.88,
          ),
          child: const AddWalletSheet(),
        ),
      );
    },
  );
}

/// Form for creating a custom cash, e-wallet, or bank wallet with a name,
/// type, and color. Validation errors appear inline.
class AddWalletSheet extends ConsumerStatefulWidget {
  const AddWalletSheet({super.key});

  @override
  ConsumerState<AddWalletSheet> createState() => _AddWalletSheetState();
}

class _AddWalletSheetState extends ConsumerState<AddWalletSheet> {
  static const _typeOptions = <_WalletTypeOption>[
    _WalletTypeOption(
      group: WalletGroup.cash,
      label: 'Dompet Fisik (Tunai)',
      iconKey: 'wallet',
    ),
    _WalletTypeOption(
      group: WalletGroup.ewallet,
      label: 'E-Wallet',
      iconKey: 'wallet',
    ),
    _WalletTypeOption(
      group: WalletGroup.bank,
      label: 'Bank',
      iconKey: 'account_balance',
    ),
  ];

  final TextEditingController _nameController = TextEditingController();

  WalletGroup _group = WalletGroup.cash;
  String _colorHex = defaultWalletColorHex(WalletGroup.cash);
  bool _colorTouched = false;
  bool _saving = false;
  String? _nameError;
  String? _formError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  _WalletTypeOption get _selectedType =>
      _typeOptions.firstWhere((option) => option.group == _group);

  String? get _brandName => walletBrandNameForName(_nameController.text);

  void _onNameChanged(String value) {
    final brandColor = walletBrandColorForName(value);
    setState(() {
      _nameError = null;
      _formError = null;
      if (brandColor != null && !_colorTouched) {
        _colorHex = brandColor;
      } else if (brandColor == null && !_colorTouched) {
        _colorHex = defaultWalletColorHex(_group);
      }
    });
  }

  void _selectGroup(WalletGroup group) {
    final brandColor = walletBrandColorForName(_nameController.text);
    setState(() {
      _group = group;
      _formError = null;
      if (brandColor != null && !_colorTouched) {
        _colorHex = brandColor;
      } else if (!_colorTouched) {
        _colorHex = defaultWalletColorHex(group);
      }
    });
  }

  void _selectColor(String hex) {
    setState(() {
      _colorHex = hex;
      _colorTouched = true;
      _formError = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _nameError = 'Nama dompet wajib diisi.';
        _formError = null;
      });
      return;
    }
    final existing = ref.read(walletsProvider).value ?? const <Wallet>[];
    final duplicate = existing.any(
      (wallet) => wallet.name.toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) {
      setState(() {
        _nameError = 'Dompet dengan nama "$name" sudah ada.';
        _formError = null;
      });
      return;
    }

    setState(() {
      _saving = true;
      _nameError = null;
      _formError = null;
    });
    try {
      final wallet = await ref
          .read(walletsProvider.notifier)
          .addWallet(
            name: name,
            group: _group,
            colorHex: _colorHex,
            iconKey: _selectedType.iconKey,
          );
      if (!mounted) return;
      Navigator.of(context).pop(wallet);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _formError = friendlyErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = _brandName;
    final previewWallet = Wallet(
      name: _nameController.text.trim().isEmpty
          ? 'Nama Dompet'
          : _nameController.text.trim(),
      group: _group,
      colorHex: _colorHex,
      iconKey: _selectedType.iconKey,
      createdAt: DateTime.now(),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHandle(),
        const SizedBox(height: AppSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tambah Dompet',
                    style: AppTypography.headlineSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Buat dompet baru untuk tunai, e-wallet, atau bank.',
                    style: AppTypography.bodySmall,
                  ),
                ],
              ),
            ),
            SheetIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Tutup',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _FormLabel(text: 'Nama Dompet'),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('add-wallet-name'),
                  controller: _nameController,
                  enabled: !_saving,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  cursorColor: AppColors.primary,
                  style: AppTypography.bodyMedium,
                  decoration: _inputDecoration('cth. Jago atau Dompet Harian')
                      .copyWith(
                        errorText: _nameError,
                        errorStyle: AppTypography.bodySmall.copyWith(
                          color: AppColors.expenseText,
                        ),
                      ),
                  onChanged: _onNameChanged,
                  onSubmitted: (_) => _save(),
                ),
                if (brand != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.fromHex(_colorHex),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _colorTouched
                              ? 'Warna $brand tersedia sebagai saran brand.'
                              : 'Warna brand $brand disarankan otomatis.',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                const _FormLabel(text: 'Jenis Dompet'),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.softMint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      for (final option in _typeOptions)
                        Expanded(
                          child: _TypeOptionTab(
                            key: ValueKey(
                              'add-wallet-type-${option.group.name}',
                            ),
                            label: option.label,
                            selected: option.group == _group,
                            onTap: _saving
                                ? null
                                : () => _selectGroup(option.group),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const _FormLabel(text: 'Warna Dompet'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final swatch in walletColorSwatches)
                      _ColorSwatch(
                        key: ValueKey('add-wallet-color-${swatch.hex}'),
                        option: swatch,
                        selected:
                            swatch.hex.toUpperCase() == _colorHex.toUpperCase(),
                        onTap: _saving ? null : () => _selectColor(swatch.hex),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const _FormLabel(text: 'Pratinjau'),
                const SizedBox(height: 8),
                _WalletPreviewCard(
                  key: const ValueKey('add-wallet-preview'),
                  wallet: previewWallet,
                ),
                if (_formError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _formError!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.expenseText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        PrimaryPillButton(
          key: const ValueKey('add-wallet-save'),
          label: 'Simpan Dompet',
          icon: Icons.add_rounded,
          busy: _saving,
          onTap: _saving ? null : _save,
        ),
      ],
    );
  }
}

class _WalletTypeOption {
  const _WalletTypeOption({
    required this.group,
    required this.label,
    required this.iconKey,
  });

  final WalletGroup group;
  final String label;
  final String iconKey;
}

class _TypeOptionTab extends StatelessWidget {
  const _TypeOptionTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.pureWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x1A082E20),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.tabular(
              AppTypography.labelSmall.copyWith(
                color: selected ? AppColors.deepHeading : AppColors.mutedText,
                height: 1.15,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final WalletColorOption option;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = walletPaletteForHex(option.hex);
    return Tooltip(
      message: option.label,
      child: Semantics(
        button: true,
        selected: selected,
        label: 'Warna ${option.label}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.base,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? AppColors.deepHeading
                    : AppColors.outlineVariant.withValues(alpha: 0.55),
                width: selected ? 3 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: palette.base.withValues(alpha: selected ? 0.4 : 0.18),
                  blurRadius: selected ? 12 : 6,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: selected
                ? Icon(Icons.check_rounded, size: 20, color: palette.foreground)
                : null,
          ),
        ),
      ),
    );
  }
}

class _WalletPreviewCard extends StatelessWidget {
  const _WalletPreviewCard({super.key, required this.wallet});

  final Wallet wallet;

  String get _groupLabel => switch (wallet.group) {
    WalletGroup.cash => 'DOMPET TUNAI',
    WalletGroup.ewallet => 'E-WALLET',
    WalletGroup.bank => 'REKENING BANK',
  };

  @override
  Widget build(BuildContext context) {
    final palette = walletPaletteForHex(wallet.colorHex);
    final foreground = palette.foreground;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.cardPad),
      decoration: BoxDecoration(
        gradient: palette.gradient,
        borderRadius: AppRadii.lgRadius,
        boxShadow: [
          BoxShadow(
            color: palette.base.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(walletIcon(wallet), size: 16, color: foreground),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _groupLabel,
                  style: AppTypography.labelSmall.copyWith(
                    color: foreground,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            wallet.name,
            style: AppTypography.bodySmall.copyWith(
              color: palette.mutedForeground,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Rp0',
              style: AppTypography.moneyDisplay.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration _inputDecoration(String hint) {
  return InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: AppColors.offWhiteSheet,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    hintStyle: AppTypography.bodySmall.copyWith(color: AppColors.outline),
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
  );
}

class _FormLabel extends StatelessWidget {
  const _FormLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: AppTypography.labelSmall);
  }
}
