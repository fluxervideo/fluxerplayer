// FluxerPlayer: servidores que no contestan.
//
// Un servidor que no contesta en 8 segundos se da por caído durante 5
// minutos: no se le pregunta y las pantallas no le esperan. Cada 5 minutos se
// comprueba por detrás si ha vuelto; si vuelve, se recarga el inicio.
// El servidor activo nunca se aparta (sin él la app no puede funcionar y eso
// lo lleva ConnectivityService), solo los demás de la sesión.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../ui/navigation/home_refresh_bus.dart';
import '../fluxer_config.dart';
import '../home/fluxer_startup_times.dart';

enum FluxerServerState { checking, ready, down }

class FluxerServerHealth {
  FluxerServerHealth._();

  static const timeout = Duration(seconds: 8);
  static const recheckEvery = Duration(minutes: 5);

  /// Servidores caídos: id → dirección (para volver a comprobarlos).
  static final Map<String, String> _down = {};

  /// Para la pantalla de carga: id → (nombre, estado), en orden.
  static final ValueNotifier<List<({String id, String name, FluxerServerState state})>> startup =
      ValueNotifier(const []);

  static Timer? _timer;
  static bool _rechecking = false;

  static bool isDown(String serverId) => _down.containsKey(serverId);

  /// Apartar [serverId] (salvo [activeServerId]) y comprobarlo cada 5 minutos.
  static void markDown(String serverId, String address, {String? activeServerId}) {
    if (serverId == activeServerId || _down.containsKey(serverId)) return;
    _down[serverId] = address;
    debugPrint('FluxerServerHealth: $serverId no contesta, apartado ${recheckEvery.inMinutes} min');
    _timer ??= Timer.periodic(recheckEvery, (_) => _recheck());
  }

  /// ¿Contesta? Cualquier respuesta HTTP vale (también 401 o 404) salvo
  /// 502/503/504: esas las da el proxy de delante cuando el servidor de
  /// detrás está parado.
  static Future<bool> probe(String address) async {
    final dio = Dio(BaseOptions(
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      validateStatus: (_) => true,
    ));
    try {
      final base = address.endsWith('/') ? address.substring(0, address.length - 1) : address;
      final res = await dio.get<dynamic>('$base/System/Info/Public').timeout(timeout);
      return !const {502, 503, 504}.contains(res.statusCode);
    } catch (_) {
      return false;
    } finally {
      dio.close(force: true);
    }
  }

  /// Al arrancar: pregunta a la vez a todos los [servers] y aparta los que no
  /// contestan. Va contando el estado en [startup] para la pantalla de carga.
  static Future<void> checkAtStartup(
    List<({String id, String name, String address})> servers, {
    String? activeServerId,
  }) async {
    final states = {for (final s in servers) s.id: FluxerServerState.checking};
    void publish() => startup.value = [
          for (final s in servers) (id: s.id, name: s.name, state: states[s.id]!),
        ];
    publish();
    await Future.wait(servers.map((s) async {
      final watch = Stopwatch()..start();
      final ok = await probe(s.address);
      FluxerStartupTimes.server(s.name, watch.elapsedMilliseconds, ok: ok);
      states[s.id] = ok ? FluxerServerState.ready : FluxerServerState.down;
      if (ok) {
        _down.remove(s.id);
      } else {
        markDown(s.id, s.address, activeServerId: activeServerId);
      }
      publish();
    }));
  }

  /// Por detrás: los que vuelven a contestar se recuperan y se recarga el inicio.
  static Future<void> _recheck() async {
    if (_rechecking) return;
    _rechecking = true;
    try {
      final back = <String>[];
      await Future.wait(_down.entries.toList().map((e) async {
        if (await probe(e.value)) back.add(e.key);
      }));
      if (back.isEmpty) return;
      for (final id in back) {
        _down.remove(id);
      }
      debugPrint('FluxerServerHealth: vuelven $back');
      if (_down.isEmpty) {
        _timer?.cancel();
        _timer = null;
      }
      homeRefreshBus.requestNowOrAfterNavigation();
    } finally {
      _rechecking = false;
    }
  }

  /// Al cambiar de usuario: empezar de cero.
  @visibleForTesting
  static void reset() {
    _down.clear();
    _timer?.cancel();
    _timer = null;
    startup.value = const [];
  }
}

/// Para la pantalla de carga: si el Hub contesta. Solo informa, no se le
/// espera para entrar.
class FluxerHubHealth {
  FluxerHubHealth._();

  static const timeout = Duration(seconds: 6);

  static final ValueNotifier<FluxerServerState> startup = ValueNotifier(FluxerServerState.checking);

  static Future<void> checkAtStartup() async {
    startup.value = FluxerServerState.checking;
    final dio = Dio(BaseOptions(connectTimeout: timeout, receiveTimeout: timeout, sendTimeout: timeout, validateStatus: (_) => true));
    try {
      final res = await dio.get<dynamic>('$fluxerHubUrl/up').timeout(timeout);
      final code = res.statusCode ?? 0;
      startup.value = code >= 200 && code < 500 ? FluxerServerState.ready : FluxerServerState.down;
    } catch (_) {
      startup.value = FluxerServerState.down;
    } finally {
      dio.close(force: true);
    }
  }
}
