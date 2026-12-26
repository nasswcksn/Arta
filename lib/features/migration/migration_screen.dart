import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_item.dart';
import '../../data/models/wallet.dart';
import '../../data/services/migration_import_service.dart';
import '../../providers/providers.dart';
import '../shared/widgets/feedback.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';

/// Guided three-step historical import: optional AI conversion, paste/pick
/// data, then preview, mapping, balance mode, and atomic execution.
class MigrationScreen extends ConsumerStatefulWidget {
  const MigrationScreen({super.key});

  @override
  ConsumerState<MigrationScreen> createState() => _MigrationScreenState();
}

enum _InputTab { file, paste }

class _MigrationScreenState extends ConsumerState<MigrationScreen> {
  final TextEditingController _pasteController = TextEditingController();
  final Map<String, TextEditingController> _targetControllers = {};
  final List<TextEditingController> _allTargetControllers = [];

  int _step = 0;
  _InputTab _inputTab = _InputTab.paste;
  bool _promptExpanded = false;
  bool _promptCopied = false;
  bool _parsing = false;
  bool _executing = false;
  bool _skipDuplicates = true;
  bool _errorsExpanded = false;
  bool _warningsExpanded = false;
  ImportBalanceMode _balanceMode = ImportBalanceMode.recalculateFromHistory;

  String? _pickedFileName;
  String? _parseError;
  String? _executeError;
  ImportPreview? _preview;
  ImportResult? _result;

  final Map<String, int?> _walletMappings = {};
  final Map<String, int?> _categoryMappings = {};

  @override
  void dispose() {
    _pasteController.dispose();
    for (final controller in _allTargetControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------------ Helpers

  List<Wallet> get _wallets => ref.read(walletsProvider).value ?? const [];
  List<Category> get _categories =>
      ref.read(categoriesProvider).value ?? const [];
  List<TransactionItem> get _transactions =>
      ref.read(transactionsProvider).value ?? const [];

  List<Wallet> get _existingWallets =>
      _wallets.where((wallet) => wallet.id != null).toList(growable: false);

  List<Category> get _existingCategories => _categories
      .where((category) => category.id != null)
      .toList(growable: false);

  void _goToStep(int step) {
    if (_executing || _parsing) return;
    setState(() => _step = step);
  }

  void _handleBack() {
    if (_step > 0 && _result == null) {
      _goToStep(_step - 1);
      return;
    }
    Navigator.of(context).maybePop();
  }

  Future<void> _copyPrompt() async {
    try {
      await Clipboard.setData(const ClipboardData(text: artaImportAiPrompt));
      if (!mounted) return;
      setState(() => _promptCopied = true);
      showArtaMessage(context, 'Prompt AI tersalin ke clipboard.');
    } catch (error) {
      if (!mounted) return;
      showArtaMessage(context, 'Gagal menyalin prompt.');
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (!mounted) return;
      if (text == null || text.trim().isEmpty) {
        showArtaMessage(context, 'Clipboard tidak berisi teks.');
        return;
      }
      setState(() {
        _pasteController.text = text;
        _pickedFileName = null;
        _parseError = null;
      });
    } catch (_) {
      if (!mounted) return;
      showArtaMessage(context, 'Clipboard tidak dapat dibaca.');
    }
  }

  Future<void> _pickFile() async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Pilih file JSON atau CSV',
        type: FileType.custom,
        allowedExtensions: const ['json', 'csv', 'txt'],
      );
      if (!mounted || files.isEmpty) return;
      final file = files.first;
      String content;
      try {
        final bytes = await file.readAsBytes();
        content = utf8.decode(bytes, allowMalformed: true);
      } catch (_) {
        final path = file.path;
        if (path == null) rethrow;
        content = await File(path).readAsString();
      }
      if (!mounted) return;
      setState(() {
        _pasteController.text = content;
        _pickedFileName = file.name;
        _parseError = null;
      });
      await _parseInput();
    } catch (error) {
      if (!mounted) return;
      setState(
        () =>
            _parseError = 'Gagal membaca file: ${friendlyErrorMessage(error)}',
      );
    }
  }

  Future<void> _parseInput() async {
    final text = _pasteController.text.trim();
    if (text.isEmpty) {
      setState(
        () => _parseError =
            'Masukkan data JSON atau CSV terlebih dahulu, atau pilih file.',
      );
      return;
    }
    setState(() {
      _parsing = true;
      _parseError = null;
    });
    try {
      final service = MigrationImportService(ref.read(appDatabaseProvider));
      final preview = await service.parseAndPreview(
        text,
        existingWallets: _wallets,
        existingCategories: _categories,
        existingTransactions: _transactions,
      );
      if (!mounted) return;
      _resetDraftState(preview);
      setState(() {
        _preview = preview;
        _parsing = false;
        _step = 2;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _parseError = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _parseError = friendlyErrorMessage(error);
      });
    }
  }

  void _resetDraftState(ImportPreview preview) {
    _walletMappings.clear();
    _categoryMappings.clear();
    _errorsExpanded = false;
    _warningsExpanded = false;
    _executeError = null;
    _result = null;
    _skipDuplicates = true;
    _balanceMode = ImportBalanceMode.recalculateFromHistory;
    for (final controller in _allTargetControllers) {
      controller.dispose();
    }
    _allTargetControllers.clear();
    _targetControllers.clear();
    for (final draft in preview.wallets) {
      final controller = TextEditingController(
        text: draft.currentBalance?.toString() ?? '',
      );
      _targetControllers[draft.name] = controller;
      _allTargetControllers.add(controller);
    }
  }

  Future<void> _executeImport() async {
    final preview = _preview;
    if (preview == null || _executing) return;
    final toImport = _skipDuplicates ? preview.uniqueCount : preview.validCount;
    if (toImport <= 0) {
      showArtaMessage(context, 'Tidak ada transaksi baru untuk diimpor.');
      return;
    }
    setState(() {
      _executing = true;
      _executeError = null;
    });
    try {
      final overrides = <String, int?>{};
      if (_balanceMode == ImportBalanceMode.syncToCurrentBalance) {
        for (final draft in preview.wallets) {
          final text = _targetControllers[draft.name]?.text.trim() ?? '';
          if (text.isNotEmpty) overrides[draft.name] = parseRupiah(text);
        }
      }
      final service = MigrationImportService(ref.read(appDatabaseProvider));
      final result = await service.executeImport(
        preview: preview,
        balanceMode: _balanceMode,
        walletTargets: Map.of(_walletMappings),
        categoryTargets: Map.of(_categoryMappings),
        currentBalanceOverrides: overrides,
        skipDuplicates: _skipDuplicates,
      );
      await _refreshData();
      if (!mounted) return;
      setState(() {
        _executing = false;
        _result = result;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _executing = false;
        _executeError = friendlyErrorMessage(error);
      });
    }
  }

  Future<void> _refreshData() async {
    try {
      await ref.read(transactionsProvider.notifier).reload();
    } catch (_) {
      ref.invalidate(transactionsProvider);
    }
    try {
      await ref.read(walletsProvider.notifier).reload();
    } catch (_) {
      ref.invalidate(walletsProvider);
    }
    try {
      await ref.read(categoriesProvider.notifier).reload();
    } catch (_) {
      ref.invalidate(categoriesProvider);
    }
  }

  // ------------------------------------------------------------------- Build

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.offWhiteSheet,
      body: Column(
        children: [
          _MigrationHeader(
            topInset: topInset,
            onBack: _handleBack,
            showSteps: _result == null,
            step: _step,
          ),
          Expanded(
            child: _result != null
                ? _CompletionView(
                    result: _result!,
                    onDone: () => Navigator.of(context).pop(true),
                  )
                : _buildStepBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBody() {
    switch (_step) {
      case 0:
        return _buildStepOne();
      case 1:
        return _buildStepTwo();
      default:
        return _buildStepThree();
    }
  }

  Widget _buildStepOne() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              AppSpacing.sectionGap,
              AppSpacing.pageX,
              AppSpacing.sectionGap,
            ),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.softMint,
                            borderRadius: BorderRadius.circular(
                              AppRadii.iconBox,
                            ),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Konversi dengan AI (Opsional)',
                                style: AppTypography.headlineSmall,
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Langkah 1 dari 3',
                                style: AppTypography.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.cardPad),
                    Text(
                      'Punya catatan di spreadsheet, buku kas, atau aplikasi '
                      'lain? Salin prompt di bawah ke AI chat favoritmu, '
                      'tempel catatanmu, lalu masukkan hasil JSON-nya di '
                      'langkah berikutnya.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.mutedText,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.cardPad),
                    PrimaryPillButton(
                      label: _promptCopied
                          ? 'Prompt Tersalin'
                          : 'Salin Prompt AI',
                      icon: _promptCopied
                          ? Icons.check_rounded
                          : Icons.copy_rounded,
                      onTap: _copyPrompt,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Center(
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => _promptExpanded = !_promptExpanded),
                        icon: Icon(
                          _promptExpanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _promptExpanded
                              ? 'Sembunyikan prompt'
                              : 'Lihat isi prompt',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                        ),
                      ),
                    ),
                    if (_promptExpanded) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: const BoxDecoration(
                          color: AppColors.offWhiteSheet,
                          borderRadius: AppRadii.baseRadius,
                        ),
                        child: SelectableText(
                          artaImportAiPrompt,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.deepHeading,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sudah punya file backup?',
                      style: AppTypography.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'File JSON arta_import_v1 dan CSV hasil ekspor Arta '
                      'bisa langsung dimasukkan tanpa AI.',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _BottomActionBar(
          children: [
            PrimaryPillButton(
              label: 'Lanjut ke Masukkan Data',
              icon: Icons.arrow_forward_rounded,
              onTap: () => _goToStep(1),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepTwo() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              AppSpacing.sectionGap,
              AppSpacing.pageX,
              AppSpacing.sectionGap,
            ),
            children: [
              Text('Masukkan Data', style: AppTypography.headlineSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Langkah 2 dari 3 — pilih file .json / .csv atau tempel JSON '
                'hasil konversi AI.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: AppSpacing.cardPad),
              _InputTabSwitch(
                selected: _inputTab,
                onChanged: (tab) => setState(() => _inputTab = tab),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_inputTab == _InputTab.file)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.softMint,
                              borderRadius: BorderRadius.circular(
                                AppRadii.iconBox,
                              ),
                            ),
                            child: const Icon(
                              Icons.upload_file_rounded,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pilih File (.json / .csv)',
                                  style: AppTypography.titleMedium,
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Didukung: JSON arta_import_v1 & CSV Arta',
                                  style: AppTypography.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (_pickedFileName != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          decoration: const BoxDecoration(
                            color: AppColors.softMint,
                            borderRadius: AppRadii.baseRadius,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.description_rounded,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  _pickedFileName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.labelLarge.copyWith(
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.cardPad),
                      PrimaryPillButton(
                        label: 'Pilih File',
                        icon: Icons.folder_open_rounded,
                        busy: _parsing,
                        onTap: _executing ? null : _pickFile,
                      ),
                    ],
                  ),
                )
              else
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Tempel JSON',
                              style: AppTypography.titleMedium,
                            ),
                          ),
                          Text(
                            'arta_import_v1 / CSV',
                            style: AppTypography.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        key: const ValueKey('migration-paste-input'),
                        controller: _pasteController,
                        minLines: 7,
                        maxLines: 11,
                        keyboardType: TextInputType.multiline,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.deepHeading,
                          height: 1.5,
                        ),
                        decoration: InputDecoration(
                          hintText: '{ "format": "arta_import_v1", ... }',
                          hintStyle: AppTypography.bodySmall.copyWith(
                            color: AppColors.outline,
                          ),
                          filled: true,
                          fillColor: AppColors.offWhiteSheet,
                          contentPadding: const EdgeInsets.all(AppSpacing.md),
                          border: const OutlineInputBorder(
                            borderRadius: AppRadii.baseRadius,
                            borderSide: BorderSide(
                              color: AppColors.outlineVariant,
                            ),
                          ),
                          enabledBorder: const OutlineInputBorder(
                            borderRadius: AppRadii.baseRadius,
                            borderSide: BorderSide(
                              color: AppColors.outlineVariant,
                            ),
                          ),
                          focusedBorder: const OutlineInputBorder(
                            borderRadius: AppRadii.baseRadius,
                            borderSide: BorderSide(
                              color: AppColors.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _executing
                                  ? null
                                  : _pasteFromClipboard,
                              icon: const Icon(
                                Icons.content_paste_rounded,
                                size: 18,
                              ),
                              label: const Text('Tempel dari Clipboard'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.outlineVariant,
                                ),
                                minimumSize: const Size.fromHeight(46),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: AppRadii.fullRadius,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (_parseError != null) ...[
                const SizedBox(height: AppSpacing.md),
                _InlineNotice(
                  icon: Icons.error_outline_rounded,
                  message: _parseError!,
                  tone: _NoticeTone.error,
                ),
              ],
            ],
          ),
        ),
        _BottomActionBar(
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _parsing ? null : () => _goToStep(0),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      minimumSize: const Size.fromHeight(50),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.fullRadius,
                      ),
                    ),
                    child: const Text('Kembali'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: PrimaryPillButton(
                    label: 'Pratinjau Data',
                    icon: Icons.visibility_rounded,
                    busy: _parsing,
                    onTap: _executing ? null : _parseInput,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepThree() {
    final preview = _preview;
    if (preview == null) return const SizedBox.shrink();
    final toImport = _skipDuplicates ? preview.uniqueCount : preview.validCount;
    final earliest = preview.earliest;
    final latest = preview.latest;
    final walletNames = preview.wallets.map((w) => w.name).join(', ');
    final categoryNames = preview.categories.map((c) => c.name).join(', ');
    final canImport = preview.validCount > 0 && toImport > 0 && !_executing;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              AppSpacing.sectionGap,
              AppSpacing.pageX,
              AppSpacing.sectionGap,
            ),
            children: [
              const Text(
                'Pratinjau & Konfirmasi',
                style: AppTypography.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Langkah 3 dari 3 — periksa data sebelum disimpan ke buku kas.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: AppSpacing.cardPad),
              _SummaryCard(
                preview: preview,
                earliest: earliest,
                latest: latest,
                walletNames: walletNames,
                categoryNames: categoryNames,
                skipDuplicates: _skipDuplicates,
                onSkipDuplicatesChanged: (value) =>
                    setState(() => _skipDuplicates = value),
              ),
              if (preview.aiWarnings.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _ExpandableNotice(
                  icon: Icons.info_outline_rounded,
                  title: 'Peringatan AI (${preview.aiWarnings.length})',
                  expanded: _warningsExpanded,
                  onTap: () =>
                      setState(() => _warningsExpanded = !_warningsExpanded),
                  tone: _NoticeTone.warning,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final warning in preview.aiWarnings)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '• $warning',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.deepHeading,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (preview.errors.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _ExpandableNotice(
                  icon: Icons.warning_amber_rounded,
                  title:
                      'Baris dilewati (${preview.errors.length}) — data lain '
                      'tetap diimpor',
                  expanded: _errorsExpanded,
                  onTap: () =>
                      setState(() => _errorsExpanded = !_errorsExpanded),
                  tone: _NoticeTone.error,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final error in preview.errors)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '• ${error.label}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.deepHeading,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (preview.newWallets.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.cardPad),
                const Text('Dompet Baru', style: AppTypography.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Buat dompet baru atau petakan ke dompet yang sudah ada.',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final draft in preview.newWallets) ...[
                  _WalletMappingCard(
                    draft: draft,
                    existingWallets: _existingWallets,
                    selectedId: _walletMappings[draft.name],
                    onSelected: (id) =>
                        setState(() => _walletMappings[draft.name] = id),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
              if (preview.newCategories.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                const Text('Kategori Baru', style: AppTypography.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Buat kategori baru atau petakan ke kategori yang sudah ada.',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final draft in preview.newCategories) ...[
                  _CategoryMappingCard(
                    draft: draft,
                    existingCategories: _existingCategories,
                    selectedId:
                        _categoryMappings[importCategoryKey(
                          draft.type,
                          draft.name,
                        )],
                    onSelected: (id) => setState(
                      () =>
                          _categoryMappings[importCategoryKey(
                                draft.type,
                                draft.name,
                              )] =
                              id,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
              const SizedBox(height: AppSpacing.cardPad),
              const Text(
                'Cara Menyesuaikan Saldo',
                style: AppTypography.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final mode in ImportBalanceMode.values) ...[
                _BalanceModeCard(
                  mode: mode,
                  selected: _balanceMode == mode,
                  onTap: () => setState(() => _balanceMode = mode),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              if (_balanceMode == ImportBalanceMode.syncToCurrentBalance &&
                  preview.wallets.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Saldo Akhir Nyata per Dompet',
                        style: AppTypography.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Isi saldo yang benar-benar ada saat ini. Selisihnya '
                        'dicatat sebagai penyesuaian tanpa mengganggu grafik '
                        'pengeluaran. Kosongkan jika tidak ingin disesuaikan.',
                        style: AppTypography.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      for (final draft in preview.wallets)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      draft.name,
                                      style: AppTypography.titleMedium,
                                    ),
                                    Text(
                                      draft.isNew
                                          ? 'Dompet baru'
                                          : 'Dompet yang sudah ada',
                                      style: AppTypography.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 140,
                                child: TextField(
                                  key: ValueKey(
                                    'migration-target-${draft.name}',
                                  ),
                                  controller: _targetControllers[draft.name],
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.right,
                                  inputFormatters: const [
                                    RupiahInputFormatter(),
                                  ],
                                  style: AppTypography.moneySmall,
                                  decoration: InputDecoration(
                                    hintText: '0',
                                    hintStyle: AppTypography.moneySmall
                                        .copyWith(color: AppColors.outline),
                                    prefixText: 'Rp ',
                                    prefixStyle: AppTypography.bodySmall
                                        .copyWith(color: AppColors.mutedText),
                                    isDense: true,
                                    filled: true,
                                    fillColor: AppColors.offWhiteSheet,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                    border: const OutlineInputBorder(
                                      borderRadius: AppRadii.baseRadius,
                                      borderSide: BorderSide(
                                        color: AppColors.outlineVariant,
                                      ),
                                    ),
                                    enabledBorder: const OutlineInputBorder(
                                      borderRadius: AppRadii.baseRadius,
                                      borderSide: BorderSide(
                                        color: AppColors.outlineVariant,
                                      ),
                                    ),
                                    focusedBorder: const OutlineInputBorder(
                                      borderRadius: AppRadii.baseRadius,
                                      borderSide: BorderSide(
                                        color: AppColors.primary,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (_executeError != null) ...[
                const SizedBox(height: AppSpacing.md),
                _InlineNotice(
                  icon: Icons.error_outline_rounded,
                  message: _executeError!,
                  tone: _NoticeTone.error,
                ),
              ],
            ],
          ),
        ),
        _BottomActionBar(
          children: [
            if (preview.validCount == 0)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  'Tidak ada transaksi valid yang bisa diimpor.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.expenseText,
                  ),
                ),
              )
            else if (toImport == 0)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  'Semua transaksi sudah pernah diimpor. Matikan "Lewati '
                  'duplikat" untuk tetap menambahkannya.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall,
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _executing ? null : () => _goToStep(1),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      minimumSize: const Size.fromHeight(50),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.fullRadius,
                      ),
                    ),
                    child: const Text('Kembali'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: PrimaryPillButton(
                    label: 'Impor $toImport Transaksi',
                    icon: Icons.download_done_rounded,
                    busy: _executing,
                    onTap: canImport ? _executeImport : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Header & scaffolding
// -----------------------------------------------------------------------------

class _MigrationHeader extends StatelessWidget {
  const _MigrationHeader({
    required this.topInset,
    required this.onBack,
    required this.showSteps,
    required this.step,
  });

  final double topInset;
  final VoidCallback onBack;
  final bool showSteps;
  final int step;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageX,
        topInset + AppSpacing.md,
        AppSpacing.pageX,
        AppSpacing.sectionGap,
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
              ArtaPressable(
                pressedScale: 0.93,
                haptic: ArtaHaptic.lightImpact,
                child: Material(
                  color: const Color(0x1FFFFFFF),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onBack,
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.arrow_back_rounded,
                        color: AppColors.pureWhite,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Migrasi Riwayat',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 26 / 20,
                        letterSpacing: -0.3,
                        color: AppColors.pureWhite,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Pindahkan catatan lamamu ke Arta',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        height: 16 / 12,
                        color: Color(0xD9FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showSteps) ...[
            const SizedBox(height: AppSpacing.cardPad),
            Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _StepPill(index: i, active: step >= i),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({required this.index, required this.active});

  final int index;
  final bool active;

  static const labels = ['1. AI', '2. Data', '3. Pratinjau'];

  @override
  Widget build(BuildContext context) {
    final current = index;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: active ? const Color(0x33FFFFFF) : const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        labels[current],
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.labelSmall.copyWith(
          color: active ? AppColors.pureWhite : const Color(0x99FFFFFF),
        ),
      ),
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({required this.children});

  final List<Widget> children;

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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _InputTabSwitch extends StatelessWidget {
  const _InputTabSwitch({required this.selected, required this.onChanged});

  final _InputTab selected;
  final ValueChanged<_InputTab> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget item(_InputTab tab, IconData icon, String label) {
      final active = selected == tab;
      return Expanded(
        child: ArtaPressable(
          pressedScale: 0.96,
          haptic: ArtaHaptic.selectionClick,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(tab),
            child: AnimatedContainer(
              duration: AppMotion.fast,
              curve: AppMotion.easeFast,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: active ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active ? AppColors.pureWhite : AppColors.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: AppTypography.labelLarge.copyWith(
                      color: active ? AppColors.pureWhite : AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.fullRadius,
        boxShadow: AppShadows.ambient,
      ),
      child: Row(
        children: [
          item(_InputTab.file, Icons.attach_file_rounded, 'Pilih File'),
          item(_InputTab.paste, Icons.content_paste_rounded, 'Tempel JSON'),
        ],
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({
    required this.icon,
    required this.message,
    required this.tone,
  });

  final IconData icon;
  final String message;
  final _NoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final background = switch (tone) {
      _NoticeTone.error => AppColors.expenseTint,
      _NoticeTone.warning => AppColors.reimburseTint,
    };
    final foreground = switch (tone) {
      _NoticeTone.error => AppColors.expenseText,
      _NoticeTone.warning => AppColors.reimburseText,
    };
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.baseRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

enum _NoticeTone { error, warning }

class _ExpandableNotice extends StatelessWidget {
  const _ExpandableNotice({
    required this.icon,
    required this.title,
    required this.expanded,
    required this.onTap,
    required this.tone,
    required this.child,
  });

  final IconData icon;
  final String title;
  final bool expanded;
  final VoidCallback onTap;
  final _NoticeTone tone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final background = switch (tone) {
      _NoticeTone.error => AppColors.expenseTint,
      _NoticeTone.warning => AppColors.reimburseTint,
    };
    final foreground = switch (tone) {
      _NoticeTone.error => AppColors.expenseText,
      _NoticeTone.warning => AppColors.reimburseText,
    };
    return ArtaPressable(
      pressedScale: 0.98,
      haptic: ArtaHaptic.selectionClick,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedSize(
          duration: AppMotion.fast,
          curve: AppMotion.easeOutSmooth,
          alignment: Alignment.topCenter,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: background,
              borderRadius: AppRadii.baseRadius,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: foreground),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        title,
                        style: AppTypography.labelLarge.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: foreground,
                    ),
                  ],
                ),
                if (expanded) ...[const SizedBox(height: AppSpacing.sm), child],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.preview,
    required this.earliest,
    required this.latest,
    required this.walletNames,
    required this.categoryNames,
    required this.skipDuplicates,
    required this.onSkipDuplicatesChanged,
  });

  final ImportPreview preview;
  final DateTime? earliest;
  final DateTime? latest;
  final String walletNames;
  final String categoryNames;
  final bool skipDuplicates;
  final ValueChanged<bool> onSkipDuplicatesChanged;

  @override
  Widget build(BuildContext context) {
    final range = earliest == null || latest == null
        ? '-'
        : '${formatShortDate(earliest!)} – ${formatShortDate(latest!)}';
    final formatLabel = preview.format == ImportFormat.artaImportJson
        ? 'JSON arta_import_v1'
        : 'CSV Arta';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(AppRadii.iconBox),
                ),
                child: const Icon(
                  Icons.fact_check_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Text(
                  'Ringkasan Impor',
                  style: AppTypography.titleMedium,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  formatLabel,
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.cardPad),
          _SummaryRow(
            label: 'Transaksi valid',
            value: '${preview.validCount}',
            emphasize: true,
          ),
          _SummaryRow(label: 'Rentang tanggal', value: range),
          _SummaryRow(
            label: 'Duplikat terdeteksi',
            value: '${preview.duplicateCount}',
          ),
          if (preview.wallets.isNotEmpty)
            _SummaryRow(
              label: 'Dompet (${preview.wallets.length})',
              value: walletNames,
            ),
          if (preview.categories.isNotEmpty)
            _SummaryRow(
              label: 'Kategori (${preview.categories.length})',
              value: categoryNames,
            ),
          if (preview.errors.isNotEmpty)
            _SummaryRow(
              label: 'Baris dilewati',
              value: '${preview.errors.length}',
            ),
          if (preview.duplicateCount > 0) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Divider(height: 1, color: AppColors.outlineVariant),
            ),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Lewati duplikat', style: AppTypography.titleMedium),
                      SizedBox(height: 2),
                      Text(
                        'Transaksi yang sudah ada tidak diimpor ulang.',
                        style: AppTypography.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: skipDuplicates,
                  activeThumbColor: AppColors.primary,
                  onChanged: onSkipDuplicatesChanged,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 136,
            child: Text(label, style: AppTypography.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: emphasize
                  ? AppTypography.moneySmall.copyWith(
                      color: AppColors.deepHeading,
                    )
                  : AppTypography.bodyMedium.copyWith(
                      color: AppColors.deepHeading,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MappingChoiceChip extends StatelessWidget {
  const _MappingChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ArtaPressable(
      pressedScale: 0.96,
      haptic: ArtaHaptic.selectionClick,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.easeFast,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.offWhiteSheet,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: selected ? AppColors.pureWhite : AppColors.deepHeading,
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletMappingCard extends StatelessWidget {
  const _WalletMappingCard({
    required this.draft,
    required this.existingWallets,
    required this.selectedId,
    required this.onSelected,
  });

  final ImportWalletDraft draft;
  final List<Wallet> existingWallets;
  final int? selectedId;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        boxShadow: AppShadows.ambient,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(draft.name, style: AppTypography.titleMedium),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  draft.group.label,
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (draft.openingBalance != null || draft.currentBalance != null) ...[
            const SizedBox(height: 4),
            PrivateAmountText(
              [
                if (draft.openingBalance != null)
                  'Saldo awal ${formatRupiah(draft.openingBalance!)}',
                if (draft.currentBalance != null)
                  'Saldo akhir ${formatRupiah(draft.currentBalance!)}',
              ].join(' • '),
              hiddenText: [
                if (draft.openingBalance != null) 'Saldo awal $maskedRupiah',
                if (draft.currentBalance != null) 'Saldo akhir $maskedRupiah',
              ].join(' • '),
              style: AppTypography.bodySmall,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _MappingChoiceChip(
                key: ValueKey('migration-wallet-auto-${draft.name}'),
                label: 'Buat baru',
                selected: selectedId == null,
                onTap: () => onSelected(null),
              ),
              for (final wallet in existingWallets)
                if (wallet.id != null)
                  _MappingChoiceChip(
                    key: ValueKey(
                      'migration-wallet-map-${draft.name}-${wallet.id}',
                    ),
                    label: wallet.name,
                    selected: selectedId == wallet.id,
                    onTap: () => onSelected(wallet.id),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryMappingCard extends StatelessWidget {
  const _CategoryMappingCard({
    required this.draft,
    required this.existingCategories,
    required this.selectedId,
    required this.onSelected,
  });

  final ImportCategoryDraft draft;
  final List<Category> existingCategories;
  final int? selectedId;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final candidates = existingCategories
        .where((category) => category.type == draft.type)
        .toList(growable: false);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        boxShadow: AppShadows.ambient,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(draft.name, style: AppTypography.titleMedium),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  draft.type == CategoryType.income
                      ? 'Pemasukan'
                      : 'Pengeluaran',
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _MappingChoiceChip(
                key: ValueKey(
                  'migration-category-auto-${draft.type.name}-${draft.name}',
                ),
                label: 'Buat baru',
                selected: selectedId == null,
                onTap: () => onSelected(null),
              ),
              for (final category in candidates)
                if (category.id != null)
                  _MappingChoiceChip(
                    key: ValueKey(
                      'migration-category-map-${draft.name}-${category.id}',
                    ),
                    label: category.name,
                    selected: selectedId == category.id,
                    onTap: () => onSelected(category.id),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceModeCard extends StatelessWidget {
  const _BalanceModeCard({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final ImportBalanceMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ArtaPressable(
      pressedScale: 0.96,
      haptic: ArtaHaptic.selectionClick,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          key: ValueKey('migration-mode-${mode.name}'),
          duration: AppMotion.fast,
          curve: AppMotion.easeFast,
          padding: const EdgeInsets.all(AppSpacing.cardPad),
          decoration: BoxDecoration(
            color: selected ? AppColors.softMint : AppColors.pureWhite,
            borderRadius: AppRadii.cardRadius,
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected ? null : AppShadows.ambient,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 20,
                height: 20,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? AppColors.primary : Colors.transparent,
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.outline,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: AppColors.pureWhite,
                      )
                    : null,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(mode.label, style: AppTypography.titleMedium),
                    const SizedBox(height: 2),
                    Text(mode.description, style: AppTypography.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompletionView extends StatelessWidget {
  const _CompletionView({required this.result, required this.onDone});

  final ImportResult result;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              AppSpacing.sectionGap,
              AppSpacing.pageX,
              AppSpacing.sectionGap,
            ),
            children: [
              AppCard(
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.softMint,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: AppColors.primary,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.cardPad),
                    const Text(
                      'Impor Berhasil',
                      style: AppTypography.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${result.insertedCount} transaksi sudah masuk ke buku '
                      'kasmu.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.sectionGap),
                    _CompletionRow(
                      icon: Icons.receipt_long_rounded,
                      label: 'Transaksi diimpor',
                      value: '${result.insertedCount}',
                    ),
                    if (result.skippedDuplicateCount > 0)
                      _CompletionRow(
                        icon: Icons.content_copy_rounded,
                        label: 'Duplikat dilewati',
                        value: '${result.skippedDuplicateCount}',
                      ),
                    if (result.createdWalletCount > 0)
                      _CompletionRow(
                        icon: Icons.account_balance_wallet_rounded,
                        label: 'Dompet baru',
                        value: '${result.createdWalletCount}',
                      ),
                    if (result.createdCategoryCount > 0)
                      _CompletionRow(
                        icon: Icons.category_rounded,
                        label: 'Kategori baru',
                        value: '${result.createdCategoryCount}',
                      ),
                    if (result.adjustmentCount > 0)
                      _CompletionRow(
                        icon: Icons.tune_rounded,
                        label: 'Penyesuaian saldo',
                        value: '${result.adjustmentCount}',
                      ),
                    if (result.skippedErrorCount > 0)
                      _CompletionRow(
                        icon: Icons.warning_amber_rounded,
                        label: 'Baris dilewati',
                        value: '${result.skippedErrorCount}',
                      ),
                  ],
                ),
              ),
              if (result.batchId != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Kamu bisa membatalkan impor terakhir kapan saja dari menu '
                  'halaman Dompet.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall,
                ),
              ],
            ],
          ),
        ),
        _BottomActionBar(
          children: [
            PrimaryPillButton(
              label: 'Selesai',
              icon: Icons.check_rounded,
              onTap: onDone,
            ),
          ],
        ),
      ],
    );
  }
}

class _CompletionRow extends StatelessWidget {
  const _CompletionRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(label, style: AppTypography.bodyMedium)),
          Text(
            value,
            style: AppTypography.moneySmall.copyWith(
              color: AppColors.deepHeading,
            ),
          ),
        ],
      ),
    );
  }
}
