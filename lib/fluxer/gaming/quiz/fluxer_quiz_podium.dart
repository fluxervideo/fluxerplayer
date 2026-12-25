// FluxerPlayer: el podio de la clasificación de Fluxer Quiz, dibujado entero
// por la app para que se adapte a cualquier pantalla.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../ui/widgets/offline_aware_image.dart';
import '../../fluxer_strings.dart';
import '../../motion/fluxer_motion.dart';
import '../fluxer_achievement_image.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_widgets.dart';

const _metals = [
  [Color(0xFFFFF0A8), Color(0xFFF2B632), Color(0xFFB87412)],
  [Color(0xFFFFFFFF), Color(0xFFB9BECB), Color(0xFF7C8293)],
  [Color(0xFFFFD2B0), Color(0xFFD98555), Color(0xFF8F4A28)],
];

LinearGradient _metal(int position) =>
    LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _metals[position - 1]);

/// El avatar de alguien de la clasificación; sin él, su inicial.
class QuizAvatar extends StatelessWidget {
  const QuizAvatar(this.row, {super.key, required this.size});

  final QuizRank row;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = ColoredBox(
      color: Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.3), AppColorScheme.background),
      child: Center(
        child: Text(
          row.name.characters.take(1).toString().toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: quizText(size * 0.42, bold: true),
        ),
      ),
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: row.avatarUrl == null
            ? initial
            : OfflineAwareImage(imageUrl: row.avatarUrl!, fit: BoxFit.cover, placeholder: (_, _) => initial, errorWidget: (_, _, _) => initial),
      ),
    );
  }
}

/// La medalla que lleva puesta, en la esquina de su avatar ([child]).
class QuizWornBadge extends StatelessWidget {
  const QuizWornBadge(this.row, {super.key, required this.size, required this.child});

  final QuizRank row;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final badge = row.badge;
    if (badge == null) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -size * 0.12,
          bottom: -size * 0.06,
          child: Tooltip(
            message: badge.name,
            child: Container(
              // Un borde del color del fondo, para que no se mezcle con el avatar.
              padding: EdgeInsets.all(size * 0.04),
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppColorScheme.background),
              child: FluxerMedal(rarity: badge.rarity, imageUrl: badge.imageUrl, frameUrl: badge.frameUrl, size: size * 0.92),
            ),
          ),
        ),
      ],
    );
  }
}

/// Los tres primeros: el segundo a la izquierda y el tercero a la derecha.
class QuizPodium extends StatelessWidget {
  const QuizPodium({super.key, required this.rows, required this.width, required this.height});

  final List<QuizRank> rows;
  final double width, height;

  /// Alto del podio: el 60 % del hueco, sin bajar de lo que se puede leer.
  static double heightFor(double width, double available) =>
      math.min(available, math.max(width < 600 ? 330 : 250, math.min(available, width * 0.95) * 0.6));

  /// Suben de uno en uno: el tercero, el segundo y, al final, el primero.
  @override
  Widget build(BuildContext context) => FluxerOnce(
        delay: const Duration(milliseconds: 200),
        duration: const Duration(milliseconds: 2400),
        curve: Curves.linear,
        builder: (context, animation, _) => AnimatedBuilder(animation: animation, builder: (context, _) => _stage(context, animation.value)),
      );

  static double _part(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

  /// Cuánto ha subido cada puesto, por orden.
  static List<double> _risen(double t) => [
        Curves.easeOutBack.transform(_part(t, 0.5, 0.78)),
        Curves.easeOutBack.transform(_part(t, 0.25, 0.5)),
        Curves.easeOutBack.transform(_part(t, 0, 0.25)),
      ];

  Widget _stage(BuildContext context, double t) {
    final risen = _risen(t);
    final total = math.min(width, height * 1.75);
    final middle = total * 0.36, side = total * 0.32;
    final steps = [height * 0.26, height * 0.18, height * 0.16];
    final k = math.min(height / 560, total / 900);

    // Lo que deja el texto, con la corona del primero: si no, encogería solo él.
    final free = height - steps[0];
    final avatar = math.max(40.0, math.min(side * 0.8, math.min(free * 0.52, (free - 82) / 1.25)));

    Widget place(int position) {
      final column = position == 1 ? middle : side;
      final step = steps[position - 1];
      final row = rows.where((r) => r.position == position).firstOrNull;
      final up = risen[position - 1];
      return Opacity(
        opacity: up.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - up) * (step + 30)),
          child: SizedBox(
        width: column,
        height: height,
        child: Column(
          children: [
            Expanded(
              child: row == null
                  ? const SizedBox.shrink()
                  // Si un texto grande no cabe, se encoge todo junto.
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomCenter,
                      child: _Place(
                        row: row,
                        position: position,
                        width: column,
                        avatar: avatar * const [1.0, 0.86, 0.8][position - 1],
                        k: k,
                        crown: _part(t, 0.78, 1),
                      ),
                    ),
            ),
            SizedBox(
              height: step,
              child: Center(
                child: CustomPaint(
                  size: Size(step * 1.35, step * 0.72),
                  painter: _LaurelPainter(position),
                  child: SizedBox(
                    width: step * 1.35,
                    height: step * 0.72,
                    child: Center(
                      child: ShaderMask(
                        shaderCallback: _metal(position).createShader,
                        child: Text(
                          '$position',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(color: Colors.white, fontSize: step * 0.58, height: 1, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      )));
    }

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _StagePainter(accent: AppColorScheme.accent, background: AppColorScheme.background, side: side, middle: middle, steps: [for (final (i, step) in steps.indexed) step * risen[i]]),
            ),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [place(2), place(1), place(3)]),
        ],
      ),
    );
  }
}

/// Se puede enfocar para recorrerlo con el mando.
class _Place extends StatelessWidget {
  const _Place({required this.row, required this.position, required this.width, required this.avatar, required this.k, required this.crown});

  /// La corona cae la última: de 0 a 1.
  final double crown;

  final QuizRank row;
  final int position;
  final double width, avatar, k;

  @override
  Widget build(BuildContext context) {
    final metal = _metals[position - 1];
    final ring = math.max(3.0, avatar * 0.026);
    final first = position == 1;
    final nameSize = math.max(first ? 16.0 : 14.0, (first ? 29 : 25) * k);
    final title = row.title;
    return Focus(
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return SizedBox(
            width: width,
            child: Padding(
              padding: EdgeInsets.fromLTRB(6, 4, 6, math.max(8, 14 * k)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (first)
                    Padding(
                      padding: EdgeInsets.only(bottom: avatar * 0.03),
                      child: Opacity(
                        opacity: (crown * 3).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, -avatar * 0.6 * (1 - Curves.bounceOut.transform(crown))),
                          child: CustomPaint(size: Size(avatar * 0.34, avatar * 0.22), painter: const _CrownPainter()),
                        ),
                      ),
                    ),
                  QuizWornBadge(
                    row,
                    size: avatar * 0.3,
                    child: Container(
                      padding: EdgeInsets.all(ring),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [...metal, metal.first]),
                        boxShadow: [
                          BoxShadow(color: metal[1].withValues(alpha: focused ? 0.8 : 0.35), blurRadius: avatar * (focused ? 0.2 : 0.12)),
                        ],
                      ),
                      child: QuizAvatar(row, size: avatar - ring * 2),
                    ),
                  ),
                  SizedBox(height: math.max(5, 9 * k)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                    // El propio, marcado, como en la lista.
                    decoration: BoxDecoration(
                      color: row.me ? AppColorScheme.accent.withValues(alpha: 0.4) : null,
                      borderRadius: AppRadius.circular(20),
                      border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent),
                    ),
                    child: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: quizText(nameSize, bold: true)),
                  ),
                  if (title != null)
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: quizText(math.max(11.5, 16 * k)).copyWith(color: metal.first, fontStyle: FontStyle.italic, height: 1.2),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    FluxerStrings.of(context).quizPoints(row.score),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: quizText(math.max(13, (first ? 21 : 19) * k), alpha: 0.9),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Los focos, las chispas y los tres escalones.
class _StagePainter extends CustomPainter {
  const _StagePainter({required this.accent, required this.background, required this.side, required this.middle, required this.steps});

  final Color accent, background;
  final double side, middle;
  final List<double> steps;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final total = side * 2 + middle;

    for (final direction in [-1, 1]) {
      final beam = Path()
        ..moveTo(center + direction * total * 0.1, -20)
        ..lineTo(center + direction * total * 0.2, -20)
        ..lineTo(center + direction * total * 0.54, size.height * 0.9)
        ..lineTo(center + direction * total * 0.2, size.height * 0.9)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.38), accent.withValues(alpha: 0)],
            stops: const [0.02, 0.3, 1],
          ).createShader(beam.getBounds())
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, total * 0.025),
      );
    }

    final random = math.Random(7);
    for (var i = 0; i < 22; i++) {
      final at = Offset(center + (random.nextDouble() - 0.5) * total * 1.05, random.nextDouble() * size.height * 0.6);
      canvas.drawCircle(at, 0.7 + random.nextDouble() * 1.1, Paint()..color = _metals[0][1].withValues(alpha: 0.25 + random.nextDouble() * 0.5));
    }

    final left = center - total / 2;
    _step(canvas, Rect.fromLTRB(left, size.height - steps[1], left + side, size.height));
    _step(canvas, Rect.fromLTRB(left + side + middle, size.height - steps[2], left + total, size.height));
    _step(canvas, Rect.fromLTRB(left + side, size.height - steps[0], left + side + middle, size.height));
  }

  void _step(Canvas canvas, Rect rect) {
    final radius = Radius.circular(math.min(14, rect.height * 0.14));
    final shape = RRect.fromRectAndCorners(rect.deflate(1), topLeft: radius, topRight: radius);
    canvas.drawRRect(
      shape,
      Paint()
        ..color = accent.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 12),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: 0.42), background),
            Color.alphaBlend(accent.withValues(alpha: 0.12), background),
          ],
        ).createShader(rect),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Color.lerp(accent, Colors.white, 0.25)!,
    );
    // El brillo del borde de arriba.
    final top = Rect.fromLTWH(rect.left + rect.width * 0.08, rect.top - 1, rect.width * 0.84, 4);
    canvas.drawRect(
      top,
      Paint()
        ..shader = LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white, Colors.white.withValues(alpha: 0)]).createShader(top)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.accent != accent || old.background != background || old.side != side || old.middle != middle || !listEquals(old.steps, steps);
}

/// Las dos ramas a los lados del número.
class _LaurelPainter extends CustomPainter {
  const _LaurelPainter(this.position);

  final int position;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..shader = _metal(position).createShader(Offset.zero & size);
    final stem = Paint()
      ..shader = paint.shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, size.height * 0.025);
    final center = size.center(Offset.zero);
    final rx = size.width * 0.4, ry = size.height * 0.46;
    final leaf = size.height * 0.2;
    for (final side in [-1.0, 1.0]) {
      Offset at(double angle) => center + Offset(side * rx * math.cos(angle), ry * math.sin(angle));
      // De abajo, junto al número, hacia arriba.
      const from = 1.15, to = -0.85;
      final branch = Path()..moveTo(at(from).dx, at(from).dy);
      for (var i = 1; i <= 16; i++) {
        final p = at(from + (to - from) * i / 16);
        branch.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(branch, stem);
      for (var i = 0; i < 6; i++) {
        final angle = from + (to - from) * (i + 0.6) / 6;
        final point = at(angle);
        final ahead = at(angle - 0.05) - point;
        final heading = math.atan2(ahead.dy, ahead.dx);
        for (final turn in [-0.6, 0.6]) {
          canvas
            ..save()
            ..translate(point.dx, point.dy)
            ..rotate(heading + turn)
            ..drawPath(
              Path()
                ..quadraticBezierTo(leaf * 0.5, -leaf * 0.32, leaf, 0)
                ..quadraticBezierTo(leaf * 0.5, leaf * 0.32, 0, 0),
              Paint()..color = Color.lerp(_metals[position - 1][0], _metals[position - 1][2], (point.dy / size.height).clamp(0, 1))!,
            )
            ..restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LaurelPainter old) => old.position != position;
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * 0.14, h * 0.95)
      ..lineTo(w * 0.05, h * 0.32)
      ..lineTo(w * 0.29, h * 0.58)
      ..lineTo(w * 0.5, h * 0.12)
      ..lineTo(w * 0.71, h * 0.58)
      ..lineTo(w * 0.95, h * 0.32)
      ..lineTo(w * 0.86, h * 0.95)
      ..close();
    final paint = Paint()..shader = _metal(1).createShader(Offset.zero & size);
    canvas
      ..drawPath(
        body,
        Paint()
          ..color = _metals[0][1].withValues(alpha: 0.6)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.2),
      )
      ..drawPath(body, paint);
    for (final (x, y) in [(0.05, 0.27), (0.5, 0.08), (0.95, 0.27)]) {
      canvas.drawCircle(Offset(w * x, h * y), h * 0.085, Paint()..color = _metals[0][0]);
    }
    canvas.drawLine(
      Offset(w * 0.15, h * 0.8),
      Offset(w * 0.85, h * 0.8),
      Paint()
        ..color = _metals[0][2]
        ..strokeWidth = h * 0.05,
    );
  }

  @override
  bool shouldRepaint(_CrownPainter old) => false;
}
