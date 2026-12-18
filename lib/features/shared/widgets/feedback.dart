import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';

/// Bottom clearance that keeps floating snackbars above the glass nav bar.
double artaSnackBarBottomGap(BuildContext context) {
  return MediaQuery.paddingOf(context).bottom + AppSpacing.navClearance;
}

/// Shows a floating dark snackbar above the navigation bar.
void showArtaSnackBar(
  BuildContext context, {
  required Widget content,
  Duration duration = const Duration(seconds: 3),
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.deepHeading,
      elevation: 12,
      margin: EdgeInsets.fromLTRB(16, 0, 16, artaSnackBarBottomGap(context)),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.baseRadius),
      content: content,
    ),
  );
}

/// Convenience wrapper for a plain text snackbar message.
void showArtaMessage(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
}) {
  showArtaSnackBar(
    context,
    duration: duration,
    content: Text(
      message,
      style: AppTypography.bodyMedium.copyWith(color: AppColors.pureWhite),
    ),
  );
}

/// Mint-colored inline action used inside custom snackbar content.
class SnackActionButton extends StatelessWidget {
  const SnackActionButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFFA7F3D0),
        textStyle: AppTypography.labelLarge,
        minimumSize: const Size(48, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label),
    );
  }
}

/// Styled confirmation dialog returning `true` when confirmed.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Hapus',
  String cancelLabel = 'Batal',
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: Text(
          message,
          style: AppTypography.bodyMedium.copyWith(color: AppColors.mutedText),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.mutedText,
              minimumSize: const Size(64, 40),
            ),
            child: Text(cancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: destructive
                  ? AppColors.expenseText
                  : AppColors.primary,
              minimumSize: const Size(64, 40),
            ),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
