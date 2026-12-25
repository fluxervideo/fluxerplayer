import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../fluxer/motion/fluxer_motion.dart'; // FLUXER:

class _ShimmerScope extends InheritedWidget {
  const _ShimmerScope({required super.child});

  @override
  bool updateShouldNotify(_ShimmerScope oldWidget) => false;
}

/// Shimmer / breathing opacity wrapper for skeleton placeholder UI elements.
///
/// A screen usually wraps its whole skeleton, and the pieces it is built from
/// wrap themselves so they still breathe when used alone. Nesting two of these
/// multiplies their opacities and lets the two animations drift apart, so the
/// inner one passes its child straight through.
class SkeletonShimmer extends StatelessWidget {
  final Widget child;

  const SkeletonShimmer({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (context.getInheritedWidgetOfExactType<_ShimmerScope>() != null) {
      return child;
    }
    return _ShimmerScope(child: _ShimmerAnimation(child: child));
  }
}

class _ShimmerAnimation extends StatefulWidget {
  final Widget child;

  const _ShimmerAnimation({required this.child});

  @override
  State<_ShimmerAnimation> createState() => _ShimmerAnimationState();
}

class _ShimmerAnimationState extends State<_ShimmerAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
  }

  // FLUXER: con las animaciones apagadas, quieto.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!FluxerMotion.on(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // FLUXER: una luz cruza todos los huecos a la vez, en vez de parpadear.
    if (!FluxerMotion.on(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => fluxerSweep(_controller.value, 0.22).createShader(rect),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// A standard rounded placeholder box styled for skeleton loading layouts.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double? height;
  final BorderRadiusGeometry? borderRadius;
  final Color? color;

  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? BorderRadius.circular(8);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final baseColor = color ??
        (ThemeRegistry.active.isGlass
            ? Colors.white.withValues(alpha: 0.16)
            : onSurface.withValues(alpha: 0.14));

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: effectiveRadius,
      ),
    );
  }
}
