// FluxerPlayer: las piezas de la pantalla de preguntas de Fluxer Quiz: el
// tiempo, por qué pregunta va, la cruceta y los recuadros.

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../fluxer_strings.dart';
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
  const QuizDpad({super.key, this.marked, required this.size});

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
            for (final (i, (at, icon)) in arrows.indexed)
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
