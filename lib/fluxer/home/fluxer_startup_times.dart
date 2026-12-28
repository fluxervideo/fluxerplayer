// FluxerPlayer: cuánto tarda la app en abrirse, por partes, desde que arranca
// hasta que Inicio está pintado. Va al Hub en cada arranque, con la versión y
// el aparato, para saber dónde va lenta. Solo los arranques seguidos: si hay
// que elegir usuario, entrar o la app se va a segundo plano, no cuenta.

import 'dart:async';
import 'dart:io' show ProcessInfo;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../util/platform_detection.dart';
import '../hub/fluxer_events.dart';
import '../hub/fluxer_hub_client.dart';
import '../remote/fluxer_remote.dart';

/// Las partes del arranque, en orden.
enum FluxerStartupPart {
  /// Preparar la app, hasta la pantalla de carga.
  boot,

  /// Recuperar la sesión.
  session,

  /// Comprobar los servidores.
  servers,

  /// Las primeras filas y los destacados.
  rows,

  /// Las imágenes que se ven al entrar.
  covers,

  /// Esperar a la actualización, si aún no había acabado.
  update,

  /// Abrir y pintar Inicio.
  home,
}

abstract final class FluxerStartupTimes {
  /// Más que esto no es un arranque normal (el sistema la abrió por detrás…).
  static const _maxTotal = Duration(minutes: 2);

  static final _watch = Stopwatch();
  static final _parts = <FluxerStartupPart, int>{};
  static final _servers = <Map<String, Object>>[];
  static int _last = 0;
  static bool _entering = false;
  static bool _over = false;
  static AppLifecycleListener? _lifecycle;

  /// Las filas no llegaron a tiempo: Inicio siguió cargando al abrirse.
  static bool timedOut = false;

  /// Lo primero que hace la app.
  static void begin() => _watch.start();

  /// Al salir la pantalla de carga por primera vez.
  static void onLoadingScreen() {
    if (_over || _lifecycle != null || !_watch.isRunning) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      return discard();
    }
    _lifecycle = AppLifecycleListener(onHide: discard);
    mark(FluxerStartupPart.boot);
  }

  /// Acaba de terminar [part]: lo que ha pasado desde la anterior es suyo.
  static void mark(FluxerStartupPart part) {
    if (_over) return;
    final now = _watch.elapsedMilliseconds;
    _parts[part] = (_parts[part] ?? 0) + now - _last;
    _last = now;
  }

  /// Lo que ha tardado en contestar un servidor.
  static void server(String name, int ms, {required bool ok}) {
    if (!_over) _servers.add({'name': name, 'ms': ms, 'ok': ok});
  }

  /// Mientras el usuario escribe su PIN no cuenta.
  static void pause() => _watch.stop();

  static void resume() {
    if (!_over) _watch.start();
  }

  /// Se va a abrir Inicio.
  static void entering() => _entering = true;

  /// Este arranque ya no se cuenta.
  static void discard() {
    _over = true;
    _watch.stop();
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  /// Al abrirse Inicio: se cuenta hasta que está pintado y se manda.
  static void onHome() {
    if (_over) return;
    if (!_entering) return discard();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final result = finish();
      if (result != null && !kIsWeb) unawaited(_send(result));
    });
  }

  /// Los tiempos del arranque, una sola vez; null si no cuenta.
  @visibleForTesting
  static Map<String, dynamic>? finish() {
    if (_over || !_entering) return null;
    mark(FluxerStartupPart.home);
    final total = _watch.elapsedMilliseconds;
    discard();
    if (total > _maxTotal.inMilliseconds) return null;
    return {
      'total_ms': total,
      'parts': {for (final e in _parts.entries) e.key.name: e.value},
      'timed_out': timedOut,
      if (_servers.isNotEmpty) 'servers': [..._servers],
    };
  }

  static Future<void> _send(Map<String, dynamic> times) async {
    final owner = FluxerHubClient.activeOwner;
    if (owner == null) return;
    final at = DateTime.now().toUtc().toIso8601String();
    // Que no compita con lo que Inicio aún esté cargando.
    await Future<void>.delayed(const Duration(seconds: 10));
    try {
      final memory = PlatformDetection.deviceMemory['totalMem'];
      final body = {
        ...times,
        ...await FluxerEvents.deviceInfo(),
        'at': at,
        'ui': FluxerRemote.instance.uiProfile,
        'connection': ?await connection(),
        if (memory is num && memory > 0) 'ram_mb': memory ~/ (1024 * 1024),
        'used_mb': ?_usedMb(),
      };
      if (await FluxerHubClient.instance.startup(body, owner: owner)) return;
      await Future<void>.delayed(const Duration(minutes: 1));
      await FluxerHubClient.instance.startup(body, owner: owner);
    } catch (_) {}
  }

  /// La memoria que ocupa la app ahora, ya con Inicio abierto.
  static int? _usedMb() {
    try {
      final mb = ProcessInfo.currentRss ~/ (1024 * 1024);
      return mb > 0 ? mb : null;
    } catch (_) {
      return null;
    }
  }

  /// Por dónde está conectado el aparato.
  static Future<String?> connection() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (results.contains(ConnectivityResult.ethernet)) return 'ethernet';
      if (results.contains(ConnectivityResult.wifi)) return 'wifi';
      if (results.contains(ConnectivityResult.mobile)) return 'mobile';
    } catch (_) {}
    return null;
  }

  @visibleForTesting
  static void reset() {
    discard();
    _watch.reset();
    _parts.clear();
    _servers.clear();
    _last = 0;
    _entering = false;
    timedOut = false;
    _over = false;
  }
}
