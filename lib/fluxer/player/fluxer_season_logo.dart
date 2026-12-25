// FluxerPlayer: los logos de carga de cada tema: el de siempre con la luz por
// el borde y un detalle propio. El tema manda solo el nombre; si esta versión
// no lo conoce, sale el normal. Todo va en la caja de 512×512 del logo y puede
// salirse un poco de ella.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../intro/fluxer_intro_painter.dart';

enum FluxerSeasonLogo {
  christmas(Color(0xFF2BE4FF), Color(0xFFD8FBFF)),
  kings(Color(0xFFFFC43A), Color(0xFFFFF3C4)),
  valentine(Color(0xFFFF4F86), Color(0xFFFFD9E6)),
  carnival(Color(0xFFFF4FA3), Color(0xFFFFFFFF)),
  easter(Color(0xFFFFB3D9), Color(0xFFFFFBE0)),
  spring(Color(0xFF7DFF9B), Color(0xFFFFF7C9)),
  santJoan(Color(0xFFFF8A1F), Color(0xFFFFF0B0)),
  summer(Color(0xFFFFD23F), Color(0xFFFFFFFF)),
  halloween(Color(0xFFFF8A1F), Color(0xFFE9FF9A)),
  autumn(Color(0xFFFF9A3C), Color(0xFFFFE9C0));

  const FluxerSeasonLogo(this._glow, this.core);

  final Color _glow;

  /// El centro de la luz.
  final Color core;

  static FluxerSeasonLogo? named(Object? name) => values.asNameMap()[name];

  /// El halo de la luz. En Carnaval cambia de color en cada vuelta.
  Color glow(int turn) => this == carnival
      ? const [Color(0xFFFF4FA3), Color(0xFFFFD23F), Color(0xFF3EF08C), Color(0xFFB07BFF)][turn % 4]
      : _glow;

  /// Cuánto crece el logo: en San Valentín late.
  double beat(double t) => this == valentine ? _keys(t / 1.6 % 1, const [0, .12, .24, .32, .4, 1], const [1, 1.05, 1, 1.03, 1, 1]) : 1;

  /// Lo que va detrás del logo, a los [t] segundos.
  void paintBack(Canvas canvas, double t) {
    final pen = _Pen(canvas);
    switch (this) {
      case christmas:
        pen.fall(t, 12, 4.5, (i, a) {
          if (i % 3 != 0) return pen.circle(0, 0, 8, 0xFFFFFFFF, a);
          pen.stroke('M0 -16V16M-14 -8L14 8M-14 8L14 -8', 0xFFDFF4FF, 4, a);
        });
      case kings:
        const at = [(20.0, 60.0), (480.0, 90.0), (60.0, 250.0), (470.0, 270.0), (20.0, 420.0), (490.0, 430.0), (250.0, 500.0)];
        for (final (i, (x, y)) in at.indexed) {
          final k = _swing(t + i * .4, 1.6);
          pen.at(x, y, scale: .7 * _mix(.8, 1.1, k), () => pen.fill('M0 -16Q2 -2 16 0Q2 2 0 16Q-2 2 -16 0Q-2 -2 0 -16Z', 0xFFFFE39A, _mix(.35, 1, k)));
        }
      case valentine:
        pen
          ..rise(t, 8, 3.2, 150, (i, a) => pen.at(0, 0, scale: 1.5, () => pen.fill(_heart, const [0xFFFF4F86, 0xFFFF9EC0, 0xFFE3174F][i % 3], a)))
          ..stroke('M-6 392L520 100', 0xFFFFD9A8, 13);
      case carnival:
        pen.fall(t, 16, 3.4, (i, a) => pen.fill('M-8 -5H8V5H-8Z', const [0xFFFF4FA3, 0xFFFFD23F, 0xFF3EF08C, 0xFF53B7FF, 0xFFB07BFF][i % 5], a));
      case easter:
        void ear(double x, double y, double angle, double delay, String outer, int color, String inner, int pink) => pen.at(x, y, angle: angle, () {
              final turn = _keys((t + delay) / 3.2 % 1, const [0, .55, .65, .75, 1], const [0, 0, 10, -3, 0]);
              pen.at(0, 20, angle: turn, () => pen.at(0, -20, () {
                    pen
                      ..fill(outer, color)
                      ..fill(inner, pink);
                  }));
            });
        ear(150, 84, -14, 0, 'M-34 20Q-64 -90 -14 -170Q44 -110 34 20Z', 0xFFFFFFFF, 'M-16 10Q-38 -80 -12 -138Q22 -90 16 10Z', 0xFFFFB3CF);
        ear(262, 66, 14, 1.5, 'M-34 20Q-44 -100 14 -170Q64 -90 34 20Z', 0xFFEEF0FF, 'M-16 10Q-22 -90 12 -138Q38 -80 16 10Z', 0xFFFFA3C6);
      case spring:
        pen.fall(t, 6, 5, (i, a) => pen.oval(0, 0, 11, 7, _petals[i % 4], a));
      case santJoan:
        const flames = [(70.0, 470.0, 1.5), (150.0, 500.0, 2.1), (250.0, 508.0, 2.5), (350.0, 500.0, 2.1), (436.0, 470.0, 1.5), (110.0, 500.0, 1.2), (400.0, 500.0, 1.2)];
        for (final (i, (x, y, s)) in flames.indexed) {
          pen.flame(t + i * .13, x, y, s, 'M0 10Q-46 0 -36 -52Q-24 -40 -20 -28Q-24 -84 12 -124Q8 -84 26 -66Q32 -76 30 -90Q56 -40 36 -8Q24 10 0 10Z', _fire);
        }
      case summer:
        pen.at(350, 96, () {
          for (var i = 0; i < 12; i++) {
            pen.at(0, 0, angle: i * 30 + t * 22.5, () => pen.fill('M-15 -122L0 -172L15 -122Z', 0xFFFFB01F));
          }
          pen
            ..circle(0, 0, 108, 0xFFFFCF33)
            ..circle(-10, -10, 84, 0xFFFFE27A, .7);
        });
      case halloween:
        final k = _swing(t, .8);
        for (final (x, side) in const [(66.0, 1.15), (446.0, -1.15)]) {
          pen.at(x, 210, scale: side, scaleY: 1.15, () => pen.at(0, 16, angle: 6 * k, scale: _mix(1, .72, k), scaleY: 1, () => pen.at(0, -16, () {
                pen
                  ..fill(_wing, _purple)
                  ..stroke(_wing, 0xFFA56BF0, 3);
              })));
        }
      case autumn:
        pen.fall(t, 8, 4.4, (i, a) => pen.fill(_leaf, const [0xFFE2571E, 0xFFF2A32B, 0xFFB5391B, 0xFFD98219][i % 4], a));
    }
  }

  /// Lo que se posa en el logo, por debajo de la luz. No se mueve.
  void paintRest(Canvas canvas) {
    if (this != christmas) return;
    _Pen(canvas)
      ..fill('M262 44L424 142Q448 156 452 186Q440 200 430 184Q420 172 408 184Q396 194 384 172Q370 152 354 158Q340 164 330 142Q318 120 302 124Q286 126 280 104Q270 84 252 70Z', 0xFFFFFFFF)
      ..stroke('M448 190Q438 198 430 184Q420 172 408 184Q396 194 384 172Q370 152 354 158Q340 164 330 142Q318 120 302 124Q286 126 280 104', 0xFFBCD9F5, 5);
  }

  /// Lo que va delante, a los [t] segundos.
  void paintFront(Canvas canvas, double t) {
    final pen = _Pen(canvas);
    switch (this) {
      case christmas:
        pen
          ..fill('M78 104Q92 -34 214 -62Q300 -74 330 8Q290 -22 262 -8Q262 20 258 44Z', _red)
          ..fill('M214 -62Q300 -74 330 8Q290 -22 262 -8Q256 -44 214 -62Z', 0xFF8E0A1D, .55)
          ..stroke('M76 112L262 42', 0xFFFFFFFF, 42)
          ..stroke('M80 124L266 54', 0xFFCFE0F5, 10)
          ..circle(332, 20, 26, 0xFFFFFFFF)
          ..stroke('M314 36Q334 50 352 32', 0xFFCFE0F5, 7);
      case kings:
        pen.at(188, 54, angle: -24, () {
          pen
            ..fill('M-104 20L-122 -78L-62 -34L0 -112L62 -34L122 -78L104 20Q0 44 -104 20Z', _gold)
            ..stroke('M-102 8Q0 32 102 8', 0xFFB36A06, 7);
          for (final (x, y, r, color) in const [(-122.0, -82.0, 11.0, 0xFFFFE88A), (122.0, -82.0, 11.0, 0xFFFFE88A), (0.0, -116.0, 13.0, 0xFFFFE88A), (-56.0, -8.0, 12.0, 0xFFFF3B5C), (0.0, -10.0, 15.0, 0xFF21C57A), (56.0, -8.0, 12.0, 0xFF3F8CFF)]) {
            pen.circle(x, y, r, color);
          }
        });
        final k = _swing(t, 1.6), shown = _mix(.35, 1, k);
        pen.at(392, -8, scale: 1.5 * _mix(.8, 1.1, k), () => pen
          ..fill('M10 -8L82 -34L16 12Z', 0xFFFFE39A, .55 * shown)
          ..fill('M0 -34Q4 -5 34 0Q4 5 0 34Q-4 5 -34 0Q-4 -5 0 -34Z', 0xFFFFF6CF, shown));
      case valentine:
        pen
          ..stroke('M-6 392L92 338', 0xFFFFD9A8, 13)
          ..fill('M-14 396L-50 384L-14 352L22 344L58 356L22 378Z', 0xFFFF7AA5)
          ..fill('M-14 396L-30 432L18 434L52 410L60 366L22 378Z', 0xFFD92561)
          ..stroke('M436 146L520 100', 0xFFFFD9A8, 13)
          ..at(524, 92, angle: 62, scale: 2.3, () => pen.fill(_heart, 0xFFFF2E63));
      case carnival:
        pen.at(256, 226, scale: 1.12, () {
          for (final (i, (color, angle)) in const [(0xFF3EF08C, -18.0), (0xFFFFD23F, 2.0), (0xFFFF4FA3, 24.0)].indexed) {
            final turn = _keys((t + 3.2 - i * .15) / 3.2 % 1, const [0, .55, .65, .75, 1], const [0, 0, 10, -3, 0]);
            pen.at(112, -28, angle: angle + turn, () => pen
              ..fill('M0 0Q-34 -70 4 -142Q38 -70 0 0Z', color)
              ..stroke('M0 0Q-2 -70 4 -128', 0xFF000000, 3, .4));
          }
          pen
            ..fill(_mask, _violet)
            ..stroke('M-150 -40Q-80 -62 0 -26Q80 -62 150 -40', 0xFFFFD23F, 8)
            ..fill('M0 -46L14 -24L0 0L-14 -24Z', 0xFFFFD23F);
        });
      case easter:
        for (final (x, y, shell, paint, angle) in const [(118.0, 448.0, 0xFFFFD76A, 0xFFFF7EB0, -12.0), (340.0, 462.0, 0xFF8FE3C0, 0xFFFFFFFF, 12.0), (230.0, 482.0, 0xFFC6A0FF, 0xFFFFE36A, 0.0)]) {
          pen.at(x, y, angle: angle, () => pen
            ..fill('M0 -62C36 -62 50 -8 50 12A50 44 0 0 1 -50 12C-50 -8 -36 -62 0 -62Z', shell)
            ..stroke('M-46 0L-30 -14L-15 0L0 -14L15 0L30 -14L46 0', paint, 9)
            ..stroke('M-42 30Q0 44 42 30', paint, 7));
        }
      case spring:
        const flowers = [(.02, 1.35), (.09, .9), (.16, 1.15), (.3, .95), (.44, 1.1), (.58, .9), (.64, 1.4), (.7, 1.0), (.8, .95), (.92, 1.05)];
        for (final (i, (f, s)) in flowers.indexed) {
          final p = _edge.getTangentForOffset(_edge.length * f)!.position;
          final phase = (t / 3.2 + 1 - f) % 1;
          final open = _keys(phase, const [0, .45, .6, 1], const [.55, 1.05, 1.05, .55]);
          final turn = _keys(phase, const [0, .45, .6, 1], const [-25, 8, 8, -25]);
          pen.at(p.dx, p.dy, scale: s * open, angle: turn, () {
            for (var petal = 0; petal < 5; petal++) {
              pen.at(0, 0, angle: petal * 72, () => pen.oval(0, -15, 9, 14, _petals[i % 4]));
            }
            pen.circle(0, 0, 8, 0xFFFFD23F);
          });
        }
        pen.at(330, 60, angle: 16, scale: 1.25, () {
          final phase = t / 6.4 % 1;
          final x = _keys(phase, const [0, .25, .5, .75, 1], const [0, 60, 120, 50, 0]);
          final y = _keys(phase, const [0, .25, .5, .75, 1], const [0, -50, 10, 40, 0]);
          pen.at(x, y, () {
            pen.at(0, 0, scale: _mix(1, .35, _swing(t, .3)), scaleY: 1, () => pen
              ..fill('M0 0Q-44 -52 -52 -12Q-50 8 0 4Q-40 18 -26 38Q-8 40 0 8Q8 40 26 38Q40 18 0 4Q50 8 52 -12Q44 -52 0 0Z', 0xFFFFB02E)
              ..fill('M0 2Q-24 -24 -32 -10Q-28 2 0 4Q28 2 32 -10Q24 -24 0 2Z', 0xFFFF6A2B));
            pen.stroke('M0 -10V24', 0xFF3A1C10, 6);
          });
        });
      case santJoan:
        pen.rise(t, 10, 2.2, 260, (i, a) => pen.circle(0, 0, 7, i.isOdd ? 0xFFFFD84A : 0xFFFF7A1F, a));
        for (final (i, (x, y, s)) in const [(150.0, 496.0, .95), (232.0, 512.0, 1.15), (318.0, 498.0, .95)].indexed) {
          pen.flame(t + i * .2, x, y, s, 'M0 6Q-34 0 -26 -34Q-14 -26 -12 -20Q-12 -50 6 -72Q8 -44 22 -34Q34 -10 18 2Q10 6 0 6Z', 0xFFFFE27A);
        }
        pen
          ..stroke('M96 520L370 490M110 488L388 522', 0xFF6B3B1C, 22)
          ..stroke('M102 515L364 486', 0xFF9A5A2C, 6);
      case summer:
        pen.at(250, 226, angle: -5, scale: 1.16, () {
          pen.stroke('M-158 -34Q0 -56 158 -34', 0xFF17122A, 16);
          for (final lens in const ['M-146 -34H-18Q-14 48 -78 52Q-142 48 -146 -34Z', 'M146 -34H18Q14 48 78 52Q142 48 146 -34Z']) {
            pen
              ..fill(lens, _lens)
              ..stroke(lens, 0xFF17122A, 12);
          }
          final phase = t / 3.2 % 1;
          final shown = _keys(phase, const [0, .6, .7, .9, 1], const [0, 0, .8, 0, 0]);
          if (shown <= 0) return;
          pen.at(_keys(phase, const [0, .6, .9, 1], const [-50, -50, 70, 70]), 0, () => pen
            ..stroke('M-88 -22L-108 20', 0xFFFFFFFF, 11, shown)
            ..stroke('M76 -22L56 20', 0xFFFFFFFF, 11, shown));
        });
      case halloween:
        final blink = _keys(t / 3.2 % 1, const [0, .9, .95, 1], const [1, 1, .08, 1]);
        pen
          ..at(256, 223, scale: 1, scaleY: blink, () => pen.at(-256, -223, () => pen
            ..fill('M160 216Q196 186 236 232Q196 262 160 216ZM352 216Q316 186 276 232Q316 262 352 216Z', 0xFFFFE14A)
            ..oval(202, 222, 8, 17, 0xFF1B0A2B)
            ..oval(310, 222, 8, 17, 0xFF1B0A2B)))
          ..at(392, 330 + _mix(-70, 20, _swing(t, 3.2)), () => pen
            ..stroke('M0 -196V0', 0xFFD9CFEE, 3)
            ..stroke('M-14 6Q-38 -14 -42 14M-14 14Q-40 6 -40 36M14 6Q38 -14 42 14M14 14Q40 6 40 36', 0xFF20102F, 6)
            ..circle(0, 14, 24.5, 0xFFA56BF0)
            ..circle(0, 14, 21.5, 0xFF20102F)
            ..circle(-8, 12, 5, 0xFFFF8A1F)
            ..circle(8, 12, 5, 0xFFFF8A1F));
      case autumn:
        const leaves = [
          (186.0, 44.0, 2.1, 0xFFE2571E, -30.0), (236.0, 34.0, 1.8, 0xFFF2A32B, 20.0), (140.0, 74.0, 1.6, 0xFFB5391B, -70.0), //
          (292.0, 70.0, 1.35, 0xFFD98219, 60.0), (438.0, 350.0, 1.8, 0xFFE2571E, 120.0), (404.0, 378.0, 1.4, 0xFFF2A32B, 160.0), (92.0, 404.0, 1.6, 0xFFD98219, 210.0),
        ];
        for (final (i, (x, y, s, color, angle)) in leaves.indexed) {
          pen.at(x, y, scale: s, angle: angle + _mix(-7, 7, _swing(t + i * .5, 2.4)), () => pen
            ..fill(_leaf, color)
            ..stroke('M0 26V-20M0 4L14 -6M0 4L-14 -6', 0xFF5A1F08, 2, .55));
        }
    }
  }

  static final _edge = FluxerIntroArt.outline.computeMetrics().first;
}

const _petals = [0xFFFF9EC7, 0xFFFFFFFF, 0xFFFFC2DC, 0xFFD5A6FF];
const _heart = 'M0 14C-26 -4 -16 -22 -4 -18Q0 -16 0 -11Q0 -16 4 -18C16 -22 26 -4 0 14Z';
const _leaf = 'M0 -30Q8 -20 6 -12L20 -16Q17 -6 12 -2L26 6Q14 10 8 9L4 20Q2 16 0 32Q-2 16 -4 20L-8 9Q-14 10 -26 6L-12 -2Q-17 -6 -20 -16L-6 -12Q-8 -20 0 -30Z';
const _wing = 'M0 40Q-30 -30 -120 -62Q-108 -30 -126 2Q-98 -6 -86 28Q-62 14 -48 52Q-26 38 0 80Z';
const _mask = 'M-150 -40Q-80 -62 0 -26Q80 -62 150 -40Q160 34 98 56Q40 62 0 22Q-40 62 -98 56Q-160 34 -150 -40Z'
    'M-116 0Q-76 -34 -32 6Q-72 34 -116 0ZM116 0Q76 -34 32 6Q72 34 116 0Z';

const _down = (begin: Alignment.topCenter, end: Alignment.bottomCenter);
const _red = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFF4A4A), Color(0xFFB30D25)]);
const _violet = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFD05BFF), Color(0xFF6418B8)]);
final _gold = LinearGradient(begin: _down.begin, end: _down.end, colors: const [Color(0xFFFFE88A), Color(0xFFE79A12)]);
final _purple = LinearGradient(begin: _down.begin, end: _down.end, colors: const [Color(0xFF7A3FC4), Color(0xFF34135F)]);
final _lens = LinearGradient(begin: _down.begin, end: _down.end, colors: const [Color(0xFF1A1030), Color(0xFFFF5D7E)]);
final _fire = LinearGradient(begin: _down.begin, end: _down.end, colors: const [Color(0xFFEF2F18), Color(0xFFFF8A1F), Color(0xFFFFD84A)], stops: const [0, .55, 1]);

double _mix(double a, double b, double k) => a + (b - a) * k;

/// De 0 a 1 en [seconds] y vuelta.
double _swing(double t, double seconds) {
  final k = t / seconds % 2;
  return Curves.easeInOut.transform(k > 1 ? 2 - k : k);
}

/// Pasa por [values] en los momentos [at], frenando en cada uno.
double _keys(double phase, List<double> at, List<double> values) {
  for (var i = 1; i < at.length; i++) {
    if (phase <= at[i]) {
      return _mix(values[i - 1], values[i], Curves.easeInOut.transform(((phase - at[i - 1]) / (at[i] - at[i - 1])).clamp(0.0, 1.0)));
    }
  }
  return values.last;
}

class _Pen {
  _Pen(this.canvas);

  final Canvas canvas;

  static final _paths = <String, Path>{};
  static final _shaders = <(String, Gradient), Shader>{};

  static Path _path(String d) => _paths[d] ??= FluxerIntroArt.svgPath(d)..fillType = PathFillType.evenOdd;

  static Color _faded(int color, double alpha) => Color(color).withValues(alpha: alpha);

  /// Dibuja [draw] en ([x], [y]), girado [angle] grados.
  void at(double x, double y, void Function() draw, {double angle = 0, double scale = 1, double? scaleY}) {
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(angle * math.pi / 180)
      ..scale(scale, scaleY ?? scale);
    draw();
    canvas.restore();
  }

  /// [color]: un número o un degradado.
  void fill(String d, Object color, [double alpha = 1]) {
    final path = _path(d);
    final paint = Paint();
    if (color is Gradient) {
      paint.shader = _shaders[(d, color)] ??= color.createShader(path.getBounds());
    } else {
      paint.color = _faded(color as int, alpha);
    }
    canvas.drawPath(path, paint);
  }

  void stroke(String d, int color, double width, [double alpha = 1]) => canvas.drawPath(
        _path(d),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width
          ..color = _faded(color, alpha),
      );

  void circle(double x, double y, double r, int color, [double alpha = 1]) => canvas.drawCircle(Offset(x, y), r, Paint()..color = _faded(color, alpha));

  void oval(double x, double y, double rx, double ry, int color, [double alpha = 1]) =>
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), Paint()..color = _faded(color, alpha));

  void flame(double t, double x, double y, double scale, String d, Object color) {
    final k = _swing(t, .5);
    at(x, y, scale: scale * _mix(1, .93, k), scaleY: scale * _mix(.9, 1.12, k), () => fill(d, color));
  }

  void _drift(double t, int count, double seconds, double top, void Function(int i, double phase) draw) {
    for (var i = 0; i < count; i++) {
      final phase = (t / seconds + i / count) % 1;
      at(30.0 + i * 197 % 470, top + i * 53 % 50, scale: .6 + i * 37 % 50 / 100, () => draw(i, phase));
    }
  }

  /// Cosas que caen girando; a [draw] le llega cuánto se ven.
  void fall(double t, int count, double seconds, void Function(int i, double alpha) draw) => _drift(t, count, seconds, -10, (i, k) {
        final alpha = k < .15 ? k / .15 : k > .8 ? (1 - k) / .2 : 1.0;
        at(-46 * k, _mix(-40, 430, k), angle: 300 * k, () => draw(i, alpha));
      });

  /// Cosas que suben desde [from].
  void rise(double t, int count, double seconds, double from, void Function(int i, double alpha) draw) => _drift(t, count, seconds, from, (i, phase) {
        final k = Curves.easeOut.transform(phase);
        final alpha = phase < .2 ? phase / .2 : 1 - Curves.easeOut.transform((phase - .2) / .8);
        at(14 * k, -210 * k, scale: _mix(.5, 1, k), () => draw(i, alpha));
      });
}
