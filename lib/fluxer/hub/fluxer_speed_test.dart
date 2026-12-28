// FluxerPlayer: la medida del test de velocidad (la pantalla y «Reportar un
// problema»).

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'fluxer_hub_client.dart';

enum FluxerSpeedPhase { latency, download, sending }

class FluxerSpeedTest {
  FluxerSpeedTest({this.onPhase, this.onProgress});

  final void Function(FluxerSpeedPhase phase)? onPhase;

  /// Parte hecha (0–1) y los Mbps del último segundo.
  final void Function(double fraction, double? mbps)? onProgress;

  @visibleForTesting
  static HttpClientAdapter? debugAdapter;

  final _cancel = CancelToken();
  bool _stopped = false;

  void cancel() {
    _stopped = true;
    if (!_cancel.isCancelled) _cancel.cancel();
  }

  /// El resultado, o null si no está disponible o se ha cancelado. Lanza
  /// [FluxerHubMessage] con el texto si no se puede empezar.
  Future<Map<String, dynamic>?> run({int? eventId, FluxerSpeedReported? reported}) async {
    final client = FluxerHubClient.instance;
    onPhase?.call(FluxerSpeedPhase.latency);
    final started = await client.speedTestStart(eventId, reported: reported);
    if (started == null || _stopped) return null;
    final test = (started['test'] as Map).cast<String, dynamic>();
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10)));
    if (debugAdapter != null) dio.httpClientAdapter = debugAdapter!;
    try {
      final latencies = await _measureLatency(dio, started['ping_url'] as String);
      if (_stopped) return null;
      onPhase?.call(FluxerSpeedPhase.download);
      final download = await _measureDownload(
        dio,
        url: started['video_url'] as String,
        totalBytes: (started['bytes'] as num).toInt(),
        maxSeconds: (started['max_seconds'] as num).toInt(),
        windowMs: (started['window_ms'] as num).toInt(),
      );
      if (_stopped) return null;
      onPhase?.call(FluxerSpeedPhase.sending);
      return await client.speedTestResult((test['id'] as num).toInt(), {...download, 'latencies_ms': latencies});
    } finally {
      dio.close(force: true);
    }
  }

  /// 6 peticiones vacías al servidor; la primera abre la conexión y no cuenta.
  Future<List<int>> _measureLatency(Dio dio, String pingUrl) async {
    final out = <int>[];
    for (var i = 0; i < 6; i++) {
      final sw = Stopwatch()..start();
      try {
        await dio.get<dynamic>(
          '$pingUrl?r=${DateTime.now().millisecondsSinceEpoch}-$i',
          options: Options(responseType: ResponseType.plain, validateStatus: (_) => true),
        );
      } catch (_) {
        continue;
      }
      if (i > 0) out.add(sw.elapsedMilliseconds);
    }
    return out;
  }

  /// Baja el tramo como mucho [maxSeconds] desde el primer byte. Devuelve los
  /// bytes de cada ventana completa (la última, a medias, no cuenta).
  Future<Map<String, dynamic>> _measureDownload(
    Dio dio, {
    required String url,
    required int totalBytes,
    required int maxSeconds,
    required int windowMs,
  }) async {
    final cancel = _cancel;
    final sw = Stopwatch()..start();
    final perWindow = <int, int>{};
    var bytes = 0;
    int? firstByteAt;
    var end = 0;
    int? status;
    String? error;
    var lastPaint = 0;

    try {
      final response = await dio.get<ResponseBody>(
        url,
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: Duration(seconds: maxSeconds + 20),
          validateStatus: (_) => true,
          headers: const {'Cache-Control': 'no-store'},
        ),
      );
      status = response.statusCode;
      final body = response.data;
      if ((status != 200 && status != 206) || body == null) {
        throw Exception('HTTP $status');
      }
      await for (final chunk in body.stream) {
        final now = sw.elapsedMilliseconds;
        firstByteAt ??= now;
        final w = (now - firstByteAt) ~/ windowMs;
        perWindow[w] = (perWindow[w] ?? 0) + chunk.length;
        bytes += chunk.length;
        end = now;
        if (now - lastPaint > 200) {
          lastPaint = now;
          var lastSecond = 0;
          for (var i = w - 3; i <= w; i++) {
            lastSecond += perWindow[i] ?? 0;
          }
          final span = (w + 1).clamp(1, 4) * windowMs;
          final byTime = (now - firstByteAt) / (maxSeconds * 1000);
          final byBytes = bytes / totalBytes;
          onProgress?.call(
            (byBytes > byTime ? byBytes : byTime).clamp(0.0, 1.0),
            w >= 1 ? lastSecond * 8 / (span / 1000) / 1e6 : null,
          );
        }
        if (now - firstByteAt > maxSeconds * 1000) break;
      }
    } catch (e) {
      error = e is DioException && e.type == DioExceptionType.receiveTimeout
          ? 'La descarga tardó demasiado.'
          : 'No se ha podido descargar del servidor.';
    } finally {
      if (!cancel.isCancelled) cancel.cancel();
    }

    final first = firstByteAt;
    final fullWindows = first == null ? 0 : (end - first) ~/ windowMs;
    return {
      'samples': [for (var i = 0; i < fullWindows.clamp(0, 400); i++) perWindow[i] ?? 0],
      'bytes': bytes,
      'seconds': first == null ? 0 : (end - first) / 1000,
      'ttfb_ms': first,
      'http_status': status,
      'error': bytes > 0 ? null : error,
    };
  }
}
