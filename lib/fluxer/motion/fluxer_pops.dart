// FluxerPlayer: el corazón late al marcar un favorito y la marca de visto se
// dibuja, en la ficha y en las carátulas.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'fluxer_motion.dart';

final _beat = TweenSequence<double>([
  TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.7), weight: 16),
  TweenSequenceItem(tween: Tween(begin: 0.7, end: 1.4).chain(CurveTween(curve: Curves.easeOut)), weight: 28),
  TweenSequenceItem(tween: Tween(begin: 1.4, end: 0.92).chain(CurveTween(curve: Curves.easeInOut)), weight: 24),
  TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.0), weight: 32),
]);

/// El icono de un botón: se anima al pasar [active] a true, y solo si es el
/// corazón o la marca de visto.
class FluxerIconPop extends StatefulWidget {
  const FluxerIconPop({super.key, required this.icon, required this.active, required this.child});

  final IconData? icon;
  final bool active;
  final Widget child;

  @override
  State<FluxerIconPop> createState() => _FluxerIconPopState();
}

class _FluxerIconPopState extends State<FluxerIconPop> with SingleTickerProviderStateMixin {
  AnimationController? _pop;

  static bool _heart(IconData? icon) => icon == Icons.favorite || icon == Icons.favorite_rounded;
  static bool _check(IconData? icon) => icon == Icons.check_circle || icon == Icons.check_circle_outline;

  @override
  void didUpdateWidget(FluxerIconPop old) {
    super.didUpdateWidget(old);
    final same = (_heart(old.icon) && _heart(widget.icon)) || (_check(old.icon) && _check(widget.icon));
    if (!same || old.active || !widget.active || !FluxerMotion.on(context)) return;
    (_pop ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 650))).forward(from: 0);
  }

  @override
  void dispose() {
    _pop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_heart(widget.icon) && !_check(widget.icon)) return widget.child;
    return FluxerPop(animation: _pop, heart: _heart(widget.icon), child: widget.child);
  }
}

/// Una pegatina de la carátula: con [play], entra animada.
class FluxerBadgePop extends StatelessWidget {
  const FluxerBadgePop({super.key, required this.play, required this.heart, required this.child});

  final bool play;
  final bool heart;
  final Widget child;

  @override
  Widget build(BuildContext context) => !play
      ? child
      : FluxerOnce(
          delay: const Duration(milliseconds: 120),
          duration: const Duration(milliseconds: 650),
          curve: Curves.linear,
          builder: (_, animation, child) => FluxerPop(animation: animation, heart: heart, child: child!),
          child: child,
        );
}

class FluxerPop extends StatelessWidget {
  const FluxerPop({super.key, required this.animation, required this.heart, required this.child});

  final Animation<double>? animation;
  final bool heart;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation ?? kAlwaysCompleteAnimation,
        builder: (_, child) {
          final t = animation?.value ?? 1;
          final going = t > 0 && t < 1;
          return CustomPaint(
            foregroundPainter: going ? _Sparks(t, heart ? const Color(0xFFFF6B7E) : const Color(0xFF55D98B)) : null,
            child: Transform.scale(
              scale: heart && going ? _beat.transform(t) : 1,
              // El tic aparece de izquierda a derecha, como al escribirlo.
              child: ClipRect(
                clipper: heart || !going ? const _Wipe(1) : _Wipe(Curves.easeInOut.transform((t / 0.7).clamp(0.0, 1.0))),
                clipBehavior: heart || !going ? Clip.none : Clip.hardEdge,
                child: child,
              ),
            ),
          );
        },
        child: child,
      );
}

class _Wipe extends CustomClipper<Rect> {
  const _Wipe(this.part);

  final double part;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * part, size.height);

  @override
  bool shouldReclip(_Wipe old) => old.part != part;
}

class _Sparks extends CustomPainter {
  const _Sparks(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final part = ((t - 0.18) / 0.7).clamp(0.0, 1.0);
    if (part <= 0 || part >= 1) return;
    final out = Curves.easeOut.transform(part);
    final radius = size.shortestSide / 2;
    final paint = Paint()
      ..color = color.withValues(alpha: 1 - part)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.5, radius * 0.13);
    final center = size.center(Offset.zero);
    for (var i = 0; i < 8; i++) {
      final way = Offset.fromDirection(i * math.pi / 4 - math.pi / 8);
      canvas.drawLine(center + way * radius * (0.8 + out * 0.6), center + way * radius * (0.95 + out * 0.95), paint);
    }
  }

  @override
  bool shouldRepaint(_Sparks old) => old.t != t || old.color != color;
}
