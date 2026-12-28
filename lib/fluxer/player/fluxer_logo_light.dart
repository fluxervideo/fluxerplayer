// FluxerPlayer: el logo mientras carga un vídeo: respira y una luz recorre su
// borde. Con un tema puede llevar su detalle (fluxer_season_logo.dart). En la web, al abrir, el mismo dibujo está en web/index.html.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ui/widgets/offline_aware_image.dart';
import '../intro/fluxer_intro_painter.dart';
import '../motion/fluxer_motion.dart';
import 'fluxer_season_logo.dart';

class FluxerLogoLight extends StatefulWidget {
  const FluxerLogoLight({super.key, required this.size, this.speed = 1, this.season, this.image});

  final double size;
  final double speed;

  /// El detalle del tema. Null: el logo normal.
  final FluxerSeasonLogo? season;

  /// Un logo subido desde el Hub, en lugar del nuestro.
  final String? image;

  @override
  State<FluxerLogoLight> createState() => _FluxerLogoLightState();
}

class _FluxerLogoLightState extends State<FluxerLogoLight> with TickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: _duration)..repeat();
  late final _breath = _turn.drive(_Breath());

  /// Los segundos que lleva, para lo del tema.
  final _clock = ValueNotifier(0.0);
  late final _ticker = createTicker((passed) => _clock.value = passed.inMicroseconds / 1e6);

  // Con las animaciones apagadas, lo del tema se queda quieto; la luz sigue,
  // que es la que dice que está cargando.
  void _move() {
    final moves = widget.season != null && FluxerMotion.on(context);
    if (moves == _ticker.isActive) return;
    if (moves) {
      _ticker.start();
    } else {
      _ticker.stop();
      _clock.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  Duration get _duration => Duration(milliseconds: (1600 / widget.speed).round());

  @override
  void didUpdateWidget(FluxerLogoLight old) {
    super.didUpdateWidget(old);
    _move();
    if (old.speed == widget.speed) return;
    _turn
      ..duration = _duration
      ..repeat();
  }

  @override
  void dispose() {
    _turn.dispose();
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final season = widget.season;
    if (widget.image case final image?) {
      return SizedBox.square(
        dimension: widget.size,
        child: FadeTransition(
          opacity: _breath,
          child: Image(image: offlineAwareImageProvider(image), fit: BoxFit.contain, errorBuilder: (_, _, _) => const CustomPaint(painter: _Logo())),
        ),
      );
    }
    final logo = FadeTransition(
      opacity: _breath,
      child: const RepaintBoundary(child: CustomPaint(painter: _Logo())),
    );
    return SizedBox.square(
      dimension: widget.size,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: season == null
            ? [logo, CustomPaint(painter: _Light(_turn))]
            : [
                RepaintBoundary(child: CustomPaint(painter: _Season(_clock, season.paintBack))),
                ValueListenableBuilder(
                  valueListenable: _clock,
                  builder: (_, t, child) => Transform.scale(scale: season.beat(t), child: child),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(painter: _Fixed((canvas) => FluxerIntroArt.paintShadow(canvas, Colors.black))),
                      logo,
                      CustomPaint(painter: _Fixed(season.paintRest)),
                      CustomPaint(painter: _Light(_turn, season)),
                    ],
                  ),
                ),
                RepaintBoundary(child: CustomPaint(painter: _Season(_clock, season.paintFront))),
              ],
      ),
    );
  }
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

class _Fixed extends CustomPainter {
  const _Fixed(this.draw);

  final void Function(Canvas canvas) draw;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size);
    draw(canvas);
  }

  @override
  bool shouldRepaint(_Fixed old) => old.draw != draw;
}

class _Season extends CustomPainter {
  _Season(this.clock, this.draw) : super(repaint: clock);

  final ValueNotifier<double> clock;
  final void Function(Canvas canvas, double seconds) draw;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size);
    draw(canvas, clock.value);
  }

  @override
  bool shouldRepaint(_Season old) => old.draw != draw;
}

class _Light extends CustomPainter {
  _Light(this.turn, [this.season]) : super(repaint: turn);

  final Animation<double> turn;
  final FluxerSeasonLogo? season;
  var _turns = 0;
  var _last = 0.0;

  static final _edge = FluxerIntroArt.outline.computeMetrics().first;
  static const _share = .08;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size);
    if (turn.value < _last) _turns++;
    _last = turn.value;
    final from = turn.value * _edge.length;
    final to = from + _edge.length * _share;
    final path = _edge.extractPath(from, math.min(to, _edge.length));
    if (to > _edge.length) path.addPath(_edge.extractPath(0, to - _edge.length), Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(path, paint..color = season?.glow(_turns).withValues(alpha: .45) ?? const Color(0x592BE4FF)..strokeWidth = 24)
      ..drawPath(path, paint..color = season?.core ?? const Color(0xFFD8FBFF)..strokeWidth = 9);
  }

  @override
  bool shouldRepaint(_Light old) => old.turn != turn || old.season != season;
}
