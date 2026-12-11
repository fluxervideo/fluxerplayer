// FluxerPlayer: la pantalla de la app en directo para el Hub. Imágenes JPEG
// pequeñas, solo cuando hay algo nuevo (teclas, toques, foco, pantalla) y,
// sin nada de eso, una comprobación cada pocos segundos. El ritmo se ajusta
// a lo que tarda el aparato: de 1 a 6 por segundo.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;

class FluxerLive {
  FluxerLive._();

  static final FluxerLive instance = FluxerLive._();

  static const _width = 480.0;
  static const _fastest = Duration(milliseconds: 166);
  static const _slowest = Duration(seconds: 1);
  static const _burst = Duration(milliseconds: 1500);
  static const _quiet = Duration(seconds: 3);

  DateTime? _until;
  bool _running = false;
  bool _listening = false;
  DateTime _burstUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastCheck = DateTime.fromMillisecondsSinceEpoch(0);
  int? _lastHash;
  Duration _interval = _fastest;

  /// Mientras el Hub lo renueve (ttl en segundos).
  void start({
    required int ttl,
    required GlobalKey captureKey,
    required Future<bool> Function(Uint8List jpeg) send,
  }) {
    _until = DateTime.now().add(Duration(seconds: ttl.clamp(10, 120)));
    _listen();
    _poke();
    if (!_running) unawaited(_loop(captureKey, send));
  }

  void stop() {
    _until = null;
    _unlisten();
  }

  bool get _active => _until != null && DateTime.now().isBefore(_until!);

  void _poke() => _burstUntil = DateTime.now().add(_burst);

  bool _onKey(KeyEvent _) {
    _poke();
    return false;
  }

  void _onPointer(PointerEvent _) => _poke();

  void _listen() {
    if (_listening) return;
    _listening = true;
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    FocusManager.instance.addListener(_poke);
  }

  void _unlisten() {
    if (!_listening) return;
    _listening = false;
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    FocusManager.instance.removeListener(_poke);
  }

  Future<void> _loop(GlobalKey key, Future<bool> Function(Uint8List) send) async {
    _running = true;
    _lastHash = null;
    try {
      while (_active) {
        await Future<void>.delayed(_interval);
        final now = DateTime.now();
        final due = now.isBefore(_burstUntil) || now.difference(_lastCheck) >= _quiet;
        final state = WidgetsBinding.instance.lifecycleState;
        // En segundo plano no hay nada que ver (en el ordenador, sin foco sí).
        if (!due || state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) continue;
        _lastCheck = now;
        final watch = Stopwatch()..start();
        final frame = await _capture(key);
        if (frame == null) continue;
        final jpeg = await compute(_encode, (frame, _lastHash));
        // Lo que tarda el aparato marca el ritmo: rápido en los buenos, sin tirones en los flojos.
        final cost = watch.elapsed;
        final next = cost * 3;
        _interval = next < _fastest ? _fastest : (next > _slowest ? _slowest : next);
        if (jpeg == null) continue;
        _lastHash = jpeg.hash;
        if (_active) await send(jpeg.bytes);
      }
    } catch (_) {
      // Sin directo, la app sigue igual.
    } finally {
      _running = false;
      _unlisten();
    }
  }

  Future<_Frame?> _capture(GlobalKey key) async {
    final boundary = key.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary || !boundary.hasSize) return null;
    final width = boundary.size.width;
    if (width <= 0) return null;
    final image = await boundary.toImage(pixelRatio: _width / width);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return _Frame(image.width, image.height, data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } finally {
      image.dispose();
    }
  }
}

class _Frame {
  const _Frame(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;
}

class _Jpeg {
  const _Jpeg(this.hash, this.bytes);

  final int hash;
  final Uint8List bytes;
}

/// null si es igual que la anterior.
_Jpeg? _encode((_Frame, int?) args) {
  final (frame, previous) = args;
  final words = frame.rgba.buffer.asUint32List(frame.rgba.offsetInBytes, frame.rgba.lengthInBytes ~/ 4);
  var hash = 0x811c9dc5;
  for (var i = 0; i < words.length; i++) {
    hash = ((hash ^ words[i]) * 0x01000193) & 0xffffffff;
  }
  if (hash == previous) return null;
  final image = img.Image.fromBytes(
    width: frame.width,
    height: frame.height,
    bytes: frame.rgba.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return _Jpeg(hash, img.encodeJpg(image, quality: 60));
}
