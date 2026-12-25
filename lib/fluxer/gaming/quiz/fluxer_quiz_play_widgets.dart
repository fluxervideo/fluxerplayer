// FluxerPlayer: las piezas de la pantalla de preguntas de Fluxer Quiz: el
// tiempo, por qué pregunta va, la cruceta y los recuadros.

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../fluxer_strings.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_widgets.dart';

/// El borde con un poco de luz de los recuadros de la partida.
BoxDecoration quizGlow({Color? color, Color? fill, double strength = 0.5, double radius = 18, double width = 2}) {
  final glow = color ?? AppColorScheme.accent;
  return BoxDecoration(
    color: fill ?? AppColorScheme.surface,
    borderRadius: AppRadius.circular(radius),
    border: Border.all(color: glow.withValues(alpha: strength), width: width),
    boxShadow: [BoxShadow(color: glow.withValues(alpha: strength * 0.35), blurRadius: 14)],
  );
}

/// El tiempo que queda, en un aro que se vacía.
class QuizCountdown extends StatelessWidget {
  const QuizCountdown({super.key, required this.left, required this.limit, required this.size});

  /// De 1 a 0.
  final ValueListenable<double> left;
  final Duration limit;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: RepaintBoundary(
          child: ValueListenableBuilder(
            valueListenable: left,
            builder: (context, left, _) {
              final seconds = (left * limit.inMilliseconds / 1000).ceil();
              return CustomPaint(
                painter: _RingPainter(
                  left,
                  left < 0.25 ? QuizColors.wrong : AppColorScheme.accent,
                  AppColorScheme.onBackground.withValues(alpha: 0.12),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$seconds', style: quizText(size * 0.36).copyWith(fontWeight: FontWeight.w800, height: 1)),
                      Text(FluxerStrings.of(context).quizSeconds(seconds), style: quizText(size * 0.125, bold: true).copyWith(height: 1.2)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.left, this.color, this.track);

  final double left;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.095;
    final rect = (Offset.zero & size).deflate(stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * pi, false, paint..color = track);
    if (left <= 0) return;
    final sweep = 2 * pi * left;
    // La luz, más ancha y suave por debajo.
    canvas.drawArc(
      rect,
      -pi / 2,
      -sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.5
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.25),
    );
    canvas.drawArc(
      rect,
      -pi / 2,
      -sweep,
      false,
      paint
        ..color = Colors.white
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color.lerp(color, Colors.black, 0.15)!, Color.lerp(color, Colors.white, 0.35)!],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.left != left || old.color != color || old.track != track;
}

/// «Pregunta 3 de 10» y una raya por pregunta: hechas, la de ahora y las que
/// quedan.
class QuizProgress extends StatelessWidget {
  const QuizProgress({super.key, required this.number, required this.total, required this.fontSize});

  final int number, total;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    final on = AppColorScheme.onBackground;
    final gap = total > 20 ? 2.0 : total > 12 ? 4.0 : 6.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        Text(FluxerStrings.of(context).quizQuestion(number, total), style: quizText(fontSize, bold: true)),
        ExcludeSemantics(
          child: Row(
            spacing: gap,
            children: [
              for (var i = 1; i <= total; i++)
                Expanded(
                  child: Container(
                    height: i == number ? 8 : 6,
                    decoration: BoxDecoration(
                      color: i == number ? on : i < number ? accent : on.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: i == number ? [BoxShadow(color: accent, blurRadius: 8, spreadRadius: 1)] : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// La cruceta del centro; [marked] es la dirección encendida.
class QuizDpad extends StatelessWidget {
  const QuizDpad({super.key, this.marked, required this.size, this.sides = false});

  /// Solo izquierda y derecha, que entonces son la 0 y la 1.
  final bool sides;

  final int? marked;
  final double size;

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onSurface;
    const arrows = [
      (Alignment(0, -0.85), Icons.keyboard_arrow_up_rounded),
      (Alignment(-0.85, 0), Icons.keyboard_arrow_left_rounded),
      (Alignment(0.85, 0), Icons.keyboard_arrow_right_rounded),
      (Alignment(0, 0.85), Icons.keyboard_arrow_down_rounded),
    ];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [AppColorScheme.surface, Color.lerp(AppColorScheme.surface, on, 0.14)!]),
          border: Border.all(color: on.withValues(alpha: 0.3), width: size * 0.03),
        ),
        child: Stack(
          children: [
            for (final (i, (at, icon)) in (sides ? arrows.sublist(1, 3) : arrows).indexed)
              Align(
                alignment: at,
                child: Icon(icon, size: size * 0.38, color: marked == i ? AppColorScheme.accent : on.withValues(alpha: 0.85)),
              ),
          ],
        ),
      ),
    );
  }
}

/// El icono de las preguntas que hace la app; null, una del Hub.
IconData? quizKindIcon(QuizKind? kind) => switch (kind) {
      null => null,
      QuizKind.theme => Icons.music_note_rounded,
      QuizKind.image => Icons.image_outlined,
      QuizKind.pixels || QuizKind.tiles => Icons.image_search_rounded,
      QuizKind.episode => Icons.live_tv_rounded,
      QuizKind.synopsis => Icons.menu_book_rounded,
      QuizKind.first => Icons.calendar_month_rounded,
      QuizKind.common => Icons.people_alt_outlined,
      QuizKind.character => Icons.theater_comedy_outlined,
      QuizKind.fact => Icons.rule_rounded,
      QuizKind.mine => Icons.history_rounded,
      QuizKind.absent => Icons.person_off_outlined,
      QuizKind.year || QuizKind.started => Icons.calendar_month_rounded,
      QuizKind.director => Icons.movie_creation_outlined,
      QuizKind.cast => Icons.theater_comedy_outlined,
    };

/// El recuadro de una imagen según su forma ([shape], ancho entre alto; null si
/// aún no se sabe): apaisado si es apaisada, de pie si es un póster.
Size quizImageSize(double? shape, {required bool phone}) {
  final a = (shape ?? 2 / 3).clamp(0.5, 2.4);
  final (width, height) = phone ? (320.0, 220.0) : a > 1 ? (336.0, 280.0) : (240.0, 320.0);
  return a > width / height ? Size(width, width / a) : Size(height * a, height);
}

/// Una portada que se va viendo mejor según pasa el tiempo: en cuadros cada vez
/// más pequeños ([pixels]) o destapándose a trozos.
class QuizHiddenCover extends StatelessWidget {
  const QuizHiddenCover({super.key, required this.image, required this.left, required this.pixels, required this.seed});

  final ImageProvider image;

  /// De 1 a 0.
  final ValueListenable<double> left;
  final bool pixels;

  /// Para que los trozos no salten de sitio al repintar.
  final int seed;

  /// Cuadros de ancho en cada momento.
  static const _widths = [6, 9, 13, 19, 28, 42, 70];
  static const _columns = 4, _rows = 6;

  @override
  Widget build(BuildContext context) {
    if (pixels) {
      return ValueListenableBuilder(
        valueListenable: left,
        builder: (_, left, _) => Image(
          image: ResizeImage(image, width: _widths[((1 - left) * _widths.length).floor().clamp(0, _widths.length - 1)]),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.none,
          gaplessPlayback: true,
        ),
      );
    }
    final order = [for (var i = 0; i < _columns * _rows; i++) i]..shuffle(Random(seed));
    return Stack(
      fit: StackFit.expand,
      children: [
        Image(image: image, fit: BoxFit.cover),
        ValueListenableBuilder(
          valueListenable: left,
          builder: (_, left, _) {
            // Uno ya destapado al empezar; al acabar el tiempo quedan unos pocos.
            final open = {...order.take(1 + ((1 - left) * order.length * 0.8).floor())};
            return Column(
              children: [
                for (var y = 0; y < _rows; y++)
                  Expanded(
                    child: Row(
                      children: [
                        for (var x = 0; x < _columns; x++)
                          Expanded(
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 250),
                              opacity: open.contains(y * _columns + x) ? 0 : 1,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColorScheme.surface,
                                  border: Border.all(color: AppColorScheme.accent.withValues(alpha: 0.25), width: 0.5),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Que se vea que está sonando: un altavoz y barras que se mueven.
class QuizSound extends StatefulWidget {
  const QuizSound({super.key, required this.width, required this.height, required this.playing});

  final double width, height;
  final bool playing;

  @override
  State<QuizSound> createState() => _QuizSoundState();
}

class _QuizSoundState extends State<QuizSound> with SingleTickerProviderStateMixin {
  late final _moving = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _moving.repeat();
  }

  @override
  void didUpdateWidget(QuizSound old) {
    super.didUpdateWidget(old);
    if (widget.playing != old.playing) widget.playing ? _moving.repeat() : _moving.stop();
  }

  @override
  void dispose() {
    _moving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        width: widget.width,
        height: widget.height,
        decoration: quizGlow(),
        clipBehavior: Clip.antiAlias,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _WavePainter(_moving, AppColorScheme.accent),
            child: Center(
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColorScheme.surface,
                  border: Border.all(color: AppColorScheme.accent, width: 3),
                ),
                child: Icon(Icons.volume_up_rounded, size: 42, color: AppColorScheme.onSurface),
              ),
            ),
          ),
        ),
      );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.time, this.color) : super(repaint: time);

  final Animation<double> time;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 9.0;
    final bars = (size.width - 16) ~/ step;
    final paint = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < bars; i++) {
      final x = (size.width - (bars - 1) * step) / 2 + i * step;
      // Más altas hacia el centro, y cada una a su ritmo.
      final near = sin(pi * (i + 0.5) / bars);
      final beat = 0.55 + 0.45 * sin(2 * pi * (time.value * (1 + i % 3) + i * 0.37));
      final half = max(2.0, size.height * 0.4 * near * beat);
      paint.color = color.withValues(alpha: 0.35 + 0.65 * near);
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color;
}
