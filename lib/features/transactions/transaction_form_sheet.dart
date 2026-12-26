import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_item.dart';
import '../../data/models/wallet.dart';
import '../../providers/providers.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/wallet_visual.dart';
import '../shared/widgets/feedback.dart';
import '../shared/widgets/sheet_chrome.dart';
import '../shared/widgets/wallet_picker_sheet.dart';

/// The four entry modes available in the transaction sheet.
enum TransactionFormMode {
  keluar('Keluar', 'Nominal Pengeluaran', 'Simpan Pengeluaran'),
  masuk('Masuk', 'Nominal Pemasukan', 'Simpan Pemasukan'),
  transfer('Transfer', 'Nominal Transfer', 'Simpan Transfer'),
  reimburse('Reimburse', 'Nominal Reimburse', 'Simpan Reimburse');

  const TransactionFormMode(this.label, this.amountLabel, this.submitLabel);

  final String label;
  final String amountLabel;
  final String submitLabel;
}

/// Opens the transaction input sheet (add or edit).
Future<void> showTransactionFormSheet(
  BuildContext context, {
  TransactionItem? editing,
  TransactionFormMode initialMode = TransactionFormMode.keluar,
}) {
  return showArtaBottomSheet<void>(
    context,
    builder: (_) =>
        TransactionFormSheet(editing: editing, initialMode: initialMode),
  );
}

/// Bottom sheet for recording or editing an expense, income, transfer, or
/// reimbursement with a custom minimal numpad.
class TransactionFormSheet extends ConsumerStatefulWidget {
  const TransactionFormSheet({
    super.key,
    this.editing,
    this.initialMode = TransactionFormMode.keluar,
  });

  final TransactionItem? editing;
  final TransactionFormMode initialMode;

  @override
  ConsumerState<TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<TransactionFormSheet> {
  static const List<int> _adminFeeChips = [0, 1000, 2500, 6500];
  static const List<(String, int)> _nominalChips = [
    ('2k', 2000),
    ('5k', 5000),
    ('10k', 10000),
    ('20k', 20000),
    ('50k', 50000),
  ];

  late TransactionFormMode _mode;
  late final TextEditingController _noteController;
  late final TextEditingController _counterpartyController;

  String _amountDigits = '0';
  int _adminFee = 0;
  int? _fromWalletId;
  int? _toWalletId;
  int? _categoryId;
  bool _saving = false;
  String? _error;

  int get _amount => int.tryParse(_amountDigits) ?? 0;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _mode = switch (editing.type) {
        TransactionType.expense => TransactionFormMode.keluar,
        TransactionType.income => TransactionFormMode.masuk,
        TransactionType.transfer => TransactionFormMode.transfer,
        TransactionType.reimburseOut => TransactionFormMode.reimburse,
        TransactionType.reimburseIn ||
        TransactionType.adjustment => widget.initialMode,
      };
      _amountDigits = editing.amount.abs().toString();
      _adminFee = editing.adminFee;
      _fromWalletId = editing.walletId;
      _toWalletId = editing.toWalletId;
      _categoryId = editing.categoryId;
      _noteController = TextEditingController(text: editing.note ?? '');
      _counterpartyController = TextEditingController(
        text: editing.counterparty ?? '',
      );
    } else {
      _mode = widget.initialMode;
      _noteController = TextEditingController();
      _counterpartyController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    _counterpartyController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ Logic

  void _switchMode(TransactionFormMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _categoryId = null;
      _error = null;
      if (mode != TransactionFormMode.transfer) {
        _adminFee = 0;
      }
    });
  }

  void _onKey(String key) {
    setState(() {
      _error = null;
      if (key == 'backspace') {
        _amountDigits = _amountDigits.length > 1
            ? _amountDigits.substring(0, _amountDigits.length - 1)
            : '0';
      } else if (key == '000') {
        if (_amountDigits != '0') {
          final candidate = '${_amountDigits}000';
          if (candidate.length <= 9) _amountDigits = candidate;
        }
      } else if (_amountDigits == '0') {
        _amountDigits = key;
      } else if (_amountDigits.length < 9) {
        _amountDigits = '$_amountDigits$key';
      }
    });
  }

  void _setAmount(int value) {
    setState(() {
      _amountDigits = value.toString();
      _error = null;
    });
  }

  Future<void> _pickFromWallet({
    required List<Wallet> wallets,
    required Wallet fromWallet,
    required Wallet? toWallet,
  }) async {
    final picked = await showWalletPickerSheet(
      context,
      wallets: wallets,
      title: 'Pilih Dompet',
      subtitle: _mode == TransactionFormMode.transfer
          ? 'Dompet asal dana'
          : 'Dompet yang dipakai untuk transaksi ini',
      selectedWalletId: fromWallet.id,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _fromWalletId = picked.id;
      _error = null;
      if (_mode == TransactionFormMode.transfer &&
          toWallet != null &&
          picked.id == toWallet.id) {
        _toWalletId = fromWallet.id;
      }
    });
  }

  Future<void> _pickToWallet({
    required List<Wallet> wallets,
    required Wallet fromWallet,
  }) async {
    final picked = await showWalletPickerSheet(
      context,
      wallets: wallets,
      title: 'Pilih Dompet Tujuan',
      subtitle: 'Dompet yang menerima dana transfer',
      selectedWalletId: _toWalletId,
      excludedWalletId: fromWallet.id,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _toWalletId = picked.id;
      _error = null;
    });
  }

  Future<void> _editAdminFee() async {
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _AdminFeeDialog(initialFee: _adminFee),
    );
    if (result == null || !mounted) return;
    setState(() {
      _adminFee = result;
      _error = null;
    });
  }

  Future<void> _submit({
    required List<Wallet> wallets,
    required List<Category> categories,
    required Wallet fromWallet,
    required Wallet? toWallet,
    required Category? selectedCategory,
  }) async {
    FocusScope.of(context).unfocus();
    final amount = _amount;

    String? validationError;
    if (amount <= 0) {
      validationError = 'Nominal harus lebih dari Rp0.';
    } else if (_mode == TransactionFormMode.transfer) {
      if (wallets.length < 2 || toWallet == null) {
        validationError = 'Pilih dua dompet yang berbeda untuk transfer.';
      } else if (fromWallet.id == toWallet.id) {
        validationError = 'Dompet sumber dan tujuan tidak boleh sama.';
      }
    } else if (_mode == TransactionFormMode.reimburse &&
        _counterpartyController.text.trim().isEmpty) {
      validationError = 'Nama pihak yang di-reimburse wajib diisi.';
    } else if ((_mode == TransactionFormMode.keluar ||
            _mode == TransactionFormMode.masuk) &&
        selectedCategory?.id == null) {
      validationError = 'Pilih kategori terlebih dahulu.';
    }
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final notifier = ref.read(transactionsProvider.notifier);
    final editing = widget.editing;
    final note = _noteController.text.trim();
    final counterparty = _counterpartyController.text.trim();
    final fromId = fromWallet.id!;

    try {
      if (editing == null) {
        switch (_mode) {
          case TransactionFormMode.keluar:
            await notifier.addExpense(
              amount: amount,
              walletId: fromId,
              categoryId: selectedCategory?.id,
              note: note.isEmpty ? null : note,
            );
          case TransactionFormMode.masuk:
            await notifier.addIncome(
              amount: amount,
              walletId: fromId,
              categoryId: selectedCategory?.id,
              note: note.isEmpty ? null : note,
            );
          case TransactionFormMode.transfer:
            await notifier.addTransfer(
              amount: amount,
              walletId: fromId,
              toWalletId: toWallet!.id!,
              adminFee: _adminFee,
              note: note.isEmpty ? null : note,
            );
          case TransactionFormMode.reimburse:
            await notifier.addReimburseOut(
              amount: amount,
              walletId: fromId,
              counterparty: counterparty,
              note: note.isEmpty ? null : note,
            );
        }
      } else {
        final type = switch (_mode) {
          TransactionFormMode.keluar => TransactionType.expense,
          TransactionFormMode.masuk => TransactionType.income,
          TransactionFormMode.transfer => TransactionType.transfer,
          TransactionFormMode.reimburse => TransactionType.reimburseOut,
        };
        final updated = editing.copyWith(
          type: type,
          amount: amount,
          adminFee: _mode == TransactionFormMode.transfer ? _adminFee : 0,
          walletId: fromId,
          toWalletId: _mode == TransactionFormMode.transfer
              ? toWallet!.id
              : null,
          categoryId:
              (_mode == TransactionFormMode.keluar ||
                  _mode == TransactionFormMode.masuk)
              ? selectedCategory?.id
              : null,
          note: note.isEmpty ? null : note,
          counterparty: _mode == TransactionFormMode.reimburse
              ? counterparty
              : null,
        );
        await notifier.updateTransaction(updated);
      }
      if (!mounted) return;
      showArtaMessage(
        context,
        editing == null
            ? 'Transaksi berhasil disimpan.'
            : 'Perubahan transaksi disimpan.',
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyErrorMessage(error);
      });
    }
  }

  // ------------------------------------------------------------------ Lookups

  Wallet _walletOrFallback(List<Wallet> wallets, int? id) {
    for (final wallet in wallets) {
      if (wallet.id == id) return wallet;
    }
    return wallets.first;
  }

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

  Wallet? _otherWallet(List<Wallet> wallets, int? excludeId) {
    for (final wallet in wallets) {
      if (wallet.id != excludeId) return wallet;
    }
    return null;
  }

  // ------------------------------------------------------------------ Build

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AppSheetSurface(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
      child: walletsAsync.when(
        loading: () => const _SheetLoading(),
        error: (error, _) =>
            _SheetFailure(message: friendlyErrorMessage(error)),
        data: (wallets) => categoriesAsync.when(
          loading: () => const _SheetLoading(),
          error: (error, _) =>
              _SheetFailure(message: friendlyErrorMessage(error)),
          data: (categories) => _buildContent(context, wallets, categories),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<Wallet> wallets,
    List<Category> categories,
  ) {
    if (wallets.isEmpty) {
      return const _SheetFailure(
        message: 'Belum ada dompet. Tambahkan dompet terlebih dahulu.',
      );
    }

    final isTransfer = _mode == TransactionFormMode.transfer;
    final fromWallet = _walletOrFallback(wallets, _fromWalletId);
    final requestedTo = _walletOrNull(wallets, _toWalletId);
    final toWallet = !isTransfer
        ? null
        : (requestedTo != null && requestedTo.id != fromWallet.id
              ? requestedTo
              : _otherWallet(wallets, fromWallet.id));

    final categoriesForMode = switch (_mode) {
      TransactionFormMode.keluar =>
        categories.where((c) => c.isExpense).toList(growable: false),
      TransactionFormMode.masuk =>
        categories.where((c) => c.isIncome).toList(growable: false),
      TransactionFormMode.transfer ||
      TransactionFormMode.reimburse => const <Category>[],
    };
    final selectedCategory = categoriesForMode.isEmpty
        ? null
        : (_categoryOrNull(categoriesForMode, _categoryId) ??
              categoriesForMode.first);

    final maxHeight = MediaQuery.sizeOf(context).height * 0.94;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHandle(),
            const SizedBox(height: AppSpacing.md),
            _ModeSwitcher(mode: _mode, onChanged: _switchMode),
            const SizedBox(height: AppSpacing.md),
            if (isTransfer)
              _TransferWalletsCard(
                fromWallet: fromWallet,
                toWallet: toWallet,
                onPickFrom: () => _pickFromWallet(
                  wallets: wallets,
                  fromWallet: fromWallet,
                  toWallet: toWallet,
                ),
                onPickTo: () =>
                    _pickToWallet(wallets: wallets, fromWallet: fromWallet),
                onSwap: toWallet == null
                    ? null
                    : () => setState(() {
                        _fromWalletId = toWallet.id;
                        _toWalletId = fromWallet.id;
                        _error = null;
                      }),
              )
            else
              _SingleWalletCard(
                wallet: fromWallet,
                onTap: () => _pickFromWallet(
                  wallets: wallets,
                  fromWallet: fromWallet,
                  toWallet: null,
                ),
              ),
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Text(_mode.amountLabel, style: AppTypography.bodySmall),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formatRupiah(_amount),
                      style: AppTypography.displayLarge.copyWith(
                        color: AppColors.deepHeading,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isTransfer) ...[
              _AdminFeeCard(
                fee: _adminFee,
                chips: _adminFeeChips,
                onSelect: (value) => setState(() {
                  _adminFee = value;
                  _error = null;
                }),
                onCustomTap: _editAdminFee,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            _QuickNominalRow(
              selectedAmount: _amount,
              chips: _nominalChips,
              onSelected: _setAmount,
            ),
            const SizedBox(height: AppSpacing.md),
            _Numpad(onKey: _onKey),
            if (_mode == TransactionFormMode.keluar ||
                _mode == TransactionFormMode.masuk) ...[
              const SizedBox(height: AppSpacing.md),
              _FieldLabel(text: 'Kategori'),
              const SizedBox(height: 6),
              _CategorySelector(
                categories: categoriesForMode,
                selected: selectedCategory,
                onSelected: (category) => setState(() {
                  _categoryId = category.id;
                  _error = null;
                }),
              ),
            ],
            if (_mode == TransactionFormMode.reimburse) ...[
              const SizedBox(height: AppSpacing.md),
              const _FieldLabel(text: 'Pihak / Nama'),
              const SizedBox(height: 6),
              TextField(
                controller: _counterpartyController,
                style: AppTypography.bodyMedium,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                cursorColor: AppColors.primary,
                decoration: _fieldDecoration('cth. Mama, Teman'),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            const _FieldLabel(text: 'Catatan (opsional)'),
            const SizedBox(height: 6),
            TextField(
              controller: _noteController,
              style: AppTypography.bodyMedium,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              cursorColor: AppColors.primary,
              decoration: _fieldDecoration(
                _mode == TransactionFormMode.reimburse
                    ? 'cth. Patungan makan siang'
                    : 'Tambah keterangan singkat',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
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
                        _error!,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.expenseText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            PrimaryPillButton(
              label: widget.editing == null
                  ? _mode.submitLabel
                  : 'Simpan Perubahan',
              icon: Icons.check_rounded,
              busy: _saving,
              onTap: _saving
                  ? null
                  : () => _submit(
                      wallets: wallets,
                      categories: categories,
                      fromWallet: fromWallet,
                      toWallet: toWallet,
                      selectedCategory: selectedCategory,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

InputDecoration _fieldDecoration(String hint) {
  return InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: AppColors.pureWhite,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    hintStyle: AppTypography.bodyMedium.copyWith(color: AppColors.outline),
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

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: AppTypography.labelSmall),
    );
  }
}

class _SheetLoading extends StatelessWidget {
  const _SheetLoading();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 240,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _SheetFailure extends StatelessWidget {
  const _SheetFailure({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetHandle(),
        const SizedBox(height: 24),
        const Icon(
          Icons.error_outline_rounded,
          size: 36,
          color: AppColors.expenseText,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.expenseText,
          ),
        ),
        const SizedBox(height: 16),
        PrimaryPillButton(
          label: 'Tutup',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _ModeSwitcher extends StatelessWidget {
  const _ModeSwitcher({required this.mode, required this.onChanged});

  final TransactionFormMode mode;
  final ValueChanged<TransactionFormMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.softMint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (final item in TransactionFormMode.values)
            Expanded(
              flex: item == TransactionFormMode.reimburse ? 115 : 100,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(item),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  curve: const Cubic(0.2, 0, 0, 1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: item == mode
                        ? AppColors.pureWhite
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: item == mode
                        ? const [
                            BoxShadow(
                              color: Color(0x1A0D3B2E),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : const [],
                  ),
                  child: Text(
                    item.label,
                    textAlign: TextAlign.center,
                    style: AppTypography.labelLarge.copyWith(
                      color: item == mode
                          ? AppColors.deepHeading
                          : AppColors.mutedText,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SingleWalletCard extends StatelessWidget {
  const _SingleWalletCard({required this.wallet, required this.onTap});

  final Wallet wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Material(
        color: AppColors.offWhiteSheet,
        borderRadius: AppRadii.baseRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 10,
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: walletPaletteForHex(wallet.colorHex).accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Dompet', style: AppTypography.labelSmall),
                      const SizedBox(height: 1),
                      Text(
                        wallet.name,
                        style: AppTypography.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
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
    );
  }
}

class _TransferWalletsCard extends StatelessWidget {
  const _TransferWalletsCard({
    required this.fromWallet,
    required this.toWallet,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
  });

  final Wallet fromWallet;
  final Wallet? toWallet;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: _RouteWalletButton(
              label: 'Dari',
              wallet: fromWallet,
              onTap: onPickFrom,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Tooltip(
            message: 'Tukar dompet asal dan tujuan',
            child: Material(
              color: AppColors.primary,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onSwap,
                child: const SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.swap_horiz_rounded,
                    size: 18,
                    color: AppColors.pureWhite,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _RouteWalletButton(
              label: 'Ke',
              wallet: toWallet,
              onTap: onPickTo,
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteWalletButton extends StatelessWidget {
  const _RouteWalletButton({
    required this.label,
    required this.wallet,
    required this.onTap,
  });

  final String label;
  final Wallet? wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.offWhiteSheet,
      borderRadius: AppRadii.baseRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.labelSmall),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: wallet == null
                                ? AppColors.outlineVariant
                                : walletPaletteForHex(wallet!.colorHex).accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            wallet?.name ?? 'Pilih dompet',
                            style: AppTypography.titleMedium.copyWith(
                              color: wallet == null
                                  ? AppColors.mutedText
                                  : AppColors.deepHeading,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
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
    );
  }
}

class _AdminFeeCard extends StatelessWidget {
  const _AdminFeeCard({
    required this.fee,
    required this.chips,
    required this.onSelect,
    required this.onCustomTap,
  });

  final int fee;
  final List<int> chips;
  final ValueChanged<int> onSelect;
  final VoidCallback onCustomTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Biaya Admin (masuk Pengeluaran)',
                  style: AppTypography.bodySmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Tooltip(
                message: 'Atur biaya admin manual',
                child: GestureDetector(
                  onTap: onCustomTap,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softMint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatRupiah(fee),
                          style: AppTypography.labelLarge.copyWith(
                            color: AppColors.deepHeading,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(
                          Icons.edit_rounded,
                          size: 13,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              for (var i = 0; i < chips.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _AdminFeeChip(
                    value: chips[i],
                    selected: fee == chips[i],
                    onTap: () => onSelect(chips[i]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminFeeChip extends StatelessWidget {
  const _AdminFeeChip({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final int value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.softMint : AppColors.offWhiteSheet,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.outlineVariant,
          ),
        ),
        child: Text(
          formatRupiah(value),
          textAlign: TextAlign.center,
          style: AppTypography.bodySmall.copyWith(
            color: selected ? AppColors.deepHeading : AppColors.mutedText,
            fontFeatures: AppTypography.tabularFigures,
          ),
        ),
      ),
    );
  }
}

class _QuickNominalRow extends StatelessWidget {
  const _QuickNominalRow({
    required this.selectedAmount,
    required this.chips,
    required this.onSelected,
  });

  final int selectedAmount;
  final List<(String, int)> chips;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < chips.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: () => onSelected(chips[i].$2),
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: selectedAmount == chips[i].$2
                      ? AppColors.softMint
                      : AppColors.pureWhite,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selectedAmount == chips[i].$2
                        ? AppColors.primary
                        : Colors.transparent,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A0D3B2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  chips[i].$1,
                  textAlign: TextAlign.center,
                  style: AppTypography.labelLarge,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Numpad extends StatelessWidget {
  const _Numpad({required this.onKey});

  final ValueChanged<String> onKey;

  static const List<List<String>> _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['000', '0', 'backspace'],
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var r = 0; r < _rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 6),
          Row(
            children: [
              for (var c = 0; c < _rows[r].length; c++) ...[
                if (c > 0) const SizedBox(width: 6),
                Expanded(
                  child: _NumpadKey(label: _rows[r][c], onTap: onKey),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _NumpadKey extends StatelessWidget {
  const _NumpadKey({required this.label, required this.onTap});

  final String label;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final isBackspace = label == 'backspace';
    final isTripleZero = label == '000';
    final Widget child;
    if (isBackspace) {
      child = const Icon(
        Icons.backspace_outlined,
        size: 20,
        color: AppColors.mutedText,
      );
    } else {
      child = Text(
        label,
        style: isTripleZero
            ? AppTypography.titleMedium.copyWith(color: AppColors.mutedText)
            : AppTypography.headlineLargeMobile,
      );
    }
    return ArtaPressable(
      pressedScale: 0.93,
      haptic: ArtaHaptic.lightImpact,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppRadii.iconBoxRadius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A0D3B2E),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: AppColors.pureWhite,
          borderRadius: AppRadii.iconBoxRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onTap(label),
            child: SizedBox(height: 44, child: Center(child: child)),
          ),
        ),
      ),
    );
  }
}

class _CategorySelector extends StatelessWidget {
  const _CategorySelector({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<Category> categories;
  final Category? selected;
  final ValueChanged<Category> onSelected;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) {
      return Text(
        'Belum ada kategori untuk tipe ini.',
        style: AppTypography.bodySmall,
      );
    }
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isSelected = category.id == selected?.id;
          return GestureDetector(
            onTap: () => onSelected(category),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.softMint : AppColors.pureWhite,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    appIcon(category.iconKey),
                    size: 16,
                    color: isSelected ? AppColors.primary : AppColors.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    category.name,
                    style: AppTypography.labelLarge.copyWith(
                      color: isSelected
                          ? AppColors.deepHeading
                          : AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AdminFeeDialog extends StatefulWidget {
  const _AdminFeeDialog({required this.initialFee});

  final int initialFee;

  @override
  State<_AdminFeeDialog> createState() => _AdminFeeDialogState();
}

class _AdminFeeDialogState extends State<_AdminFeeDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialFee == 0 ? '' : widget.initialFee.toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Masukkan nominal biaya admin.');
      return;
    }
    final parsed = parseRupiah(text);
    if (parsed < 0) {
      setState(() => _error = 'Biaya admin tidak boleh negatif.');
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Atur Biaya Admin'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Biaya admin dicatat sebagai pengeluaran "Biaya Admin" dan tidak '
            'mengurangi nominal transfer.',
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: AppTypography.bodyMedium,
            cursorColor: AppColors.primary,
            decoration: _fieldDecoration('0')
                .copyWith(prefixText: 'Rp ', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.mutedText,
            minimumSize: const Size(64, 40),
          ),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: _submit,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            minimumSize: const Size(64, 40),
          ),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
