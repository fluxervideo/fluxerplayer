// FluxerPlayer: lo que pasa en la app (actualizaciones y errores) va al Hub,
// al historial de la cuenta, para saber por qué falla algo. Se guarda antes
// de mandarlo: si la app se cierra (al instalar, por ejemplo) se manda al
// volver a abrirla.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fluxer_build_info.dart';
import 'fluxer_hub_client.dart';

class FluxerEvents {
  FluxerEvents._();

  static const _pendingKey = 'fluxer_pending_events';
  static const _lastVersionKey = 'fluxer_last_version';
  static const _maxPending = 50;
  static const _perSend = 20;
  static const _channel = MethodChannel('fluxer/apk_installer');

  static Timer? _debounce;
  static bool _sending = false;
  static Map<String, String>? _device;
  static final _sentErrors = <String>{};

  /// Apunta un evento (los kind que acepta el Hub, AppEventController).
  static void log(String kind, {String? version, Object? message, Object? detail}) {
    if (kIsWeb) return;
    unawaited(_add({
      'kind': kind,
      'version': ?version?.replaceFirst(RegExp('^[vV]'), ''),
      'message': ?_cut(message, 2000),
      'detail': ?_cut(detail, 4000),
      'at': DateTime.now().toUtc().toIso8601String(),
    }));
  }

  /// Un error de la app; cada uno solo una vez por sesión.
  static void error(Object error, StackTrace? stack) {
    final line = error.toString().split('\n').first;
    if (_sentErrors.length >= 20 || !_sentErrors.add(line)) return;
    log('app.error', message: line, detail: stack?.toString().split('\n').take(20).join('\n'));
  }

  /// Al abrir: si se ha actualizado desde la última vez, lo apunta; recoge lo
  /// que haya apuntado Android (instalaciones) y manda lo pendiente.
  static Future<void> start() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_lastVersionKey);
      if (last != fluxerVersion) {
        await prefs.setString(_lastVersionKey, fluxerVersion);
        if (last != null) log('app.update.installed', version: fluxerVersion, message: 'desde la $last');
      }
    } catch (_) {}
    _schedule(const Duration(seconds: 10));
  }

  /// Manda lo pendiente dentro de un rato (lo que apunte Android al instalar).
  static void flushLater() => _schedule(const Duration(seconds: 60));

  /// Lo que ha apuntado Android (FluxerApkInstaller.kt), a la cola.
  static Future<void> _takeNative() async {
    if (!Platform.isAndroid) return;
    try {
      final native = await _channel.invokeListMethod<dynamic>('takeEvents');
      for (final e in native ?? const []) {
        if (e is! Map) continue;
        await _add({
          'kind': '${e['kind']}',
          'version': ?e['version']?.toString(),
          'message': ?_cut(e['message'], 2000),
          'detail': ?_cut(e['detail'], 4000),
          'at': DateTime.now().toUtc().toIso8601String(),
        }, schedule: false);
      }
    } catch (_) {}
  }

  static String? _cut(Object? value, int max) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;
    return text.length <= max ? text : text.substring(0, max);
  }

  static Future<void> _add(Map<String, dynamic> event, {bool schedule = true}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = [...?prefs.getStringList(_pendingKey), jsonEncode(event)];
      final kept = pending.length > _maxPending ? pending.sublist(pending.length - _maxPending) : pending;
      await prefs.setStringList(_pendingKey, kept);
    } catch (_) {}
    if (schedule) _schedule(const Duration(seconds: 3));
  }

  static void _schedule(Duration delay) {
    _debounce?.cancel();
    _debounce = Timer(delay, () => unawaited(flush()));
  }

  /// Manda lo pendiente; lo que no se pueda, la próxima vez.
  static Future<void> flush() async {
    if (_sending) return;
    _sending = true;
    try {
      await _takeNative();
      final prefs = await SharedPreferences.getInstance();
      var pending = prefs.getStringList(_pendingKey) ?? const <String>[];
      while (pending.isNotEmpty) {
        final batch = pending.take(_perSend).toList();
        final events = <Map<String, dynamic>>[];
        for (final e in batch) {
          try {
            events.add(Map<String, dynamic>.from(jsonDecode(e) as Map));
          } catch (_) {}
        }
        if (events.isNotEmpty && !await FluxerHubClient.instance.events({...await _deviceInfo(), 'events': events})) break;
        // Lo apuntado mientras se mandaba se queda.
        final now = prefs.getStringList(_pendingKey) ?? const <String>[];
        pending = now.length >= batch.length ? now.sublist(batch.length) : const <String>[];
        await prefs.setStringList(_pendingKey, pending);
      }
    } catch (_) {
    } finally {
      _sending = false;
    }
  }

  static Future<Map<String, String>> _deviceInfo() async {
    final cached = _device;
    if (cached != null) return cached;
    final info = <String, String>{'platform': Platform.operatingSystem};
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await plugin.androidInfo;
        info['os'] = 'Android ${a.version.release} (SDK ${a.version.sdkInt})';
        info['model'] = '${a.manufacturer} ${a.model}';
      } else if (Platform.isWindows) {
        final w = await plugin.windowsInfo;
        info['os'] = '${w.productName} ${w.displayVersion} (${w.buildNumber})';
      } else {
        info['os'] = Platform.operatingSystemVersion;
      }
    } catch (_) {
      info['os'] = Platform.operatingSystemVersion;
    }
    info.updateAll((_, v) => v.length > 120 ? v.substring(0, 120) : v);
    return _device = info;
  }
}
