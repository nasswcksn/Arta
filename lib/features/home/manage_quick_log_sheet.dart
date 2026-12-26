import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/category.dart';
import '../../data/models/quick_preset.dart';
import '../../data/models/wallet.dart';
import '../../providers/providers.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/wallet_visual.dart';
import '../shared/widgets/feedback.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';
import '../shared/widgets/wallet_picker_sheet.dart';

/// Opens the Quick Log manager sheet.
Future<void> showManageQuickLogSheet(BuildContext context) {
  return showArtaBottomSheet<void>(
    context,
    builder: (_) => const ManageQuickLogSheet(),
  );
}

/// Bottom sheet for adding, editing, reordering, and deleting quick presets.
class ManageQuickLogSheet extends ConsumerStatefulWidget {
  const ManageQuickLogSheet({super.key});

  @override
  ConsumerState<ManageQuickLogSheet> createState() =>
      _ManageQuickLogSheetState();
}

class _PresetIconOption {
  const _PresetIconOption({
    required this.iconKey,
    required this.label,
    required this.categoryIconKey,
  });

  final String iconKey;
  final String label;
  final String categoryIconKey;
}

const List<_PresetIconOption> _iconOptions = [
  _PresetIconOption(
    iconKey: 'local_cafe',
    label: 'Makan',
    categoryIconKey: 'restaurant',
  ),
  _PresetIconOption(
    iconKey: 'directions_car',
    label: 'Transportasi',
    categoryIconKey: 'directions_car',
  ),
  _PresetIconOption(
    iconKey: 'volunteer_activism',
    label: 'Sosial',
    categoryIconKey: 'volunteer_activism',
  ),
  _PresetIconOption(
    iconKey: 'sports_esports',
    label: 'Hobi',
    categoryIconKey: 'sports_esports',
  ),
];

class _ManageQuickLogSheetState extends ConsumerState<ManageQuickLogSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();

  QuickPreset? _editingPreset;
  int? _selectedCategoryId;
  int? _selectedWalletId;
  bool _saving = false;
  String? _formError;
  String? _listError;

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ Helpers

  Wallet? _walletOrNull(List<Wallet> wallets, int? id) {
    if (id == null) return null;
    for (final wallet in wallets) {
      if (wallet.id == id) return wallet;
    }
    return null;
  }

  Category? _categoryOrNull(List<Category> categories, int? id) {
    if (id == null) return null;
    for (final category in categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  Category? _categoryForOption(
    _PresetIconOption option,
    List<Category> categories,
  ) {
    for (final category in categories) {
      if (category.iconKey == option.categoryIconKey) return category;
    }
    if (option.iconKey == 'local_cafe') {
      for (final category in categories) {
        if (category.name.toLowerCase().contains('makan')) return category;
      }
    }
    return null;
  }

  int? _effectiveCategoryId(List<Category> categories) {
    final selected = _categoryOrNull(categories, _selectedCategoryId);
    if (selected != null) return selected.id;
    return _categoryForOption(_iconOptions.first, categories)?.id;
  }

  String? _selectedOptionKey(
    List<Category> categories,
    int? effectiveCategoryId,
  ) {
    for (final option in _iconOptions) {
      if (_categoryForOption(option, categories)?.id == effectiveCategoryId) {
        return option.iconKey;
      }
    }
    return null;
  }

  void _startEdit(QuickPreset preset, List<Category> categories) {
    setState(() {
      _editingPreset = preset;
      _nameController.text = preset.name;
      _amountController.text = preset.amount.toString();
      _selectedWalletId = preset.walletId;
      _selectedCategoryId =
          preset.categoryId ??
          _categoryForOption(_iconOptions.first, categories)?.id;
      _formError = null;
    });
  }

  void _resetForm() {
    setState(() {
      _editingPreset = null;
      _nameController.clear();
      _amountController.clear();
      _selectedCategoryId = null;
      _formError = null;
    });
  }

  Future<void> _pickWallet(List<Wallet> wallets, Wallet? selected) async {
    final picked = await showWalletPickerSheet(
      context,
      wallets: wallets,
      title: 'Pilih Dompet Default',
      subtitle: 'Preset mencatat pengeluaran dari dompet ini',
      selectedWalletId: selected?.id,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedWalletId = picked.id;
      _formError = null;
    });
  }

  Future<void> _save({
    required List<Wallet> wallets,
    required List<Category> categories,
    required List<QuickPreset> presets,
  }) async {
    FocusScope.of(context).unfocus();
    final name = _nameController.text.trim();
    final amount = parseRupiah(_amountController.text);
    final wallet =
        _walletOrNull(wallets, _selectedWalletId) ??
        (wallets.isEmpty ? null : wallets.first);
    final categoryId = _effectiveCategoryId(categories);

    String? error;
    if (name.isEmpty) {
      error = 'Nama preset wajib diisi.';
    } else if (amount <= 0) {
      error = 'Nominal preset harus lebih dari Rp0.';
    } else if (wallet?.id == null) {
      error = 'Pilih dompet default terlebih dahulu.';
    } else if (categoryId == null) {
      error = 'Pilih ikon kategori terlebih dahulu.';
    }
    if (error != null) {
      setState(() => _formError = error);
      return;
    }

    setState(() {
      _saving = true;
      _formError = null;
    });

    final notifier = ref.read(quickPresetsProvider.notifier);
    final editing = _editingPreset;
    try {
      if (editing == null) {
        await notifier.addPreset(
          name: name,
          amount: amount,
          walletId: wallet!.id!,
          categoryId: categoryId,
          sortOrder: presets.length,
        );
      } else {
        await notifier.updatePreset(
          editing.copyWith(
            name: name,
            amount: amount,
            walletId: wallet!.id!,
            categoryId: categoryId,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _editingPreset = null;
        _nameController.clear();
        _amountController.clear();
        _selectedCategoryId = null;
        _formError = null;
        _listError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _formError = friendlyErrorMessage(e);
      });
    }
  }

  Future<void> _deletePreset(QuickPreset preset) async {
    final id = preset.id;
    if (id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Hapus Preset?',
      message: 'Preset "${preset.name}" akan dihapus dari Quick Log.',
      confirmLabel: 'Hapus',
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(quickPresetsProvider.notifier).deletePreset(id);
      if (!mounted) return;
      if (_editingPreset?.id == id) {
        _resetForm();
      } else {
        setState(() => _listError = null);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _listError = friendlyErrorMessage(e));
    }
  }

  Future<void> _reorder(
    List<QuickPreset> presets,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;
    final reordered = [...presets];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex.clamp(0, reordered.length), moved);
    try {
      await ref.read(quickPresetsProvider.notifier).reorderPresets(reordered);
      if (mounted) setState(() => _listError = null);
    } catch (e) {
      if (!mounted) return;
      setState(() => _listError = friendlyErrorMessage(e));
    }
  }

  // ------------------------------------------------------------------ Build

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final presetsAsync = ref.watch(quickPresetsProvider);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final sheetHeight = MediaQuery.sizeOf(context).height * 0.9;

    return AppSheetSurface(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
      child: SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            const SheetHandle(),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kelola Quick Log',
                        style: AppTypography.headlineLargeMobile,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Urutkan, ubah, atau tambah preset 1-tap',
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
            const SizedBox(height: AppSpacing.cardPad),
            Expanded(
              child: walletsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _BodyMessage(
                  message: friendlyErrorMessage(error),
                  isError: true,
                ),
                data: (wallets) => categoriesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => _BodyMessage(
                    message: friendlyErrorMessage(error),
                    isError: true,
                  ),
                  data: (categories) => presetsAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => _BodyMessage(
                      message: friendlyErrorMessage(error),
                      isError: true,
                    ),
                    data: (presets) => _buildList(wallets, categories, presets),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(
    List<Wallet> wallets,
    List<Category> categories,
    List<QuickPreset> presets,
  ) {
    return Column(
      children: [
        if (_listError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _ErrorBanner(message: _listError!),
          ),
        Expanded(
          child: ReorderableListView(
            padding: const EdgeInsets.only(bottom: 4),
            buildDefaultDragHandles: false,
            onReorderItem: (oldIndex, newIndex) =>
                _reorder(presets, oldIndex, newIndex),
            footer: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.cardPad),
              child: _buildForm(wallets, categories, presets),
            ),
            children: [
              for (var i = 0; i < presets.length; i++)
                Padding(
                  key: ValueKey<String>('preset-${presets[i].id ?? i}'),
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _PresetCard(
                    index: i,
                    preset: presets[i],
                    category: _categoryOrNull(
                      categories,
                      presets[i].categoryId,
                    ),
                    wallet: _walletOrNull(wallets, presets[i].walletId),
                    highlighted: _editingPreset?.id == presets[i].id,
                    onEdit: () => _startEdit(presets[i], categories),
                    onDelete: () => _deletePreset(presets[i]),
                  ),
                ),
              if (presets.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    'Belum ada preset. Tambahkan preset pertamamu di bawah.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm(
    List<Wallet> wallets,
    List<Category> categories,
    List<QuickPreset> presets,
  ) {
    final isEditing = _editingPreset != null;
    final effectiveCategoryId = _effectiveCategoryId(categories);
    final selectedOption = _selectedOptionKey(categories, effectiveCategoryId);
    final selectedWallet =
        _walletOrNull(wallets, _selectedWalletId) ??
        (wallets.isEmpty ? null : wallets.first);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.cardPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isEditing ? 'Ubah Preset' : 'Konfigurasi Preset Baru',
                  style: AppTypography.titleMedium,
                ),
              ),
              if (isEditing)
                GestureDetector(
                  onTap: _resetForm,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      'Batal ubah',
                      style: AppTypography.labelLarge.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                )
              else
                Text('1-Tap', style: AppTypography.bodySmall),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FormLabel(text: 'Nama Preset'),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _nameController,
                      style: AppTypography.bodyMedium,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      cursorColor: AppColors.primary,
                      decoration: _inputDecoration('cth. Kopi Pagi'),
                      onChanged: (_) {
                        if (_formError != null) {
                          setState(() => _formError = null);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FormLabel(text: 'Nominal Default'),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _amountController,
                      style: AppTypography.bodyMedium,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      cursorColor: AppColors.primary,
                      decoration: _inputDecoration('cth. 15000')
                          .copyWith(prefixText: 'Rp '),
                      onChanged: (_) {
                        if (_formError != null) {
                          setState(() => _formError = null);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const _FormLabel(text: 'Ikon Kategori'),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final option in _iconOptions) ...[
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: Tooltip(
                    message: option.label,
                    child: GestureDetector(
                      onTap: () {
                        final category = _categoryForOption(option, categories);
                        if (category == null) return;
                        setState(() {
                          _selectedCategoryId = category.id;
                          _formError = null;
                        });
                      },
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: selectedOption == option.iconKey
                              ? AppColors.primary
                              : AppColors.offWhiteSheet,
                          borderRadius: AppRadii.baseRadius,
                          border: Border.all(
                            color: selectedOption == option.iconKey
                                ? AppColors.primary
                                : AppColors.outlineVariant,
                          ),
                        ),
                        child: Icon(
                          appIcon(option.iconKey),
                          size: 18,
                          color: selectedOption == option.iconKey
                              ? AppColors.pureWhite
                              : AppColors.mutedText,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const _FormLabel(text: 'Dompet Default'),
          const SizedBox(height: 6),
          if (selectedWallet == null)
            Text(
              'Belum ada dompet tersedia.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.expenseText,
              ),
            )
          else
            Material(
              color: AppColors.offWhiteSheet,
              borderRadius: AppRadii.baseRadius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _pickWallet(wallets, selectedWallet),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.baseRadius,
                    border: Border.all(color: AppColors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.fromHex(selectedWallet.colorHex),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          selectedWallet.name,
                          style: AppTypography.bodyMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: AppColors.mutedText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_formError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _ErrorBanner(message: _formError!),
          ],
          const SizedBox(height: AppSpacing.md),
          PrimaryPillButton(
            label: isEditing ? 'Simpan Perubahan' : '+ Tambah Preset Baru',
            icon: isEditing ? Icons.check_rounded : null,
            busy: _saving,
            onTap: _saving || selectedWallet == null
                ? null
                : () => _save(
                    wallets: wallets,
                    categories: categories,
                    presets: presets,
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
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    hintStyle: AppTypography.bodySmall.copyWith(color: AppColors.outline),
    border: OutlineInputBorder(
      borderRadius: AppRadii.baseRadius,
      borderSide: const BorderSide(color: AppColors.outlineVariant),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: AppRadii.baseRadius,
      borderSide: const BorderSide(color: AppColors.outlineVariant),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: AppRadii.baseRadius,
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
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

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.expenseTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: AppColors.expenseText,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.expenseText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BodyMessage extends StatelessWidget {
  const _BodyMessage({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppTypography.bodyMedium.copyWith(
          color: isError ? AppColors.expenseText : AppColors.mutedText,
        ),
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.index,
    required this.preset,
    required this.category,
    required this.wallet,
    required this.highlighted,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final QuickPreset preset;
  final Category? category;
  final Wallet? wallet;
  final bool highlighted;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final walletColor = wallet == null
        ? AppColors.outline
        : walletPaletteForHex(wallet!.colorHex).accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        border: Border.all(
          color: highlighted ? AppColors.primary : Colors.transparent,
          width: 1.5,
        ),
        boxShadow: AppShadows.ambient,
      ),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(right: AppSpacing.sm),
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 20,
                color: AppColors.mutedText,
              ),
            ),
          ),
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.softMint,
              borderRadius: AppRadii.iconBoxRadius,
            ),
            child: Icon(
              presetIcon(preset, category),
              size: 20,
              color: AppColors.deepHeading,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preset.name,
                  style: AppTypography.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: walletColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        wallet?.name ?? 'Dompet tidak ditemukan',
                        style: AppTypography.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    PrivateAmountText(
                      '• ${formatRupiah(preset.amount)}',
                      style: AppTypography.bodySmall.copyWith(
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _PresetActionButton(
            icon: Icons.edit_rounded,
            tooltip: 'Edit ${preset.name}',
            onTap: onEdit,
          ),
          _PresetActionButton(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Hapus ${preset.name}',
            color: AppColors.expenseText,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _PresetActionButton extends StatelessWidget {
  const _PresetActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = AppColors.mutedText,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 18, color: color),
          ),
        ),
      ),
    );
  }
}
