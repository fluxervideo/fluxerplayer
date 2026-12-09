// FluxerPlayer: control remoto desde el Hub. Las órdenes llegan por la sesión
// del servidor (un SendString con el argumento «FluxerRemote»); mientras
// alguien mira este aparato en el Hub, la app le manda su estado: pantalla,
// ajustes y datos del aparato. Cambiar algo desde aquí es como cambiarlo en
// la app.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:server_core/server_core.dart' show DeviceInfo;

import '../../data/services/log_service.dart';
import '../../data/services/plugin_sync_service.dart';
import '../../data/services/synced_fields.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/navigation/home_refresh_bus.dart';
import '../../ui/screensaver/screensaver_controller.dart';
import '../../util/platform_detection.dart';
import '../fluxer_build_info.dart';
import '../fluxer_locks.dart';
import '../home/fluxer_home_layout.dart';
import '../hub/fluxer_hub_client.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_update_gate.dart';

class FluxerRemote {
  FluxerRemote._();

  static final FluxerRemote instance = FluxerRemote._();

  /// Lo que entiende esta versión; el Hub solo manda órdenes a quien lo ha
  /// dicho (hello).
  static const protocol = 1;

  /// El argumento del SendString que lleva la orden.
  static const argument = 'FluxerRemote';

  static const _maxText = 500;
  static const _heartbeat = Duration(seconds: 20);

  final _getIt = GetIt.instance;
  DateTime? _watchUntil;
  Timer? _beat;
  Timer? _debounce;
  bool _listening = false;
  String? _helloFor;
  String? _lastRoute;

  /// Ajustes del aparato que no se sincronizan, pero que se pueden ver y
  /// cambiar: clave en el Hub → preferencia.
  static final Map<String, Preference<dynamic>> _local = {
    'local.hardwareDecoding': UserPreferences.hardwareDecoding,
    'local.playbackEngine': UserPreferences.playbackEnginePreference,
    'local.hardwareRendering': UserPreferences.useHardwareRendering,
    'local.refreshRateSwitching': UserPreferences.refreshRateSwitchingBehavior,
    'local.hdrSwitching': UserPreferences.autoHdrSwitchingBehavior,
    'local.passthroughMode': UserPreferences.audioPassthroughMode,
    'local.passthroughOutput': UserPreferences.audioPassthroughOutput,
    'local.ac3Passthrough': UserPreferences.ac3PassthroughEnabled,
    'local.eac3Passthrough': UserPreferences.eac3PassthroughEnabled,
    'local.dtsPassthrough': UserPreferences.dtsCorePassthroughEnabled,
    'local.dtsHdPassthrough': UserPreferences.dtsHdPassthroughEnabled,
  };

  static const _betaKey = 'fluxer.betaUpdates';

  bool get _watched {
    final until = _watchUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  String? get _deviceId =>
      _getIt.isRegistered<DeviceInfo>() ? _getIt<DeviceInfo>().id : null;

  /// Al abrir la sesión: le dice al Hub que este aparato acepta órdenes.
  /// Una vez por usuario y arranque.
  Future<void> hello({int attempt = 0}) async {
    if (kIsWeb) return;
    final deviceId = _deviceId;
    final owner = FluxerHubClient.activeOwner;
    if (deviceId == null || _helloFor == owner && owner != null) return;
    final ok = owner != null &&
        await FluxerHubClient.instance.remote('hello', {
          'device_id': deviceId,
          'protocol': protocol,
          'app_version': fluxerVersion,
          'platform': _platform,
        });
    if (ok) {
      _helloFor = owner;
    } else if (attempt < 3) {
      // Al entrar puede que el token del Hub aún no esté.
      Timer(Duration(seconds: 30 * (attempt + 1)), () => unawaited(hello(attempt: attempt + 1)));
    }
  }

  /// Una orden del Hub (el texto del argumento [argument]).
  Future<void> handle(String raw) async {
    Map<String, dynamic> command;
    try {
      command = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }
    final id = command['id']?.toString();
    final op = command['op'];
    String? error;
    var withSystem = false;
    try {
      switch (op) {
        case 'watch':
          final ttl = (command['ttl'] is int ? command['ttl'] as int : 60).clamp(15, 300);
          final wasWatched = _watched;
          _watchUntil = DateTime.now().add(Duration(seconds: ttl));
          _startListening();
          withSystem = !wasWatched || command['system'] == true;
        case 'unwatch':
          _stop();
          return;
        case 'set':
          error = await _set(command['key']?.toString(), command['value']);
        case 'nav':
          error = _navigate(command['to']?.toString(), command['item']?.toString());
        case 'action':
          final name = command['name']?.toString();
          error = await _action(name);
          withSystem = name == 'system';
        default:
          error = 'unknown';
      }
    } catch (e) {
      error = 'failed';
    }
    if (op != 'watch' && !_watched) {
      // Una orden sin nadie mirando: solo la respuesta.
      await _send(full: false, result: {'id': ?id, 'ok': error == null, 'error': ?error});
      return;
    }
    await _send(full: true, system: withSystem, result: id == null ? null : {'id': id, 'ok': error == null, 'error': ?error});
  }

  void _startListening() {
    _beat?.cancel();
    _beat = Timer.periodic(_heartbeat, (_) {
      if (!_watched) {
        _stop();
        return;
      }
      final route = _route;
      unawaited(_send(full: route != _lastRoute));
    });
    if (_listening) return;
    _listening = true;
    if (_getIt.isRegistered<UserPreferences>()) _getIt<UserPreferences>().addListener(_changed);
    appRouter.routerDelegate.addListener(_changed);
  }

  void _stop() {
    _watchUntil = null;
    _beat?.cancel();
    _beat = null;
    _debounce?.cancel();
    if (!_listening) return;
    _listening = false;
    if (_getIt.isRegistered<UserPreferences>()) _getIt<UserPreferences>().removeListener(_changed);
    appRouter.routerDelegate.removeListener(_changed);
  }

  /// Algo ha cambiado en la app (un ajuste o la pantalla): al Hub enseguida.
  void _changed() {
    if (!_watched) {
      _stop();
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () => unawaited(_send(full: true)));
  }

  Future<void> _send({required bool full, bool system = false, Map<String, dynamic>? result}) async {
    final deviceId = _deviceId;
    if (deviceId == null) return;
    final route = _route;
    _lastRoute = route;
    await FluxerHubClient.instance.remote('state', {
      'device_id': deviceId,
      'protocol': protocol,
      'app_version': fluxerVersion,
      'platform': _platform,
      'ui': _ui,
      'route': ?route,
      'watching': _watched,
      if (full) 'settings': _settings(),
      if (system) 'system': await _system(),
      'result': ?result,
    });
  }

  String? get _route {
    try {
      final router = appRouter;
      return router.routerDelegate.currentConfiguration.isEmpty
          ? router.routeInformationProvider.value.uri.path
          : router.state.uri.path;
    } catch (_) {
      return null;
    }
  }

  static String get _platform => kIsWeb ? 'web' : Platform.operatingSystem;

  String get _ui {
    final profile = _getIt.isRegistered<PluginSyncService>() ? _getIt<PluginSyncService>().currentDeviceProfile : null;
    return profile ?? (PlatformDetection.isTV ? 'tv' : PlatformDetection.isMobile ? 'mobile' : 'desktop');
  }

  // --- Ajustes ---------------------------------------------------------

  static bool _secret(String key) => key.toLowerCase().contains('apikey');

  List<Map<String, dynamic>> _settings() {
    if (!_getIt.isRegistered<UserPreferences>() || !_getIt.isRegistered<PluginSyncService>()) return const [];
    final prefs = _getIt<UserPreferences>();
    final sync = _getIt<PluginSyncService>();
    final list = <Map<String, dynamic>>[];
    for (final field in syncedFields) {
      if (field.receiveOnly || _secret(field.serverKey)) continue;
      Object? value;
      try {
        value = sync.fluxerEncodeSynced(field);
      } catch (_) {
        continue;
      }
      list.add(_entry(
        field.serverKey,
        _typeOf(field.codec),
        value,
        options: field.codec == SyncCodec.enumName ? field.enumValues?.map(enumToWire).toList() : null,
        locked: fluxerIsLocked(field.pref.key),
      ));
    }
    _local.forEach((key, pref) {
      final value = prefs.get(pref);
      list.add(_entry(
        key,
        value is Enum ? 'enum' : value is bool ? 'bool' : value is int ? 'int' : value is double ? 'num' : 'text',
        value is Enum ? value.name : value,
        options: pref is EnumPreference ? pref.values.map((e) => e.name).toList() : null,
        locked: fluxerIsLocked(pref.key),
      ));
    });
    list.add(_entry(_betaKey, 'bool', FluxerBetaChannel.enabled));
    return list;
  }

  static Map<String, dynamic> _entry(String key, String type, Object? value, {List<String>? options, bool locked = false}) {
    var readOnly = false;
    if (value is String && value.length > _maxText) {
      value = value.substring(0, _maxText);
      readOnly = true;
    }
    if (value is List && jsonEncode(value).length > _maxText) {
      value = value.take(20).toList();
      readOnly = true;
    }
    return {
      'k': key,
      't': type,
      'v': value,
      'o': ?options,
      if (locked) 'l': true,
      if (readOnly) 'ro': true,
    };
  }

  static String _typeOf(SyncCodec codec) => switch (codec) {
    SyncCodec.boolean => 'bool',
    SyncCodec.integer || SyncCodec.textAsInt => 'int',
    SyncCodec.decimal => 'num',
    SyncCodec.enumName => 'enum',
    SyncCodec.colorAsText => 'color',
    SyncCodec.csvList => 'list',
    SyncCodec.text || SyncCodec.intAsText => 'text',
  };

  /// Cambia un ajuste como si lo cambiara el usuario: se guarda en el aparato
  /// y, si se sincroniza, va al Hub igual que siempre. Null si ha ido bien.
  Future<String?> _set(String? key, Object? value) async {
    if (key == null || !_getIt.isRegistered<UserPreferences>()) return 'invalid';
    final prefs = _getIt<UserPreferences>();
    if (key == _betaKey) {
      if (value is! bool) return 'invalid';
      await FluxerBetaChannel.setEnabled(value);
      if (value) unawaited(fluxerCheckForUpdate());
      return null;
    }
    final local = _local[key];
    if (local != null) {
      if (fluxerIsLocked(local.key)) return 'locked';
      final decoded = _decodeLocal(local, value);
      if (decoded == null) return 'invalid';
      await prefs.set<dynamic>(local, decoded);
      return null;
    }
    if (_secret(key) || !_getIt.isRegistered<PluginSyncService>()) return 'invalid';
    SyncedField? field;
    for (final f in syncedFields) {
      if (f.serverKey == key) {
        field = f;
        break;
      }
    }
    if (field == null || field.receiveOnly) return 'unknown';
    if (fluxerIsLocked(field.pref.key)) return 'locked';
    final decoded = _getIt<PluginSyncService>().fluxerDecodeSynced(field, value);
    if (decoded == null) return 'invalid';
    await prefs.set<dynamic>(field.pref, decoded);
    return null;
  }

  static Object? _decodeLocal(Preference<dynamic> pref, Object? value) {
    if (pref is EnumPreference) {
      for (final e in pref.values) {
        if (e.name == value) return e;
      }
      return null;
    }
    final current = pref.defaultValue;
    if (current is bool) return value is bool ? value : null;
    if (current is int) return value is num ? value.toInt() : null;
    if (current is double) return value is num ? value.toDouble() : null;
    if (current is String) return value is String && value.length <= 4000 ? value : null;
    return null;
  }

  // --- Navegación y acciones -------------------------------------------

  String? _navigate(String? to, String? item) {
    _wake();
    final router = appRouter;
    switch (to) {
      case 'home':
        router.go(Destinations.home);
      case 'search':
        unawaited(router.push(Destinations.search));
      case 'settings':
        unawaited(router.push(Destinations.settings));
      case 'favorites':
        unawaited(router.push(Destinations.allFavorites));
      case 'back':
        unawaited(router.routerDelegate.navigatorKey.currentState?.maybePop());
      case 'item':
        if (item == null || item.isEmpty || item.length > 100) return 'invalid';
        unawaited(router.push(Destinations.item(item)));
      default:
        return 'unknown';
    }
    return null;
  }

  Future<String?> _action(String? name) async {
    switch (name) {
      case 'reload_home':
        await FluxerHomeLayout.refresh(minAge: Duration.zero);
        homeRefreshBus.request(newMediaBar: true);
      case 'clear_image_cache':
        PaintingBinding.instance.imageCache
          ..clear()
          ..clearLiveImages();
        try {
          await DefaultCacheManager().emptyCache();
        } catch (_) {}
      case 'check_update':
        await fluxerCheckForUpdate();
      case 'wake':
        _wake();
      case 'system':
        break;
      case 'send_logs':
        final deviceId = _deviceId;
        if (deviceId == null || !_getIt.isRegistered<LogService>()) return 'failed';
        final ok = await FluxerHubClient.instance.remote('logs', {
          'device_id': deviceId,
          'log': _getIt<LogService>().exportText(maxEntries: 2000),
        });
        if (!ok) return 'failed';
      default:
        return 'unknown';
    }
    return null;
  }

  void _wake() {
    if (!_getIt.isRegistered<ScreensaverController>()) return;
    final screensaver = _getIt<ScreensaverController>();
    screensaver.dismissIfVisible();
    screensaver.notifyInteraction();
  }

  // --- Datos del aparato -----------------------------------------------

  Future<Map<String, dynamic>> _system() async {
    final info = <String, dynamic>{
      'app_version': fluxerVersion,
      'moonfin_base': fluxerMoonfinBase,
      'platform': _platform,
      'ui': _ui,
    };
    try {
      final view = PlatformDispatcher.instance.views.firstOrNull;
      if (view != null) {
        final size = view.physicalSize;
        info['screen'] = '${size.width.round()}×${size.height.round()}';
        info['pixel_ratio'] = double.parse(view.devicePixelRatio.toStringAsFixed(2));
      }
      info['locale'] = PlatformDispatcher.instance.locale.toLanguageTag();
      info['timezone'] = DateTime.now().timeZoneName;
      info['hdr10'] = PlatformDetection.supportsHdr10;
      info['dolby_vision'] = PlatformDetection.supportsDolbyVision;
      final cache = PaintingBinding.instance.imageCache;
      info['image_cache_mb'] = (cache.currentSizeBytes / (1024 * 1024)).round();
    } catch (_) {}
    try {
      final network = await Connectivity().checkConnectivity();
      info['network'] = network.map((r) => r.name).where((n) => n != 'none').toList();
    } catch (_) {}
    if (kIsWeb) return info;
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await plugin.androidInfo;
        info.addAll({
          'model': '${a.manufacturer} ${a.model}',
          'device': a.device,
          'os': 'Android ${a.version.release}',
          'sdk': a.version.sdkInt,
          'security_patch': ?a.version.securityPatch,
          'abis': a.supportedAbis,
          'ram_mb': a.physicalRamSize,
          'ram_free_mb': a.availableRamSize,
          'low_ram': a.isLowRamDevice,
          'disk_free_mb': a.freeDiskSize ~/ (1024 * 1024),
          'disk_total_mb': a.totalDiskSize ~/ (1024 * 1024),
          'physical': a.isPhysicalDevice,
          'tv': a.systemFeatures.contains('android.software.leanback'),
        });
      } else if (Platform.isWindows) {
        final w = await plugin.windowsInfo;
        info.addAll({
          'model': w.computerName,
          'os': '${w.productName} ${w.displayVersion} (${w.buildNumber})',
          'cores': w.numberOfCores,
          'ram_mb': w.systemMemoryInMegabytes,
        });
      } else {
        info['os'] = Platform.operatingSystemVersion;
      }
      info['cpus'] ??= Platform.numberOfProcessors;
    } catch (_) {
      info['os'] ??= Platform.operatingSystemVersion;
    }
    return info;
  }
}
