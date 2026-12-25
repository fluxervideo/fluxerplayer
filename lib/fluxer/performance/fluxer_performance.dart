// FluxerPlayer: test de rendimiento. Mide el aparato (dibujar la pantalla,
// procesador y memoria) y da una puntuación sin tope: cuanta más, mejor.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../util/platform_detection.dart';
import '../hub/fluxer_events.dart';
import '../hub/fluxer_hub_client.dart';
import '../remote/fluxer_remote.dart';

/// Cómo se mueve la app en este aparato.
enum FluxerSmoothness { great, fine, poor }

@immutable
class FluxerPerformanceResult {
  const FluxerPerformanceResult({
    required this.frameMs,
    required this.smooth,
    required this.cpu,
    required this.cpuAll,
    required this.memory,
    required this.uhd,
  });

  /// Si cambia lo que se mide, otra: las puntuaciones ya no se comparan.
  static const version = 1;

  /// Lo que da 1000 en cada parte, más o menos un aparato de tele corriente.
  static const _frameRef = 8.0, _cpuRef = 800.0, _cpuAllRef = 3000.0, _memoryRef = 3500.0;

  /// Lo que cuesta dibujar una imagen de la escena, en ms.
  final double frameMs;

  /// De 0 a 100: las imágenes que llegan a tiempo para ir a 60 por segundo.
  final int smooth;

  /// Vueltas por segundo con un núcleo y con todos; MB por segundo.
  final double cpu, cpuAll, memory;

  /// Si tiene con qué ver vídeo 4K. Null: no se puede saber.
  final bool? uhd;

  int get graphicsScore => (1000 * _frameRef / math.max(frameMs, 0.05)).round();
  int get cpuScore => (1000 * math.pow(cpu / _cpuRef, 0.6) * math.pow(cpuAll / _cpuAllRef, 0.4)).round();
  int get memoryScore => (1000 * memory / _memoryRef).round();

  /// Media geométrica: ser muy bueno en una cosa no tapa ser malo en otra.
  int get score => (math.pow(graphicsScore, 0.4) * math.pow(cpuScore, 0.5) * math.pow(memoryScore, 0.1)).round();

  FluxerSmoothness get smoothness => smooth >= 95
      ? FluxerSmoothness.great
      : smooth >= 75
          ? FluxerSmoothness.fine
          : FluxerSmoothness.poor;

  Map<String, dynamic> toJson() => {
        'test_version': version,
        'score': score,
        'graphics': graphicsScore,
        'cpu': cpuScore,
        'memory': memoryScore,
        'smooth': smooth,
        'uhd': uhd,
        'raw': {
          'frame_ms': _round(frameMs),
          'cpu': _round(cpu),
          'cpu_all': _round(cpuAll),
          'memory': _round(memory),
        },
      };

  static double _round(double v) => (v * 100).round() / 100;
}

abstract final class FluxerPerformance {
  static const _lastKey = 'fluxer_performance_last';

  /// En la web mediría el navegador, no el aparato.
  static bool get offered => !kIsWeb;

  static bool? get supportsUhd {
    final width = PlatformDetection.maxResolutionHevcWidth, height = PlatformDetection.maxResolutionHevcHeight;
    if (!PlatformDetection.isAndroid || width <= 0) return null;
    return PlatformDetection.supportsHevc && math.max(width, height) >= 3840 && math.min(width, height) >= 2160;
  }

  /// La puntuación de la última vez, si se midió lo mismo.
  static Future<int?> last() async {
    try {
      final saved = jsonDecode((await SharedPreferences.getInstance()).getString(_lastKey) ?? '');
      return saved['version'] == FluxerPerformanceResult.version ? saved['score'] as int? : null;
    } catch (_) {
      return null;
    }
  }

  /// Se guarda aquí y va a la ficha del cliente en el Hub.
  static Future<void> save(FluxerPerformanceResult result) async {
    final owner = FluxerHubClient.activeOwner;
    try {
      await (await SharedPreferences.getInstance())
          .setString(_lastKey, jsonEncode({'version': FluxerPerformanceResult.version, 'score': result.score}));
      if (owner == null) return;
      final memory = PlatformDetection.deviceMemory['totalMem'];
      await FluxerHubClient.instance.performance({
        ...result.toJson(),
        ...await FluxerEvents.deviceInfo(),
        'ui': FluxerRemote.instance.uiProfile,
        if (memory is num && memory > 0) 'ram_mb': memory ~/ (1024 * 1024),
      }, owner: owner);
    } catch (_) {}
  }
}
