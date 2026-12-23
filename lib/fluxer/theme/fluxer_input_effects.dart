// FluxerPlayer: lo del tema que va con el ratón y el dedo: la flecha propia
// (Windows y la web) y el efecto al pulsar (móvil y ratón; en la tele, nada).

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/user_preferences.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/platform_detection.dart';
import 'fluxer_cursor_web_stub.dart' if (dart.library.js_interop) 'fluxer_cursor_web.dart' as web;
import 'fluxer_decoration.dart';

/// Envuelve la app. Siempre está en el árbol, con tema o sin él, para no
/// rehacer lo que lleva dentro al cambiar de tema.
class FluxerInputEffects extends StatefulWidget {
  const FluxerInputEffects({super.key, required this.child});

  final Widget child;

  @override
  State<FluxerInputEffects> createState() => _FluxerInputEffectsState();
}

class _FluxerInputEffectsState extends State<FluxerInputEffects> with SingleTickerProviderStateMixin {
  UserPreferences? _prefs;
  String? _cursorUrl;
  MouseCursor _cursor = MouseCursor.defer;
  String? _effect;
  final _bursts = <_Burst>[];
  late final Ticker _ticker = createTicker(_tick);
  final _repaint = ValueNotifier<int>(0);

  static bool get _cursorSupported => kIsWeb || defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    if (GetIt.instance.isRegistered<UserPreferences>()) {
      _prefs = GetIt.instance<UserPreferences>()..addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    _prefs?.removeListener(_sync);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _sync() {
    final decoration = FluxerDecoration.active;
    final effect = PlatformDetection.isTV ? null : decoration?.tapEffect;
    if (effect != _effect) setState(() => _effect = effect);
    final url = _cursorSupported ? decoration?.cursor : null;
    if (url == _cursorUrl) return;
    _cursorUrl = url;
    if (url == null) {
      setState(() => _cursor = MouseCursor.defer);
      web.clearCursor();
      return;
    }
    unawaited(_loadCursor(url));
  }

  Future<void> _loadCursor(String url) async {
    try {
      final views = WidgetsBinding.instance.platformDispatcher.views;
      final ratio = kIsWeb || views.isEmpty ? 1.0 : views.first.devicePixelRatio;
      // 32 puntos de pantalla, como la flecha de siempre.
      final side = (32 * ratio).round().clamp(24, 128);
      final image = await _decode(offlineAwareImageProvider(url));
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final scaled = await recorder.endRecording().toImage(side, side);
      MouseCursor cursor;
      if (kIsWeb) {
        final png = await scaled.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) return;
        cursor = _WebImageCursor('data:image/png;base64,${base64Encode(png.buffer.asUint8List())}');
      } else {
        final rgba = await scaled.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (rgba == null) return;
        // Windows la quiere en BGRA.
        final bytes = rgba.buffer.asUint8List();
        for (var i = 0; i < bytes.length; i += 4) {
          final r = bytes[i];
          bytes[i] = bytes[i + 2];
          bytes[i + 2] = r;
        }
        final name = 'fluxer-${url.hashCode}-$side';
        await SystemChannels.mouseCursor.invokeMethod<String>('createCustomCursor/windows', {
          'name': name,
          'buffer': bytes,
          'width': side,
          'height': side,
          'hotX': 0.0,
          'hotY': 0.0,
        });
        cursor = _WindowsImageCursor(name);
      }
      if (!mounted || url != _cursorUrl) return;
      setState(() => _cursor = cursor);
    } catch (e) {
      debugPrint('FluxerInputEffects: sin cursor del tema ($e)');
    }
  }

  static Future<ui.Image> _decode(ImageProvider provider) {
    final done = Completer<ui.Image>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.complete(info.image);
      },
      onError: (error, _) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.completeError(error);
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  void _down(PointerDownEvent event) {
    final effect = _effect;
    if (effect == null) return;
    if (event.kind != PointerDeviceKind.touch && event.kind != PointerDeviceKind.mouse) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    _bursts.add(_Burst(effect, box.globalToLocal(event.position), AppColorScheme.accent, DateTime.now()));
    if (_bursts.length > 6) _bursts.removeAt(0);
    if (!_ticker.isActive) unawaited(_ticker.start());
  }

  void _tick(Duration _) {
    final now = DateTime.now();
    _bursts.removeWhere((b) => now.difference(b.start) > _Burst.life);
    if (_bursts.isEmpty) _ticker.stop();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _down,
    child: MouseRegion(
      cursor: _cursor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: CustomPaint(painter: _BurstPainter(_bursts, _repaint))),
            ),
          ),
        ],
      ),
    ),
  );
}

/// La flecha del tema en Windows: el motor la guarda por su nombre.
class _WindowsImageCursor extends MouseCursor {
  const _WindowsImageCursor(this.name);

  final String name;

  @override
  MouseCursorSession createSession(int device) => _WindowsSession(this, device);

  @override
  String get debugDescription => 'FluxerCursor($name)';

  @override
  bool operator ==(Object other) => other is _WindowsImageCursor && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

class _WindowsSession extends MouseCursorSession {
  _WindowsSession(_WindowsImageCursor super.cursor, super.device);

  @override
  Future<void> activate() async {
    await SystemChannels.mouseCursor.invokeMethod<void>('setCustomCursor/windows', {'name': (cursor as _WindowsImageCursor).name});
  }

  @override
  void dispose() {}
}

/// En la web, la flecha va en el CSS de la página.
class _WebImageCursor extends MouseCursor {
  const _WebImageCursor(this.dataUrl);

  final String dataUrl;

  @override
  MouseCursorSession createSession(int device) => _WebSession(this, device);

  @override
  String get debugDescription => 'FluxerCursor(web)';

  @override
  bool operator ==(Object other) => other is _WebImageCursor && other.dataUrl == dataUrl;

  @override
  int get hashCode => dataUrl.hashCode;
}

class _WebSession extends MouseCursorSession {
  _WebSession(_WebImageCursor super.cursor, super.device);

  @override
  Future<void> activate() async => web.setCursor((cursor as _WebImageCursor).dataUrl);

  @override
  void dispose() {}
}

/// Los efectos al pulsar que se pueden elegir en el Hub.
abstract final class FluxerTapEffects {
  static const all = ['sparks', 'hearts', 'stars', 'petals', 'leaves', 'snow', 'confetti', 'bubbles'];
}

class _Burst {
  _Burst(this.effect, this.at, this.accent, this.start) : seed = math.Random().nextInt(1 << 30);

  static const life = Duration(milliseconds: 750);

  final String effect;
  final Offset at;
  final Color accent;
  final DateTime start;
  final int seed;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.bursts, Listenable repaint) : super(repaint: repaint);

  final List<_Burst> bursts;

  static const _palettes = {
    'sparks': [Color(0xFFFFF3B0), Color(0xFFFFD54F), Color(0xFFFFFFFF)],
    'hearts': [Color(0xFFFF4F7B), Color(0xFFFF8FAB), Color(0xFFD81B60)],
    'stars': [Color(0xFFFFD700), Color(0xFFFFF8DC), Color(0xFFFFC107)],
    'petals': [Color(0xFFFFB7C5), Color(0xFFFFD1DC), Color(0xFFF8A5C2)],
    'leaves': [Color(0xFFE67E22), Color(0xFFC0392B), Color(0xFFF1C40F), Color(0xFF8E5B2E)],
    'snow': [Color(0xFFFFFFFF), Color(0xFFE3F2FD)],
    'confetti': [Color(0xFFE91E63), Color(0xFF00BCD4), Color(0xFFFFEB3B), Color(0xFF8BC34A), Color(0xFF9C27B0)],
    'bubbles': [Color(0xFFB3E5FC), Color(0xFFE1F5FE), Color(0xFF81D4FA)],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final now = DateTime.now();
    for (final burst in bursts) {
      final t = (now.difference(burst.start).inMicroseconds / _Burst.life.inMicroseconds).clamp(0.0, 1.0);
      final random = math.Random(burst.seed);
      final palette = _palettes[burst.effect] ?? [burst.accent];
      final count = burst.effect == 'sparks' ? 12 : 9;
      final ease = Curves.easeOutCubic.transform(t);
      final fade = 1 - Curves.easeIn.transform(t);
      for (var i = 0; i < count; i++) {
        final angle = i / count * math.pi * 2 + random.nextDouble() * 0.5;
        final distance = (28 + random.nextDouble() * 34) * ease;
        // Lo que pesa cae un poco; las burbujas suben.
        final fall = switch (burst.effect) {
          'bubbles' => -26 * t,
          'sparks' || 'stars' => 0.0,
          _ => 22 * t * t,
        };
        final at = burst.at + Offset(math.cos(angle) * distance, math.sin(angle) * distance + fall);
        final color = palette[random.nextInt(palette.length)].withValues(alpha: fade);
        final scale = 0.7 + random.nextDouble() * 0.6;
        final spin = random.nextDouble() * math.pi * 2 + t * 4;
        _piece(canvas, burst.effect, at, scale, spin, angle, color, t);
      }
    }
  }

  void _piece(Canvas canvas, String effect, Offset at, double scale, double spin, double angle, Color color, double t) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    switch (effect) {
      case 'sparks':
        final length = 9 * scale * (1 - t * 0.6);
        paint
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset.zero, Offset(-math.cos(angle) * length, -math.sin(angle) * length), paint);
      case 'hearts':
        canvas.scale(scale);
        canvas.drawPath(_heart, paint);
      case 'stars':
        canvas.rotate(spin);
        canvas.scale(scale);
        canvas.drawPath(_star, paint);
      case 'petals':
      case 'leaves':
        canvas.rotate(spin);
        canvas.scale(scale);
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: effect == 'leaves' ? 11 : 9, height: effect == 'leaves' ? 6 : 6.5), paint);
      case 'snow':
        paint
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round;
        canvas.rotate(spin);
        for (var k = 0; k < 3; k++) {
          canvas.drawLine(Offset(-5 * scale, 0), Offset(5 * scale, 0), paint);
          canvas.rotate(math.pi / 3);
        }
      case 'confetti':
        canvas.rotate(spin);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 7 * scale, height: 4 * scale), paint);
      case 'bubbles':
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        canvas.drawCircle(Offset.zero, 4.5 * scale, paint);
      default:
        canvas.drawCircle(Offset.zero, 3 * scale, paint);
    }
    canvas.restore();
  }

  static final Path _heart = Path()
    ..moveTo(0, 4)
    ..cubicTo(-7, -1, -4, -7, 0, -3)
    ..cubicTo(4, -7, 7, -1, 0, 4)
    ..close();

  static final Path _star = () {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 6.0 : 2.6;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }();

  @override
  bool shouldRepaint(_BurstPainter old) => true;
}
