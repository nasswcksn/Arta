import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';

/// Haptic style used by [ArtaPressable].
enum ArtaHaptic {
  /// Primary buttons, FAB, Quick Log, numpad keys.
  lightImpact,

  /// Chips, tabs, and lightweight card selections.
  selectionClick,

  /// No haptic feedback.
  none,
}

/// Wraps an interactive target with a subtle press-down scale and haptic tick.
///
/// Only primary interactive elements should use this widget — static cards,
/// plain text links, and containers stay still. It listens to raw pointer
/// events so an inner `InkWell` / `GestureDetector` keeps owning the tap
/// callback; this avoids double-firing and keeps hit-testing unchanged.
class ArtaPressable extends StatefulWidget {
  const ArtaPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.96,
    this.haptic = ArtaHaptic.lightImpact,
  });

  final Widget child;

  /// When false, the press scale and haptic are skipped.
  final bool enabled;

  /// Scale applied while the pointer is down (`0.96` cards/CTA, `0.93` keys,
  /// `0.92` FAB).
  final double pressedScale;

  final ArtaHaptic haptic;

  @override
  State<ArtaPressable> createState() => _ArtaPressableState();
}

class _ArtaPressableState extends State<ArtaPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !widget.enabled) return;
    setState(() => _pressed = value);
  }

  void _fireHaptic() {
    if (!widget.enabled) return;
    switch (widget.haptic) {
      case ArtaHaptic.lightImpact:
        HapticFeedback.lightImpact();
      case ArtaHaptic.selectionClick:
        HapticFeedback.selectionClick();
      case ArtaHaptic.none:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        _setPressed(true);
        _fireHaptic();
      },
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && !reduced ? widget.pressedScale : 1.0,
        duration: reduced ? Duration.zero : AppMotion.press,
        curve: AppMotion.easeFast,
        child: widget.child,
      ),
    );
  }
}
