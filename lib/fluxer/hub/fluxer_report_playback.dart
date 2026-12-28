// FluxerPlayer: lo que hace falta del reproductor al reportar un problema.

import 'dart:async';

import 'package:playback_core/playback_core.dart';

import '../../playback/playback_network_stats.dart';

/// Lo que ha recibido el reproductor en los últimos segundos.
class FluxerPlayerNet {
  FluxerPlayerNet({required this.read, required this.item});

  static const _keep = 30;

  final PlaybackNetworkStats? Function() read;
  final Object? Function() item;

  final _bits = <int>[];
  Object? _item;
  Timer? _timer;

  void start() => _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => sample());

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void sample() {
    final current = item();
    if (!identical(current, _item)) {
      _item = current;
      _bits.clear();
    }
    final bits = read()?.activityBitsPerSecond;
    if (bits == null) return;
    _bits.add(bits);
    if (_bits.length > _keep) _bits.removeAt(0);
  }

  /// Para el reporte; null si este reproductor no da la velocidad.
  Map<String, dynamic>? snapshot() {
    if (_bits.isEmpty || !identical(item(), _item)) return null;
    final now = read();
    return {
      'mbps': double.parse((_bits.reduce((a, b) => a + b) / _bits.length / 1e6).toStringAsFixed(1)),
      'seconds': _bits.length,
      if (now != null) 'buffer_seconds': now.bufferAhead.inSeconds,
      'rebuffers': ?now?.rebuffers,
    };
  }
}

/// El vídeo que hay detrás del reporte: en pausa sigue descargando, así que
/// para medir hay que pararlo, y luego se deja en pausa donde estaba.
class FluxerReportPlayback {
  FluxerReportPlayback({required this.manager, required this.item, required this.isOpen, this.player});

  final PlaybackManager manager;
  final Object item;
  final bool Function() isOpen;
  final Map<String, dynamic>? player;

  Duration? _position;

  Future<void> stopForTest() async {
    // Viéndolo en grupo o en otra pantalla, no es de este aparato.
    if (_position != null || manager.hasTransportInterceptor) return;
    final position = manager.isStarting ? manager.lastStartPosition : manager.currentPlaybackPosition;
    if (await manager.stopForBackground(item)) _position = position;
  }

  Future<void> restore() async {
    final position = _position;
    _position = null;
    if (position == null || !isOpen() || !identical(manager.queueService.currentItem, item)) return;
    await manager.startQueuedPlayback(startPosition: position, freshResolution: true, autoPlay: false);
  }
}
