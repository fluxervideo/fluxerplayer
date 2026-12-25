// FluxerPlayer: el dibujo animado del asistente que enseña a ordenar Inicio en
// este aparato: con el mando, con el ratón o con el dedo.

import 'package:flutter/material.dart';

import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';

enum FluxerDemoDevice { tv, mouse, touch }

class FluxerHomeDemo extends StatefulWidget {
  const FluxerHomeDemo({super.key, this.device});

  final FluxerDemoDevice? device;

  static FluxerDemoDevice get current => PlatformDetection.isTV
      ? FluxerDemoDevice.tv
      : PlatformDetection.useMobileUi
          ? FluxerDemoDevice.touch
          : FluxerDemoDevice.mouse;

  @override
  State<FluxerHomeDemo> createState() => _FluxerHomeDemoState();
}

class _FluxerHomeDemoState extends State<FluxerHomeDemo> with SingleTickerProviderStateMixin {
  // Tres partes: abrirlo, mover una fila y ocultar otra.
  late final _time = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sin animaciones en el aparato, quieto en la segunda parte.
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 0.55;
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final device = widget.device ?? FluxerHomeDemo.current;
    final steps = switch (device) {
      FluxerDemoDevice.tv => [s.demoTvHold, s.demoTvMove, s.demoTvHide],
      FluxerDemoDevice.mouse => [s.demoMouseHold, s.demoMouseMove, s.demoHide],
      FluxerDemoDevice.touch => [s.demoTouchHold, s.demoTouchMove, s.demoHide],
    };
    return AnimatedBuilder(
      animation: _time,
      builder: (context, _) {
        final part = (_time.value * 3).floor().clamp(0, 2);
        final t = (_time.value * 3 - part).clamp(0.0, 1.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: ExcludeSemantics(
                    child: CustomPaint(painter: _DemoPainter(device, part, t), size: Size.infinite),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Siempre el mismo alto, aunque una frase ocupe dos líneas.
            SizedBox(
              height: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 10,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Color(0xFFD9263D), shape: BoxShape.circle),
                    child: Text('${part + 1}', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                  ),
                  Flexible(
                    child: Text(
                      steps[part],
                      maxLines: 2,
                      style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.25, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DemoPainter extends CustomPainter {
  _DemoPainter(this.device, this.part, this.t);

  final FluxerDemoDevice device;
  final int part;

  /// Por dónde va esta parte, de 0 a 1.
  final double t;

  static const _colors = [Color(0xFFE2A93B), Color(0xFF1E6FD9), Color(0xFFC23A72), Color(0xFF178A72)];

  double _ease(double from, double to) => Curves.easeInOut.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 160;
    final fill = Paint();
    RRect box(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x * u, y * u, w * u, h * u), Radius.circular(r * u));
    canvas.save();
    canvas.clipRRect(box(0, 0, 160, 100, 5));
    canvas.drawRRect(box(0, 0, 160, 100, 5), fill..color = const Color(0xFF0B1530));

    // Al lado, el mando; sin él, las filas llenan el dibujo.
    const rowH = 22.0, x = 10.0;
    final w = device == FluxerDemoDevice.tv ? 108.0 : 140.0;
    double yOf(double place) => 7 + place * rowH;
    // En la segunda parte, la tercera fila sube a la primera.
    final moved = part == 0 ? 0.0 : part == 1 ? _ease(0.3, 0.75) : 1.0;
    final hidden = part == 2 ? _ease(0.55, 0.7) : 0.0;
    final holding = part == 1 && t > 0.18 && t < 0.88;
    final places = [0 + (moved * 2).clamp(0.0, 1.0) * 0.5 + ((moved * 2 - 1).clamp(0.0, 1.0)) * 0.5, 1 + moved, 2 - moved * 2, 3.0];
    void row(int i) {
      final y = yOf(places[i]);
      final lifted = i == 2 && holding;
      final off = i == 1 ? hidden : 0.0;
      canvas.drawRRect(
        box(x - (lifted ? 1.5 : 0), y, w + (lifted ? 3 : 0), rowH - 3, 3),
        fill..color = lifted ? const Color(0xFFD9263D) : const Color(0xFF1B2747),
      );
      for (var line = 0; line < 3; line++) {
        canvas.drawRect(Rect.fromLTWH((x + 4) * u, (y + 6 + line * 3) * u, 6 * u, 1 * u), fill..color = Colors.white70);
      }
      for (var c = 0; c < (w - 30) ~/ 15; c++) {
        canvas.drawRRect(box(x + 15 + c * 15, y + 3, 12, rowH - 9, 1.5), fill..color = _colors[i].withValues(alpha: 1 - off * 0.8));
      }
      _eye(canvas, Offset((x + w - 9) * u, (y + rowH / 2 - 1.5) * u), u, crossed: off > 0.5);
    }

    for (final i in const [0, 1, 3, 2]) {
      row(i);
    }
    // Dónde se está tocando.
    final third = Offset((x + 40) * u, (yOf(places[2]) + 10) * u);
    final eye = Offset((x + w - 9) * u, (yOf(places[1]) + 9.5) * u);
    final hand = part < 2 ? third : Offset.lerp(third, eye, _ease(0.1, 0.45))!;
    final pressed = switch (part) { 0 => t > 0.35, 1 => holding, _ => t > 0.5 && t < 0.72 };
    switch (device) {
      case FluxerDemoDevice.tv:
        final target = part < 2 || t < 0.3
            ? box(x - 1.5, yOf(places[part == 2 ? 1 : 2]) - 1, w + 3, rowH - 1, 4)
            : box(x + w - 16, yOf(places[1]) + 2, 14, 15, 3);
        canvas.drawRRect(
          target,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 * u
            ..color = Colors.white,
        );
        _remote(canvas, u, pressed);
      case FluxerDemoDevice.mouse:
        if (part == 0 && pressed) _menu(canvas, u, hand);
        _pointer(canvas, hand, u, pressed);
      case FluxerDemoDevice.touch:
        if (pressed) canvas.drawCircle(hand, (7 + (part == 0 ? _ease(0.35, 0.9) * 7 : 3)) * u, fill..color = Colors.white30);
        canvas.drawCircle(hand, (pressed ? 5 : 6) * u, fill..color = Colors.white.withValues(alpha: 0.9));
    }
    canvas.restore();
  }

  void _eye(Canvas canvas, Offset at, double u, {required bool crossed}) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1 * u
      ..strokeCap = StrokeCap.round
      ..color = crossed ? const Color(0xFFFF5A6E) : Colors.white70;
    canvas.drawOval(Rect.fromCenter(center: at, width: 10 * u, height: 6 * u), line);
    canvas.drawCircle(at, 1.4 * u, line);
    if (crossed) canvas.drawLine(at + Offset(-5 * u, 4 * u), at + Offset(5 * u, -4 * u), line);
  }

  void _pointer(Canvas canvas, Offset at, double u, bool pressed) {
    final path = Path()
      ..moveTo(at.dx, at.dy)
      ..relativeLineTo(0, 13 * u)
      ..relativeLineTo(3.4 * u, -3 * u)
      ..relativeLineTo(5.6 * u, -0.6 * u)
      ..close();
    if (pressed) canvas.drawCircle(at, 5 * u, Paint()..color = Colors.white30);
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  /// El menú del botón derecho.
  void _menu(Canvas canvas, double u, Offset at) {
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(at.dx + 11 * u, at.dy + 2 * u, 40 * u, 16 * u), Radius.circular(2 * u));
    canvas.drawRRect(rect, Paint()..color = Colors.white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(at.dx + 14 * u, at.dy + 8 * u, 30 * u, 3 * u), Radius.circular(1.5 * u)),
      Paint()..color = const Color(0xFFD9263D),
    );
  }

  /// El mando, con la tecla que se pulsa encendida.
  void _remote(Canvas canvas, double u, bool pressed) {
    final fill = Paint()..color = const Color(0xFF2B375C);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(127 * u, 8 * u, 26 * u, 84 * u), Radius.circular(9 * u)), fill);
    final center = Offset(140 * u, 32 * u);
    canvas.drawCircle(center, 10.5 * u, fill..color = const Color(0xFF101A38));
    const red = Color(0xFFD9263D);
    final up = part == 1 && t > 0.3 && t < 0.75;
    final right = part == 2 && t > 0.12 && t < 0.42;
    final ok = pressed && !up;
    canvas.drawCircle(center, 4.6 * u, fill..color = ok ? red : Colors.white70);
    void key(Offset offset, bool on) => canvas.drawCircle(center + offset * u, 1.7 * u, fill..color = on ? red : Colors.white54);
    key(const Offset(0, -7.6), up);
    key(const Offset(0, 7.6), false);
    key(const Offset(-7.6, 0), false);
    key(const Offset(7.6, 0), right);
    for (var i = 0; i < 6; i++) {
      canvas.drawCircle(Offset((134 + (i % 2) * 12) * u, (54 + (i ~/ 2) * 11) * u), 2.6 * u, fill..color = const Color(0xFF101A38));
    }
  }

  @override
  bool shouldRepaint(_DemoPainter old) => old.t != t || old.part != part || old.device != device;
}
