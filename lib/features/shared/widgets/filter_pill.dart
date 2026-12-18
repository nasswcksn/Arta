import 'package:material_ui/material_ui.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/theme.dart';

enum FilterPillVariant { home, history }

/// Rounded filter chip with an optional semantic color dot.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
    this.variant = FilterPillVariant.home,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;
  final FilterPillVariant variant;

  @override
  Widget build(BuildContext context) {
    final isHome = variant == FilterPillVariant.home;
    final background = selected
        ? (isHome ? AppColors.pureWhite : AppColors.primary)
        : AppColors.pureWhite;
    final foreground = selected
        ? (isHome ? AppColors.deepHeading : AppColors.pureWhite)
        : (isHome ? AppColors.mutedText : AppColors.deepHeading);
    final shadows = selected || !isHome
        ? AppShadows.ambient
        : const <BoxShadow>[];

    return ArtaPressable(
      pressedScale: 0.96,
      haptic: ArtaHaptic.selectionClick,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.easeFast,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(999),
            boxShadow: shadows,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppTypography.labelLarge.copyWith(color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
