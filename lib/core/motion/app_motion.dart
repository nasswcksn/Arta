import 'package:material_ui/material_ui.dart';

/// Shared, restrained motion tokens for Arta.
///
/// Motion is intentionally quiet: short durations, soft deceleration, and a
/// hard cap on staggered entrances. Every helper in this file checks
/// [disableAnimations] (backed by `MediaQuery.disableAnimationsOf`) so users
/// with reduced motion enabled get instant state changes instead of movement.
abstract final class AppMotion {
  /// Primary deceleration curve for balances, tabs, and size changes.
  static const Curve easeOutSmooth = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Emphasized deceleration for sheets and modals.
  static const Curve easeEmphasized = Cubic(0.16, 1.0, 0.3, 1.0);

  /// Fast curve for micro-interactions such as presses and chips.
  static const Curve easeFast = Curves.easeOutCubic;

  /// Tactile press feedback.
  static const Duration press = Duration(milliseconds: 110);

  /// Micro transitions and chips.
  static const Duration fast = Duration(milliseconds: 180);

  /// Standard transitions (tabs, highlight glide, sheets content).
  static const Duration standard = Duration(milliseconds: 280);

  /// Emphasized sheet/modal transitions.
  static const Duration emphasized = Duration(milliseconds: 360);

  /// Amount tween duration.
  static const Duration amount = Duration(milliseconds: 320);

  /// Per-item delay for [ArtaStaggerEntrance].
  static const Duration staggerStep = Duration(milliseconds: 40);

  /// Indices at or above this render immediately with no entrance animation.
  static const int staggerMaxIndex = 6;

  /// Whether animations should be bypassed for the current [context].
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// Returns [duration], or [Duration.zero] when reduced motion is requested.
  static Duration resolve(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}
