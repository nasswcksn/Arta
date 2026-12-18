import 'package:material_ui/material_ui.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/theme.dart';

/// Centered 40×4 grab handle at the top of modal sheets.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.outlineVariant,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Shared off-white bottom-sheet surface with top-rounded corners and a soft
/// upward shadow. Callers supply their own padding/content.
class AppSheetSurface extends StatelessWidget {
  const AppSheetSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.offWhiteSheet,
        borderRadius: AppRadii.sheetRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2E0D3B2E),
            blurRadius: 40,
            offset: Offset(0, -12),
          ),
        ],
      ),
      padding: padding,
      child: child,
    );
  }
}

/// Round white icon button with a subtle ambient shadow (close, more, etc.).
class SheetIconButton extends StatelessWidget {
  const SheetIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 36,
    this.iconSize = 18,
    this.color = AppColors.deepHeading,
    this.background = AppColors.pureWhite,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: background,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shadowColor: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: iconSize, color: color),
        ),
      ),
    );
    final decorated = DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x140D3B2E),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: button,
    );
    if (tooltip == null) return decorated;
    return Tooltip(message: tooltip!, child: decorated);
  }
}

/// Opens a modal sheet using Arta's keyboard-aware container with an
/// origin-anchored bottom transition: scale + slide from `Alignment.bottomCenter`
/// on [AppMotion.easeEmphasized] while the scrim fades in.
Future<T?> showArtaBottomSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final reduceMotion = AppMotion.reduced(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppColors.deepHeading.withValues(alpha: 0.38),
    transitionDuration: reduceMotion ? Duration.zero : AppMotion.emphasized,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final media = MediaQuery.of(dialogContext);
      final bottomInset = media.viewInsets.bottom;
      // The outer padding already lifts the sheet above the keyboard, so the
      // sheet content should not add the inset a second time.
      final sheetMedia = media.removeViewInsets(removeBottom: true);
      return MediaQuery(
        data: sheetMedia,
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _ArtaSheetTransition(
                animation: animation,
                reduceMotion: reduceMotion,
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _ArtaSheetTransition extends StatelessWidget {
  const _ArtaSheetTransition({
    required this.animation,
    required this.reduceMotion,
    required this.child,
  });

  final Animation<double> animation;
  final bool reduceMotion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.easeEmphasized,
      reverseCurve: AppMotion.easeFast,
    );
    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.7, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );
    final scale = Tween<double>(begin: 0.94, end: 1.0).animate(curved);
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(curved);
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: slide,
        child: ScaleTransition(
          alignment: Alignment.bottomCenter,
          scale: scale,
          child: child,
        ),
      ),
    );
  }
}

/// Full-width pill-shaped primary button used in sheets and cards.
class PrimaryPillButton extends StatelessWidget {
  const PrimaryPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return ArtaPressable(
      enabled: enabled,
      pressedScale: 0.96,
      haptic: ArtaHaptic.lightImpact,
      child: Material(
        color: enabled ? AppColors.primary : AppColors.outlineVariant,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: 50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.pureWhite,
                    ),
                  )
                else if (icon != null)
                  Icon(
                    icon,
                    size: 18,
                    color: enabled ? AppColors.pureWhite : AppColors.mutedText,
                  ),
                if (busy || icon != null) const SizedBox(width: 8),
                Text(
                  label,
                  style: AppTypography.labelLarge.copyWith(
                    color: enabled ? AppColors.pureWhite : AppColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Standard white rounded card used across the off-white sheet.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.cardPad),
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: margin,
      padding: padding,
      decoration: const BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        boxShadow: AppShadows.ambient,
      ),
      child: child,
    );
  }
}

/// Compact empty/placeholder state inside a card or page section.
class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.card = true,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.softMint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.mutedText, size: 24),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: AppTypography.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: AppTypography.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
    if (!card) return content;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Center(child: content),
    );
  }
}
