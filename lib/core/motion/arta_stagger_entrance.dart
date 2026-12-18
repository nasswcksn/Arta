import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';

/// Subtle vertical fade + slide used for list/card entrances.
///
/// The animation runs once per [State] lifetime (initial mount or whenever the
/// parent gives this widget a new key, e.g. on a filter or month change) and
/// never re-triggers on rebuilds while scrolling.
///
/// [index] is capped at [AppMotion.staggerMaxIndex]: items at index 6 and
/// beyond render immediately with zero delay/animation.
class ArtaStaggerEntrance extends StatefulWidget {
  const ArtaStaggerEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 12,
  });

  final Widget child;
  final int index;
  final double offsetY;

  @override
  State<ArtaStaggerEntrance> createState() => _ArtaStaggerEntranceState();
}

class _ArtaStaggerEntranceState extends State<ArtaStaggerEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _curve;
  bool _started = false;
  bool _skip = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: AppMotion.fast);
    _curve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 1.0, curve: AppMotion.easeOutSmooth),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final index = widget.index;
    if (AppMotion.reduced(context) || index >= AppMotion.staggerMaxIndex) {
      _skip = true;
      _controller.value = 1;
      return;
    }
    final delay = AppMotion.staggerStep * index;
    _controller.duration = AppMotion.fast + delay;
    // Use an interval so the first `delay` portion stays at rest.
    final total = _controller.duration!.inMilliseconds;
    final delayMs = delay.inMilliseconds;
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delayMs == 0 ? 0 : delayMs / total,
        1,
        curve: AppMotion.easeOutSmooth,
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_skip) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final value = _curve.value;
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1 - value)),
            child: child,
          ),
        );
      },
    );
  }
}
