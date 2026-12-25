// FluxerPlayer: el logo mientras carga un vídeo: respira y una luz recorre su
// borde. En la web, al abrir, el mismo dibujo está en web/index.html.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../intro/fluxer_intro_painter.dart';

class FluxerLogoLight extends StatefulWidget {
  const FluxerLogoLight({super.key, required this.size, this.speed = 1});

  final double size;
  final double speed;

  @override
  State<FluxerLogoLight> createState() => _FluxerLogoLightState();
}

class _FluxerLogoLightState extends State<FluxerLogoLight> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: _duration)..repeat();
  late final _breath = _turn.drive(_Breath());

  Duration get _duration => Duration(milliseconds: (1600 / widget.speed).round());

  @override
  void didUpdateWidget(FluxerLogoLight old) {
    super.didUpdateWidget(old);
    if (old.speed == widget.speed) return;
    _turn
      ..duration = _duration
      ..repeat();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: _breath,
              child: const RepaintBoundary(child: CustomPaint(painter: _Logo())),
            ),
            CustomPaint(painter: _Light(_turn)),
          ],
        ),
      );
}

class _Breath extends Animatable<double> {
  @override
  double transform(double t) => .75 - .15 * math.cos(t * 2 * math.pi);
}

/// La caja del logo es de 512, con aire alrededor: se ajusta para llenar.
void _fit(Canvas canvas, Size size) {
  canvas
    ..translate(size.width / 2, size.height / 2)
    ..scale(size.shortestSide / 470)
    ..translate(-256, -257);
}

class _Logo extends CustomPainter {
  const _Logo();

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size);
    FluxerIntroArt.paintLogo(canvas);
  }

  @override
  bool shouldRepaint(_Logo old) => false;
}

class _Light extends CustomPainter {
  _Light(this.turn) : super(repaint: turn);

  final Animation<double> turn;

  static final _edge = FluxerIntroArt.outline.computeMetrics().first;
  static const _share = .08;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size);
    final from = turn.value * _edge.length;
    final to = from + _edge.length * _share;
    final path = _edge.extractPath(from, math.min(to, _edge.length));
    if (to > _edge.length) path.addPath(_edge.extractPath(0, to - _edge.length), Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(path, paint..color = const Color(0x592BE4FF)..strokeWidth = 24)
      ..drawPath(path, paint..color = const Color(0xFFD8FBFF)..strokeWidth = 9);
  }

  @override
  bool shouldRepaint(_Light old) => old.turn != turn;
}
