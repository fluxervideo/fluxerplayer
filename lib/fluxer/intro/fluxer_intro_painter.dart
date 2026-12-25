// FluxerPlayer: el dibujo de la cortinilla «Flujo»: hilos de luz que llegan de
// los dos lados, se juntan en el logo y dejan paso al nombre. Todo va sobre un
// lienzo de 1920×1080 que se ajusta a la pantalla.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
double _mix(double a, double b, double k) => a + (b - a) * k;
double _inOut(double x) => x < 0.5 ? 8 * math.pow(x, 4).toDouble() : 1 - math.pow(-2 * x + 2, 4) / 2;
double _out(double x) => 1 - math.pow(1 - x, 4).toDouble();

/// Un trazo escrito como en un SVG, solo con órdenes absolutas.
Path _path(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLHVQCAZ]|-?\d+(?:\.\d+)?').allMatches(d).map((m) => m[0]!).toList();
  var i = 0, x = 0.0, y = 0.0, op = '';
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Z]').hasMatch(tokens[i])) op = tokens[i++];
    switch (op) {
      case 'M':
        path.moveTo(x = n(), y = n());
        op = 'L';
      case 'L':
        path.lineTo(x = n(), y = n());
      case 'H':
        path.lineTo(x = n(), y);
      case 'V':
        path.lineTo(x, y = n());
      case 'Q':
        final cx = n(), cy = n();
        path.quadraticBezierTo(cx, cy, x = n(), y = n());
      case 'C':
        final ax = n(), ay = n(), bx = n(), by = n();
        path.cubicTo(ax, ay, bx, by, x = n(), y = n());
      case 'A':
        final radius = Radius.elliptical(n(), n());
        final rotation = n(), large = n() == 1, sweep = n() == 1;
        path.arcToPoint(Offset(x = n(), y = n()), radius: radius, rotation: rotation, largeArc: large, clockwise: sweep);
      case 'Z':
        path.close();
    }
  }
  return path;
}

/// [at]: por dónde va, en segundos; [waiting]: lo que lleva esperando al vídeo.
typedef FluxerIntroTime = ({double at, double waiting});

typedef _Band = ({Path path, Offset from, Offset to, List<Color> colors, List<double> stops});

class _Letter {
  _Letter(this.x, {List<(String, double)> strokes = const [], String? fill})
      : strokes = [for (final (d, w) in strokes) (_path(d), w)],
        fill = fill == null ? null : _path(fill);

  /// El centro, desde donde entra.
  final double x;
  final List<(Path, double)> strokes;
  final Path? fill;
}

class _Thread {
  _Thread(this.x, this.y, this.color, this.fromX, this.fromY, this.bend, this.delay, this.width);

  final double x, y, fromX, fromY, bend, delay, width;
  final Color color;
}

/// Las formas y los hilos, calculados una vez.
class FluxerIntroArt {
  /// [light]: menos hilos y más gordos, para las teles.
  FluxerIntroArt({bool light = false}) {
    final random = math.Random(7);
    final count = light ? 340 : 620;
    var tries = 0;
    while (threads.length < count && tries++ < count * 20) {
      final p = Offset(random.nextDouble() * 512, random.nextDouble() * 512);
      final color = _colorAt(p);
      if (color == null) continue;
      final left = threads.length.isEven;
      threads.add(_Thread(
        960 + (p.dx - 256) * _bigLogo,
        540 + (p.dy - 257) * _bigLogo,
        Color.lerp(color, Colors.white, 0.14)!,
        left ? -200 - random.nextDouble() * 500 : 2120 + random.nextDouble() * 500,
        540 + (random.nextDouble() - 0.5) * 1000,
        (left ? 1 : -1) * (260 + random.nextDouble() * 360),
        random.nextDouble() * 0.75,
        (light ? 3.4 : 1.8) + random.nextDouble() * random.nextDouble() * 7,
      ));
    }
    final quads = threads.length * _steps;
    _points = Float32List(quads * 8);
    _colors = Int32List(quads * 4);
    _indices = Uint16List(quads * 6);
    for (var q = 0; q < quads; q++) {
      final v = q * 4;
      _indices.setAll(q * 6, [v, v + 1, v + 2, v + 1, v + 3, v + 2]);
    }
  }

  /// En segundos.
  static const length = 4.6;

  /// Donde se queda si el vídeo aún no está: con todo dibujado, sin apagarse.
  static const holdAt = 4.15;

  static const _steps = 5;
  static const _bigLogo = 1.6;

  // Logo (512×512) y nombre, uno al lado del otro.
  static const _word = 0.375;
  static const _smallLogo = 2.07 * _word;
  static const _left = 960 - 3784 * _word / 2;

  static final _outline = _path(
    'M189 50Q220 30 255 50L419 150Q450 169 450 205V310Q450 344 420 363L242 470Q220 483 197 470L95 407Q62 386 62 350V155Q62 128 90 110Z',
  );
  static final _rim = _path('M63 358Q70 399 112 399Q136 398 162 379L386 250Q446 215 449 188');
  static final _fold = _path('M220 39Q171 60 171 130V215Q171 240 160 262L116 346Q98 380 116 397');

  /// De atrás adelante.
  static final List<_Band> _bands = [
    (
      path: _path('M220 39Q171 60 171 130V160Q171 140 191 140Q203 140 212 145L387 251Q450 220 450 192Q446 167 419 150L255 50Q237 39 220 39Z'),
      from: const Offset(185, 150),
      to: const Offset(440, 215),
      colors: const [Color(0xFF0050C8), Color(0xFF0092FD), Color(0xFF0077FD), Color(0xFF003FF0)],
      stops: const [0, 0.3, 0.65, 1],
    ),
    (
      path: _path('M171 212Q171 240 160 262L116 346Q96 384 120 401L165 385L212 349Q197 358 188 358Q171 356 171 338Z'),
      from: const Offset(165, 230),
      to: const Offset(130, 400),
      colors: const [Color(0xFF0B86F2), Color(0xFF0143BD)],
      stops: const [0, 1],
    ),
    (
      path: _path('M220 39Q205 40 189 50L90 110Q62 128 62 155V350Q62 398 120 399Q96 384 116 346L160 262Q171 240 171 215V130Q171 60 220 39Z'),
      from: const Offset(90, 120),
      to: const Offset(110, 400),
      colors: const [Color(0xFF04F6FF), Color(0xFF00DCFD), Color(0xFF00A9F8)],
      stops: const [0, 0.5, 1],
    ),
    (
      path: _path('M62 350Q66 399 112 399Q136 398 162 379L386 250Q448 214 450 186V310Q450 344 420 363L242 470Q220 483 197 470L95 407Q62 386 62 350Z'),
      from: const Offset(120, 430),
      to: const Offset(445, 260),
      colors: const [Color(0xFF012C9F), Color(0xFF004EE0), Color(0xFF0068FF)],
      stops: const [0, 0.5, 1],
    ),
  ];

  /// «FluxerPlayer», trazado sobre el logo.
  static final _letters = [
    _Letter(170, strokes: [('M73 418V126Q73 72 127 72H307', 76), ('M73 233H287', 72)]),
    _Letter(375, strokes: [('M375 44V418', 73)]),
    _Letter(585, strokes: [('M490 137V300A95.5 88 0 0 0 681 300V137', 73)]),
    _Letter(872, fill: 'M735 137H815L874 218L932 137H1014L917 275L1014 418H936L872 331L812 418H730L828 275Z'),
    _Letter(1137, strokes: [('M1062 275H1238A101 111 0 1 0 1220 340', 62)]),
    _Letter(1380, strokes: [('M1337 418V252Q1337 169 1412 169H1463', 70)]),
    _Letter(1645, strokes: [('M1543 418V72H1652A99 99 0 0 1 1652 270H1543', 69)]),
    _Letter(1850, strokes: [('M1850 38V418', 72)]),
    _Letter(2045, strokes: [('M1950 167H2076Q2135 167 2135 226V390H2012A57.5 57.5 0 0 1 2012 275H2135', 62)]),
    _Letter(2316, fill: 'M2168 137H2244L2318 322L2392 137H2464L2312 514H2238L2282 404Z'),
    _Letter(2575, strokes: [('M2500 275H2676A101 111 0 1 0 2658 340', 62)]),
    _Letter(2812, strokes: [('M2768 418V252Q2768 169 2843 169H2892', 70)]),
  ];

  final threads = <_Thread>[];
  late final Float32List _points;
  late final Int32List _colors;
  late final Uint16List _indices;

  static Color? _colorAt(Offset p) {
    for (final band in _bands.reversed) {
      if (!band.path.contains(p)) continue;
      final line = band.to - band.from;
      final along = p - band.from;
      final k = ((along.dx * line.dx + along.dy * line.dy) / line.distanceSquared).clamp(0.0, 1.0);
      for (var i = 1; i < band.stops.length; i++) {
        if (k <= band.stops[i]) {
          return Color.lerp(band.colors[i - 1], band.colors[i], _seg(k, band.stops[i - 1], band.stops[i]));
        }
      }
    }
    return null;
  }

  void paint(Canvas canvas, FluxerIntroTime time) {
    final t = time.at;
    final solid = _inOut(_seg(t, 1.35, 1.9));
    final apart = _inOut(_seg(t, 2.2, 3));
    final flash = _seg(t, 1.6, 1.8) * (1 - _seg(t, 1.8, 2.5));
    _glow(canvas, 1000, const Color(0xFF0A35E0), 0.35 * _seg(t, 0.3, 1.7) + 0.25 * (1 - math.cos(time.waiting * 2.6)) / 2);
    if (t < 2) _threads(canvas, t, 1 - _seg(t, 1.6, 2));
    if (solid > 0) {
      final beat = 1 + 0.05 * math.sin(math.pi * _seg(t, 1.7, 2.15));
      final scale = _mix(_bigLogo * beat, _smallLogo, apart);
      if (t > 2.7) _name(canvas, t);
      _logo(canvas, _mix(960, _left + 803 * _word / 2, apart), scale, solid);
    }
    _glow(canvas, 1100, const Color(0xFF4FD8FF), flash * 0.75);
  }

  void _glow(Canvas canvas, double radius, Color color, double alpha) {
    if (alpha <= 0) return;
    const center = Offset(960, 540);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(center, radius, [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.33),
          color.withValues(alpha: 0),
        ], const [0, 0.35, 1]),
    );
  }

  void _logo(Canvas canvas, double x, double scale, double alpha) {
    canvas.save();
    canvas.translate(x, 540);
    canvas.scale(scale);
    canvas.translate(-256, -257);
    final layer = alpha < 1;
    if (layer) canvas.saveLayer(_outline.getBounds().inflate(4), Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    paintLogo(canvas);
    if (layer) canvas.restore();
    canvas.restore();
  }

  static Path svgPath(String d) => _path(d);

  /// El contorno del logo, en su caja de 512×512.
  static Path get outline => _outline;

  /// La silueta del logo, de un color: tapa lo que tenga detrás.
  static void paintShadow(Canvas canvas, Color color) {
    for (final band in _bands) {
      canvas.drawPath(band.path, Paint()..color = color);
    }
  }

  /// El logo entero, en su caja de 512×512.
  static void paintLogo(Canvas canvas) {
    for (final band in _bands) {
      canvas.drawPath(band.path, Paint()..shader = ui.Gradient.linear(band.from, band.to, band.colors, band.stops));
    }
    final line = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(_fold, line..color = const Color(0x8838C8FF)..strokeWidth = 1.6);
    canvas.drawPath(_rim, line..color = const Color(0xFF2FD0FF)..strokeWidth = 3.4);
  }

  void _name(Canvas canvas, double t) {
    for (var i = 0; i < _letters.length; i++) {
      final shown = _out(_seg(t, 2.74 + i * 0.035, 3.34 + i * 0.035));
      if (shown <= 0) continue;
      final letter = _letters[i];
      final color = (i < 6 ? Colors.white : const Color(0xFF00D8FF)).withValues(alpha: shown);
      canvas.save();
      canvas.translate(_left + (803 + 124 - 35) * _word - 60 * (1 - shown), 540 - 242 * _word);
      canvas.scale(_word);
      final fill = letter.fill;
      if (fill != null) canvas.drawPath(fill, Paint()..color = color);
      if (letter.strokes.isNotEmpty) {
        // Un solo trazado: con dos, el cruce se vería mientras aparece.
        final layer = letter.strokes.length > 1 && shown < 1;
        if (layer) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, shown));
        for (final (path, width) in letter.strokes) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = width
              ..color = layer ? color.withValues(alpha: 1) : color,
          );
        }
        if (layer) canvas.restore();
      }
      canvas.restore();
    }
  }

  void _threads(Canvas canvas, double t, double alpha) {
    if (alpha <= 0) return;
    var q = 0;
    for (final h in threads) {
      final u = _seg(t, h.delay, h.delay + 1.05);
      if (u <= 0) continue;
      final c1x = _mix(h.fromX, 960, 0.5), c1y = h.fromY + h.bend;
      final c2x = _mix(h.fromX, h.x, 0.8), c2y = h.y - h.bend * 0.55;
      var px = 0.0, py = 0.0;
      for (var j = 0; j <= _steps; j++) {
        final v = math.max(0.0, u - 0.2 * (1 - u * 0.7) * (1 - j / _steps));
        final e = 1 - math.pow(1 - v, 2.4).toDouble(), o = 1 - e;
        final a = o * o * o, b = 3 * o * o * e, c = 3 * o * e * e, d = e * e * e;
        final x = a * h.fromX + b * c1x + c * c2x + d * h.x;
        final y = a * h.fromY + b * c1y + c * c2y + d * h.y;
        if (j > 0) {
          final dx = x - px, dy = y - py;
          final length = math.sqrt(dx * dx + dy * dy);
          final k = length < 0.01 ? 0.0 : h.width / 2 / length;
          final nx = -dy * k, ny = dx * k;
          final p = q * 8;
          _points[p] = px + nx;
          _points[p + 1] = py + ny;
          _points[p + 2] = px - nx;
          _points[p + 3] = py - ny;
          _points[p + 4] = x + nx;
          _points[p + 5] = y + ny;
          _points[p + 6] = x - nx;
          _points[p + 7] = y - ny;
          // La cola se apaga.
          final tail = h.color.withValues(alpha: alpha * (j - 1) / _steps).toARGB32();
          final head = h.color.withValues(alpha: alpha * j / _steps).toARGB32();
          _colors[q * 4] = _colors[q * 4 + 1] = tail;
          _colors[q * 4 + 2] = _colors[q * 4 + 3] = head;
          q++;
        }
        px = x;
        py = y;
      }
    }
    if (q == 0) return;
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(_points, 0, q * 8),
      colors: Int32List.sublistView(_colors, 0, q * 4),
      indices: Uint16List.sublistView(_indices, 0, q * 6),
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint()..blendMode = BlendMode.plus);
    vertices.dispose();
  }
}

class FluxerIntroPainter extends CustomPainter {
  FluxerIntroPainter(this.art, this.time) : super(repaint: time);

  final FluxerIntroArt art;
  final ValueListenable<FluxerIntroTime> time;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value.at;
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(const Color(0xFF01030D), BlendMode.src);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(math.min(size.width / 1920, size.height / 1080));
    canvas.translate(-960, -540);
    art.paint(canvas, time.value);
    canvas.restore();
    final dark = _seg(t, FluxerIntroArt.length - 0.4, FluxerIntroArt.length - 0.03);
    if (dark > 0) canvas.drawColor(Color.fromRGBO(0, 0, 0, dark), BlendMode.srcOver);
  }

  @override
  bool shouldRepaint(FluxerIntroPainter old) => old.art != art || old.time != time;
}
