// FluxerPlayer: control remoto desde el Hub. Las órdenes llegan por la
// conexión directa con el Hub (fluxer_direct.dart) o, si no la hay, por la
// sesión del servidor (un SendString con el argumento «FluxerRemote»); mientras
// alguien mira este aparato en el Hub, la app le manda su estado: pantalla,
// ajustes y datos del aparato. Cambiar algo desde aquí es como cambiarlo en
// la app.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui show ImageByteFormat;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart' show ThemeRegistry;
import 'package:path_provider/path_provider.dart';
import 'package:server_core/server_core.dart' show DeviceInfo, MediaServerClient, PlayMessage;

import '../group/fluxer_group_room_screen.dart';
import '../../auth/repositories/server_repository.dart';
import '../../auth/repositories/session_repository.dart';
import '../../auth/store/authentication_store.dart';
import '../../data/models/aggregated_item.dart';
import '../../data/models/aggregated_library.dart';
import '../../data/repositories/item_mutation_repository.dart';
import '../../data/services/app_update_service.dart';
import '../../data/services/item_membership_service.dart';
import '../../playback/media_browse_service.dart';
import '../../ui/widgets/app_update_dialog.dart';
import '../app_login/fluxer_profiles_screen.dart';
import '../hub/fluxer_companions.dart';
import '../hub/fluxer_install.dart';
import '../hub/fluxer_recharge_screen.dart';
import '../hub/fluxer_report_dialog.dart';
import '../hub/fluxer_speed_test_screen.dart';
import '../update/fluxer_android_update.dart';
import '../update/fluxer_apk_asset.dart';
import '../update/fluxer_background_update.dart';
import '../server_message/fluxer_server_message.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../../data/repositories/user_views_repository.dart';
import '../../data/services/library_scope_service.dart';
import '../../data/services/log_service.dart';
import '../../l10n/current_app_localizations.dart';
import '../../ui/widgets/settings/settings_panel.dart';
import '../../ui/widgets/shuffle_overlay.dart';
import '../../ui/widgets/user_menu_dialog.dart';
import '../../util/game_library.dart';
import '../../util/live_tv_library.dart';
import '../fluxer_routes.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_account_screen.dart';
import '../platforms/fluxer_platforms_screen.dart';
import '../topics/fluxer_topics.dart';
import '../topics/fluxer_topics_screen.dart';
import '../../data/services/plugin_sync_service.dart';
import '../../data/services/synced_fields.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/navigation/home_refresh_bus.dart';
import '../../ui/screensaver/screensaver_controller.dart';
import '../screensaver/fluxer_screensaver.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../../util/platform_detection.dart';
import '../app_login/fluxer_login_service.dart';
import '../fluxer_build_info.dart';
import '../fluxer_locks.dart';
import '../home/fluxer_home_layout.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_watcher.dart';
import '../hub/fluxer_servers.dart';
import 'fluxer_assist_dialogs.dart';
import 'fluxer_direct.dart';
import 'fluxer_live.dart';
import '../theme/fluxer_theme_catalog.dart';
import '../theme/fluxer_themes.dart';
import '../update/fluxer_auto_install.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_update_gate.dart';
import '../home_new/fluxer_page_menu.dart';

class FluxerRemote {
  FluxerRemote._();

  static final FluxerRemote instance = FluxerRemote._();

  /// Lo que entiende esta versión; el Hub solo manda órdenes a quien lo ha
  /// dicho (hello).
  static const protocol = 9;

  /// El argumento del SendString que lleva la orden.
  static const argument = 'FluxerRemote';

  /// El aviso en la app de que un administrador la está revisando: mientras
  /// dure el permiso de asistencia (o lo pida una versión anterior del Hub).
  static final ValueNotifier<bool> notice = ValueNotifier(false);

  /// La app entera (rutas, diálogos y menús), para la captura de pantalla.
  /// Solo la propia app: nada del sistema ni de otras apps.
  static final GlobalKey captureKey = GlobalKey(debugLabel: 'fluxer-remote-capture');

  static const _maxText = 500;
  static const _maxShot = 2900 * 1024;
  static const _heartbeat = Duration(seconds: 20);

  final _getIt = GetIt.instance;
  DateTime? _watchUntil;
  Timer? _beat;
  Timer? _debounce;
  bool _listening = false;
  String? _helloFor;
  String? _lastRoute;
  List<AggregatedLibrary> _libraries = const [];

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
  static const _autoInstallKey = 'fluxer.autoInstall';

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
    final res = owner == null
        ? null
        : await FluxerHubClient.instance.remoteJson('hello', {
            'device_id': deviceId,
            'protocol': protocol,
            'app_version': fluxerVersion,
            'platform': _platform,
          });
    final ok = res != null;
    if (ok) {
      _helloFor = owner;
      final direct = res['direct'];
      if (direct is Map) {
        FluxerDirect.instance.start(config: Map<String, dynamic>.from(direct), deviceId: deviceId, owner: owner);
      }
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
    // Protocolo 8: han cambiado sus logros o avatares. No hay nada que responder.
    if (op == 'rewards') {
      await FluxerHubWatcher.rewardsChanged(
        won: (command['new'] as num?)?.toInt() ?? 0,
        unseen: (command['unseen'] as num?)?.toInt() ?? 0,
      );
      return;
    }
    String? error;
    var withSystem = false;
    var withLists = false;
    var withFavorites = false;
    Map<String, dynamic>? extra;
    try {
      switch (op) {
        case 'watch':
          final ttl = (command['ttl'] is int ? command['ttl'] as int : 60).clamp(15, 300);
          final wasWatched = _watched;
          _watchUntil = DateTime.now().add(Duration(seconds: ttl));
          _startListening();
          withSystem = !wasWatched || command['system'] == true;
          withLists = withSystem;
        case 'unwatch':
          _stop();
          return;
        case 'set':
          error = await _set(command['key']?.toString(), command['value']);
        case 'nav':
          error = command['to'] == 'menu'
              ? await _menuOpen(command['item']?.toString())
              : _navigate(command['to']?.toString(), command['item']?.toString());
        case 'action':
          final name = command['name']?.toString();
          error = await _action(name);
          withSystem = name == 'system';
          withLists = withSystem;
        case 'notice':
          notice.value = command['on'] == true;
        case 'grant_request':
          final code = command['code']?.toString() ?? '';
          if (!RegExp(r'^\d{4}$').hasMatch(code)) {
            error = 'failed';
          } else {
            FluxerAssistDialogs.showRequest(code, onDeny: () => unawaited(endGrant('denied')));
          }
        case 'grant':
          FluxerAssistDialogs.closeRequest();
          notice.value = command['on'] == true;
        case 'screenshot':
          error = await _screenshot();
        case 'live':
          error = _live(command['on'] == true, command['ttl'] is int ? command['ttl'] as int : 45);
        case 'favorites':
          withFavorites = true;
        case 'theme':
          error = await _theme(command['theme']?.toString());
          withLists = true;
        case 'account':
          error = await _switchAccount(command['account']?.toString());
          withLists = true;
        case 'add_account':
          error = await _addAccount(command['secret']?.toString());
          withLists = true;
        // Protocolo 5.
        case 'screen':
          error = await _openScreen(command);
        case 'group':
          error = _openGroup(command['code']?.toString());
        case 'play':
          error = await _play(command['item']?.toString(), fromStart: command['from_start'] == true);
        case 'mark':
          error = await _mark(command['item']?.toString(), played: command['played'], favorite: command['favorite']);
          withFavorites = command['favorite'] is bool;
        case 'browse':
          final (failure, data) = await _browse(command['what']?.toString(), command['item']?.toString());
          error = failure;
          extra = data;
        case 'account_remove':
          error = await _removeAccount(command['account']?.toString());
          withLists = true;
        case 'server_remove':
          error = await _removeServer(command['server']?.toString());
          withLists = true;
        case 'sign_out':
          error = await _signOut();
        default:
          error = 'unknown';
      }
    } catch (e) {
      error = 'failed';
    }
    if (op != 'watch' && !_watched) {
      // Una orden sin nadie mirando: solo la respuesta.
      await _send(full: false, favorites: withFavorites, extra: extra, result: {'id': ?id, 'ok': error == null, 'error': ?error});
      return;
    }
    await _send(full: true, system: withSystem, lists: withLists, favorites: withFavorites, extra: extra, result: id == null ? null : {'id': id, 'ok': error == null, 'error': ?error});
  }

  /// El usuario deniega el permiso de asistencia ('denied') o lo corta desde
  /// el aviso ('closed'): fuera el aviso y el Hub lo sabe enseguida.
  Future<void> endGrant(String status) async {
    notice.value = false;
    final deviceId = _deviceId;
    if (deviceId == null) return;
    await FluxerHubClient.instance.remote('grant', {'device_id': deviceId, 'status': status});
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

  Future<void> _send({
    required bool full,
    bool system = false,
    bool lists = false,
    bool favorites = false,
    Map<String, dynamic>? extra,
    Map<String, dynamic>? result,
  }) async {
    final deviceId = _deviceId;
    if (deviceId == null) return;
    final route = _route;
    _lastRoute = route;
    // Sin sesión (protocolo 6): por la instalación, sin lo que es de la cuenta.
    final anonymous = _anonymous;
    if (anonymous) {
      lists = false;
      favorites = false;
    }
    await _post('state', {
      'device_id': deviceId,
      'protocol': protocol,
      'app_version': fluxerVersion,
      'platform': _platform,
      'ui': _ui,
      'route': ?route,
      'watching': _watched,
      'notice': notice.value,
      'theme': ?_currentTheme,
      if (full) 'settings': _settings(),
      if (lists) 'themes': await _themes(),
      if (lists) 'accounts': _accounts(),
      if (lists) 'servers': _servers(),
      if (lists) 'menu': await _menu(),
      if (system) 'system': await _system(),
      if (favorites) 'favorites': await _favorites(),
      ...?extra,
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

  /// Sin sesión abierta: el Hub maneja la app por su instalación.
  bool get _anonymous => FluxerHubClient.activeOwner == null;

  /// Al Hub: con sesión, por la cuenta; sin ella, por la instalación.
  Future<bool> _post(String path, Map<String, dynamic> body) => _anonymous
      ? FluxerInstall.instance.post(path, Map.of(body)..remove('device_id'))
      : FluxerHubClient.instance.remote(path, body);

  /// Móvil, ordenador o tele (también para el alta de la instalación).
  String get uiProfile => _ui;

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
        value = field.serverKey == 'navbarPosition' ? FluxerPageMenu.home?.name ?? sync.fluxerEncodeSynced(field) : sync.fluxerEncodeSynced(field);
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
    list.addAll(_saverSettings(prefs));
    list.add(_entry(_betaKey, 'bool', FluxerBetaChannel.enabled));
    list.add(_entry(_autoInstallKey, 'bool', FluxerAutoInstall.enabled));
    return list;
  }

  // El salvapantallas (solo en el aparato): listas con sus nombres, porque
  // las categorías y los vídeos cambian en el Hub. Mismas claves que la tele.
  static const _saverKey = 'fluxerSaver';
  static const _saverCategoryKey = 'fluxerSaverCategory';
  static const _saverVideoKey = 'fluxerSaverVideo';

  static Map<String, String> _saverOptions(String key, UserPreferences prefs) {
    final category = FluxerScreensaverVideos.category(prefs.get(FluxerScreensaverVideos.categoryPreference));
    return switch (key) {
      _saverKey => {for (final v in FluxerScreensaver.available) v.name: v.label(FluxerStrings.forLanguage('es'))},
      _saverCategoryKey => {for (final c in FluxerScreensaverVideos.categories) c.id: c.name},
      _saverVideoKey => {for (final v in category?.videos ?? const <FluxerScreensaverVideo>[]) v.youtubeId: v.name},
      _ => const {},
    };
  }

  static Preference<dynamic>? _saverPref(String key) => switch (key) {
        _saverKey => FluxerScreensaver.preference,
        _saverCategoryKey => FluxerScreensaverVideos.categoryPreference,
        _saverVideoKey => FluxerScreensaverVideos.videoPreference,
        _ => null,
      };

  static List<Map<String, dynamic>> _saverSettings(UserPreferences prefs) {
    final get = prefs.get;
    final category = FluxerScreensaverVideos.category(prefs.get(FluxerScreensaverVideos.categoryPreference));
    final video = FluxerScreensaverVideos.video(
      prefs.get(FluxerScreensaverVideos.categoryPreference),
      prefs.get(FluxerScreensaverVideos.videoPreference),
    );
    final values = {
      _saverKey: FluxerScreensaver.chosen(get).name,
      _saverCategoryKey: category?.id ?? '',
      _saverVideoKey: video?.youtubeId ?? '',
    };
    return [
      for (final key in values.keys)
        if (_saverOptions(key, prefs) case final labels)
          {
            ..._entry(key, 'enum', values[key], options: labels.keys.toList(), locked: fluxerIsLocked(_saverPref(key)!.key)),
            'ol': labels,
          },
    ];
  }

  Future<String?> _setSaver(String key, Object? value, UserPreferences prefs) async {
    final pref = _saverPref(key)!;
    if (fluxerIsLocked(pref.key)) return 'locked';
    if (value is! String || !_saverOptions(key, prefs).containsKey(value)) return 'invalid';
    if (key == _saverKey) {
      await prefs.set(FluxerScreensaver.preference, FluxerScreensaver.values.byName(value));
    } else {
      await prefs.set<String>(pref as Preference<String>, value);
      // Otra categoría: su primer vídeo.
      if (key == _saverCategoryKey) await prefs.set(FluxerScreensaverVideos.videoPreference, '');
    }
    return null;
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
    if (key == _autoInstallKey) {
      if (value is! bool) return 'invalid';
      await FluxerAutoInstall.setEnabled(value);
      return null;
    }
    if (_saverPref(key) != null) return _setSaver(key, value, prefs);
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
        // Con texto, la búsqueda ya hecha (como si lo hubiera escrito).
        final query = item?.trim() ?? '';
        if (query.length > 100) return 'invalid';
        unawaited(router.push(query.isEmpty ? Destinations.search : Destinations.searchWith(query)));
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
      case 'install_update':
        return _installUpdate();
      case 'clear_cache':
        await _clearCache();
      case 'clear_data':
        return _clearData();
      case 'wake':
        _wake();
      case 'screensaver':
        // El salvapantallas existe en las teles y en el ordenador.
        if (!ScreensaverController.supported || !_getIt.isRegistered<ScreensaverController>()) return 'no_screensaver';
        _getIt<ScreensaverController>().showNow();
      case 'system':
        break;
      case 'send_logs':
        final deviceId = _deviceId;
        if (deviceId == null || !_getIt.isRegistered<LogService>()) return 'failed';
        final ok = await _post('logs', {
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

  // --- Menú -----------------------------------------------------------

  /// Lo mismo que el menú de la app (y el de perfil), para un botón por
  /// opción en el Hub: {id, label, group: menu | profile}.
  Future<List<Map<String, dynamic>>> _menu() async {
    final l10n = currentAppLocalizations();
    final f = FluxerStrings.forLanguage(l10n.localeName);
    final prefs = _getIt.isRegistered<UserPreferences>() ? _getIt<UserPreferences>() : null;
    bool on(Preference<bool> p) => prefs?.get(p) ?? true;
    final kids = prefs?.get(UserPreferences.kidsModeEnabled) ?? false;
    _libraries = await _loadLibraries();
    final liveTv = !kids && on(UserPreferences.showLiveTvButton) && _libraries.any(isLiveTvLibrary);
    Map<String, dynamic> e(String id, String label, [String group = 'menu']) => {'id': id, 'label': label, 'group': group};
    return [
      e('home', l10n.home),
      e('search', l10n.search),
      if (FluxerServers.activeIsFluxer) e('platforms', f.platforms),
      if (FluxerTopics.available) e('topics', f.topics),
      if (on(UserPreferences.showShuffleButton)) e('shuffle', l10n.shufflePickSurprise),
      if (on(UserPreferences.showGenresButton)) e('genres', l10n.genres),
      if (on(UserPreferences.showFavoritesButton)) e('favorites', l10n.favorites),
      if (liveTv) e('livetv', l10n.liveTv),
      if (!kids && on(UserPreferences.showLibrariesInToolbar))
        for (final lib in librariesForNav(_libraries, liveTv, hideLiveTv: kids)) e('lib:${lib.serverId}:${lib.id}', lib.name),
      e('settings', l10n.settings),
      e('profile', f.profileMenu, 'profile'),
      e('account', f.fluxerAccount, 'profile'),
      e('add_user', l10n.addUser, 'profile'),
    ];
  }

  Future<List<AggregatedLibrary>> _loadLibraries() async {
    try {
      final prefs = _getIt<UserPreferences>();
      if (prefs.get(UserPreferences.enableMultiServerLibraries)) {
        final libs = await _getIt<MultiServerRepository>().getAggregatedLibraries();
        return await _getIt<LibraryScopeService>().withoutHiddenLibraries(libs);
      }
      return await _getIt<UserViewsRepository>().getUserViews();
    } catch (_) {
      return _libraries;
    }
  }

  /// Abre una opción del menú como si la pulsara el usuario.
  Future<String?> _menuOpen(String? id) async {
    if (id == null || id.isEmpty || id.length > 200) return 'invalid';
    _wake();
    final router = appRouter;
    final context = router.routerDelegate.navigatorKey.currentContext;
    switch (id) {
      case 'home' || 'search' || 'favorites' || 'settings':
        return _navigate(id, null);
      // Como el menú de la app: encima del inicio, para que «atrás» e
      // «inicio» sigan funcionando después.
      case 'platforms':
        unawaited(router.push(FluxerPlatformsScreen.route));
      case 'topics':
        unawaited(router.push(FluxerTopicsScreen.route));
      case 'genres':
        unawaited(router.push(Destinations.allGenres));
      case 'livetv':
        unawaited(router.push(Destinations.liveTvGuide));
      case 'add_user':
        router.go('$fluxerLoginPath?add=1');
      case 'shuffle' || 'profile' || 'account':
        if (context == null || !context.mounted) return 'failed';
        if (id == 'shuffle') unawaited(showShuffleOverlay(context));
        if (id == 'profile') showUserMenu(context);
        if (id == 'account') unawaited(SettingsPanel.open(context, const FluxerAccountScreen()));
      default:
        if (!id.startsWith('lib:')) return 'unknown';
        if (_libraries.isEmpty) _libraries = await _loadLibraries();
        final lib = _libraries.where((l) => 'lib:${l.serverId}:${l.id}' == id).firstOrNull;
        if (lib == null) return 'unknown';
        unawaited(router.push(libraryRoute(lib.id, lib.collectionType, lib.name, serverId: lib.serverId)));
    }
    return null;
  }

  // --- Favoritos -------------------------------------------------------

  static const _favoriteTypes = ['Movie', 'Series', 'Episode', 'BoxSet', 'MusicVideo', 'Video'];

  /// Los favoritos de la cuenta abierta (los de la pantalla Favoritos), con
  /// lo justo para listarlos y abrir su ficha desde el Hub.
  Future<List<Map<String, dynamic>>> _favorites() async {
    if (!_getIt.isRegistered<MediaServerClient>()) return const [];
    try {
      final response = await _getIt<MediaServerClient>().itemsApi.getItems(
            recursive: true,
            isFavorite: true,
            includeItemTypes: _favoriteTypes,
            sortBy: 'SortName',
            sortOrder: 'Ascending',
            limit: 300,
            fields: 'ProductionYear',
          );
      return [
        for (final raw in (response['Items'] as List? ?? const []).whereType<Map>())
          {
            'id': raw['Id']?.toString() ?? '',
            'name': raw['Name']?.toString() ?? '',
            'type': raw['Type']?.toString() ?? '',
            'year': ?raw['ProductionYear'],
            'series': ?raw['SeriesName']?.toString(),
            'season': ?raw['ParentIndexNumber'],
            'episode': ?raw['IndexNumber'],
          },
      ];
    } catch (_) {
      return const [];
    }
  }

  // --- Captura, temas y cuentas ----------------------------------------

  /// Una foto de la pantalla de la app (no del sistema: no hace falta ningún
  /// permiso). El vídeo puede salir en negro.
  Future<String?> _screenshot() async {
    final deviceId = _deviceId;
    final boundary = captureKey.currentContext?.findRenderObject();
    if (deviceId == null || boundary is! RenderRepaintBoundary || !boundary.hasSize) return 'failed';
    final width = boundary.size.width;
    if (width <= 0) return 'failed';
    String? data;
    for (final target in const [1280.0, 800.0]) {
      final image = await boundary.toImage(pixelRatio: target / width);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return 'failed';
      data = base64Encode(bytes.buffer.asUint8List());
      if (data.length <= _maxShot) break;
      data = null;
    }
    if (data == null) return 'too_big';
    final ok = await _post('screenshot', {'device_id': deviceId, 'mime': 'image/png', 'data': data});
    return ok ? null : 'failed';
  }

  /// El directo: imágenes pequeñas mientras el Hub lo renueve.
  String? _live(bool on, int ttl) {
    final deviceId = _deviceId;
    if (!on) {
      FluxerLive.instance.stop();
      return null;
    }
    if (deviceId == null) return 'failed';
    FluxerLive.instance.start(
      ttl: ttl,
      captureKey: captureKey,
      send: (jpeg) => _anonymous
          ? FluxerInstall.instance.postBytes('live', jpeg)
          : FluxerHubClient.instance.remoteBytes('live', jpeg, deviceId),
    );
    return null;
  }

  /// El tema Fluxer puesto (f:); sin ninguno, los colores de la app (b:).
  String? get _currentTheme {
    if (!_getIt.isRegistered<UserPreferences>()) return null;
    if (FluxerThemes.inUse) return 'f:${FluxerThemes.choice}';
    final custom = _getIt<UserPreferences>().get(UserPreferences.customThemeId);
    return 'b:${custom.isNotEmpty ? custom : ThemeRegistry.active.id}';
  }

  /// Los temas Fluxer (f:), las combinaciones de colores (b:) y las guardadas
  /// en la cuenta (s:).
  Future<List<Map<String, dynamic>>> _themes() async {
    if (FluxerThemes.inUse) await FluxerThemeCatalog.loadSaved();
    return [
      if (FluxerThemes.today case final today?) {'id': 'f:${FluxerThemes.dynamicId}', 'name': 'Dinámico (${today.name})', 'group': 'fluxer'},
      for (final theme in FluxerThemes.selectable) {'id': 'f:${theme.id}', 'name': theme.name, 'group': 'fluxer'},
      for (final spec in FluxerThemes.palettes)
        {'id': 'b:${spec.id}', 'name': spec.displayName, 'group': ThemeRegistry.builtInIds.contains(spec.id) ? 'app' : 'store'},
      for (final saved in FluxerThemeCatalog.saved.value) {'id': 's:${saved.id}', 'name': saved.name, 'group': 'saved'},
    ];
  }

  /// Pone un tema, o solo sus colores, como si lo eligiera el usuario en
  /// Ajustes › Tema.
  Future<String?> _theme(String? id) async {
    if (id == null || !_getIt.isRegistered<UserPreferences>()) return 'failed';
    if (id.startsWith('f:')) {
      final choice = id.substring(2);
      if (FluxerThemes.byChoice(choice) == null) return 'unknown';
      await FluxerThemes.choose(choice);
      return null;
    }
    if (id.startsWith('s:')) {
      if (!FluxerThemes.inUse) return 'failed';
      if (FluxerThemeCatalog.saved.value.isEmpty) await FluxerThemeCatalog.loadSaved();
      final saved = FluxerThemeCatalog.saved.value.where((t) => 's:${t.id}' == id).firstOrNull;
      if (saved == null || !ThemeRegistry.availableThemes.containsKey(saved.palette)) return 'unknown';
      await FluxerThemes.setOptions({'palette': saved.palette, 'focusColor': saved.focus});
      return null;
    }
    final themeId = id.startsWith('b:') ? id.substring(2) : id;
    if (!ThemeRegistry.availableThemes.containsKey(themeId)) return 'unknown';
    if (FluxerThemes.inUse) {
      await FluxerThemes.setOption('palette', themeId);
      return null;
    }
    final context = appRouter.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return 'failed';
    await AppThemeScope.of(context).applyThemeById(_getIt<UserPreferences>(), themeId);
    return null;
  }

  /// Las cuentas de Fluxer guardadas en este aparato (las de «¿Quién va a
  /// ver?»), con la que está abierta.
  List<Map<String, dynamic>> _accounts() {
    if (!_getIt.isRegistered<ServerRepository>() || !_getIt.isRegistered<AuthenticationStore>()) return const [];
    final session = _getIt.isRegistered<SessionRepository>() ? _getIt<SessionRepository>() : null;
    final auth = _getIt<AuthenticationStore>();
    final list = <Map<String, dynamic>>[];
    for (final server in _getIt<ServerRepository>().servers) {
      if (!FluxerServers.contains(server.id)) continue;
      for (final user in auth.getUsers(server.id)) {
        if (FluxerServers.hasUsers && !FluxerServers.isFluxerUser(server.id, user.id)) continue;
        list.add({
          'id': '${server.id}:${user.id}',
          'name': user.name,
          'server': server.name,
          'active': session?.activeServerId == server.id && session?.activeUserId == user.id,
        });
      }
    }
    return list;
  }

  /// Abre otra de las cuentas guardadas, como al elegirla en «¿Quién va a
  /// ver?». Si su sesión ya no vale, pide una nueva al Hub.
  Future<String?> _switchAccount(String? id) async {
    final account = _accounts().where((a) => a['id'] == id).firstOrNull;
    if (account == null || !_getIt.isRegistered<SessionRepository>()) return 'unknown';
    if (account['active'] == true) return null;
    final separator = id!.indexOf(':');
    final serverId = id.substring(0, separator);
    final userId = id.substring(separator + 1);
    _wake();
    if (await _getIt<SessionRepository>().switchCurrentSession(serverId: serverId, userId: userId)) {
      appRouter.go('${Destinations.startup}?bootstrap=1');
      return null;
    }
    final service = FluxerLoginService();
    final session = await service.sessionFromHub(serverId: serverId, userId: userId);
    final result = session == null ? null : await service.complete(session);
    if (result == null || !result.switched) return 'failed';
    appRouter.go(Destinations.home);
    return null;
  }

  /// Una cuenta nueva que el Hub ya ha aceptado para este aparato: se recoge
  /// con el secreto (un solo uso) y se entra en ella, como con el código.
  Future<String?> _addAccount(String? secret) async {
    if (secret == null || secret.isEmpty || secret.length > 200) return 'invalid';
    final service = FluxerLoginService();
    final poll = await service.poll(secret);
    final session = poll.session;
    if (poll.status != FluxerLoginStatus.approved || session == null) return 'expired';
    _wake();
    final result = await service.complete(session);
    if (result == null) return 'failed';
    if (result.switched) appRouter.go(Destinations.home);
    return null;
  }

  /// «Ver en la tele» (protocolo 9): entra en la sala de ese código.
  String? _openGroup(String? code) {
    if (code == null || !RegExp(r'^\d{6}$').hasMatch(code)) return 'invalid';
    _wake();
    appRouter.go(Destinations.home);
    unawaited(appRouter.push('${FluxerGroupRoomScreen.route}?code=$code'));
    return null;
  }

  // --- Pantallas, reproducir y títulos (protocolo 5) ---------------------

  /// Abre una pantalla de Fluxer: la recarga (con el método y el importe, si
  /// vienen), el test de velocidad, la cuenta o avisar de un problema.
  Future<String?> _openScreen(Map<String, dynamic> command) async {
    _wake();
    final context = appRouter.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return 'failed';
    switch (command['name']) {
      case 'recharge':
        final method = command['method']?.toString();
        final amount = command['amount'];
        unawaited(openFluxerRecharge(
          context,
          method: method != null && method.isNotEmpty && method.length <= 40 ? method : null,
          amount: amount is num && amount > 0 && amount <= 1000 ? amount.toDouble() : null,
        ));
      case 'speed_test':
        unawaited(SettingsPanel.open(context, const FluxerSpeedTestScreen()));
      case 'account':
        unawaited(SettingsPanel.open(context, const FluxerAccountScreen()));
      case 'report':
        final item = await _loadItem(command['item']?.toString());
        if (item == null) return 'unknown';
        if (!context.mounted) return 'failed';
        unawaited(showFluxerReportDialog(context, item));
      default:
        return 'unknown';
    }
    return null;
  }

  Future<AggregatedItem?> _loadItem(String? id) async {
    if (id == null || id.isEmpty || id.length > 100 || !_getIt.isRegistered<MediaServerClient>()) return null;
    try {
      final raw = await _getIt<MediaServerClient>().itemsApi.getItem(id);
      final serverId = _getIt.isRegistered<SessionRepository>() ? _getIt<SessionRepository>().activeServerId : null;
      return AggregatedItem(id: id, serverId: serverId ?? '', rawData: raw);
    } catch (_) {
      return null;
    }
  }

  static List<Map<String, dynamic>> _items(Map<String, dynamic> response) =>
      (response['Items'] as List? ?? const []).whereType<Map>().map((m) => m.cast<String, dynamic>()).toList();

  /// Reproduce un título por donde se quedó (o desde el principio). Una
  /// serie, por el episodio que toca; una temporada, por el primero sin ver.
  Future<String?> _play(String? id, {required bool fromStart}) async {
    final item = await _loadItem(id);
    if (item == null) return 'unknown';
    final api = _getIt<MediaServerClient>().itemsApi;
    var target = item.rawData;
    final type = target['Type']?.toString();
    if (type == 'Series' || type == 'Season') {
      final seriesId = type == 'Series' ? item.id : target['SeriesId']?.toString();
      if (seriesId == null) return 'unknown';
      Map<String, dynamic>? next;
      try {
        if (type == 'Series') {
          next = _items(await api.getNextUp(seriesId: seriesId, limit: 1, fields: 'UserData')).firstOrNull;
        }
        if (next == null) {
          final episodes = _items(await api.getEpisodes(seriesId, seasonId: type == 'Season' ? item.id : null, fields: 'UserData'));
          next = episodes.where((e) => (e['UserData'] as Map?)?['Played'] != true).firstOrNull ?? episodes.firstOrNull;
        }
      } catch (_) {
        return 'failed';
      }
      if (next == null) return 'unknown';
      target = next;
    }
    final targetId = target['Id']?.toString() ?? item.id;
    final userData = target['UserData'];
    final ticks = fromStart || userData is! Map || userData['Played'] == true
        ? null
        : (userData['PlaybackPositionTicks'] as num?)?.toInt();
    if (!_getIt.isRegistered<SessionRepository>()) return 'failed';
    _wake();
    unawaited(_getIt<SessionRepository>().handleHubPlay(
      PlayMessage(itemIds: [targetId], startPositionTicks: ticks != null && ticks > 0 ? ticks : null),
      serverId: item.serverId.isEmpty ? null : item.serverId,
    ));
    return null;
  }

  /// Visto / no visto y favorito / no favorito, como en la ficha.
  Future<String?> _mark(String? id, {Object? played, Object? favorite}) async {
    if (id == null || id.isEmpty || id.length > 100 || (played is! bool && favorite is! bool)) return 'invalid';
    if (!_getIt.isRegistered<ItemMutationRepository>()) return 'failed';
    final repo = _getIt<ItemMutationRepository>();
    if (played is bool) await repo.setPlayed(id, isPlayed: played);
    if (favorite is bool) await repo.setFavorite(id, isFavorite: favorite);
    homeRefreshBus.requestNowOrAfterNavigation();
    return null;
  }

  static Map<String, dynamic> _brief(Map<String, dynamic> raw, {bool next = false}) {
    final userData = raw['UserData'];
    final percent = userData is Map ? (userData['PlayedPercentage'] as num?)?.round() : null;
    return {
      'id': raw['Id']?.toString() ?? '',
      'name': raw['Name']?.toString() ?? '',
      'type': raw['Type']?.toString() ?? '',
      'year': ?raw['ProductionYear'],
      'series': ?raw['SeriesName']?.toString(),
      'season': ?raw['ParentIndexNumber'],
      'episode': ?raw['IndexNumber'],
      'played': userData is Map && userData['Played'] == true,
      'percent': ?percent,
      if (next) 'next': true,
    };
  }

  /// Listas para elegir qué reproducir: «Seguir viendo» (a medias y los
  /// siguientes episodios) o los episodios de una serie.
  Future<(String?, Map<String, dynamic>?)> _browse(String? what, String? id) async {
    if (!_getIt.isRegistered<MediaServerClient>()) return ('failed', null);
    final api = _getIt<MediaServerClient>().itemsApi;
    try {
      switch (what) {
        case 'resume':
          final resume = _items(await api.getResumeItems(limit: 40, fields: 'ProductionYear'));
          final next = _items(await api.getNextUp(limit: 40, fields: 'ProductionYear', enableResumable: false));
          final ids = {for (final r in resume) r['Id']};
          return (null, {
            'resume': [
              for (final r in resume) _brief(r),
              for (final n in next)
                if (!ids.contains(n['Id'])) _brief(n, next: true),
            ],
          });
        case 'episodes':
          final item = await _loadItem(id);
          if (item == null) return ('unknown', null);
          final type = item.rawData['Type']?.toString();
          final seriesId = type == 'Series' ? item.id : item.rawData['SeriesId']?.toString();
          if (seriesId == null) return ('unknown', null);
          final episodes = _items(await api.getEpisodes(seriesId, fields: 'UserData'));
          return (null, {
            'episodes': {
              'series_id': seriesId,
              'series': type == 'Series' ? item.rawData['Name']?.toString() : item.rawData['SeriesName']?.toString(),
              'items': [for (final e in episodes.take(500)) _brief(e)],
            },
          });
      }
    } catch (_) {
      return ('failed', null);
    }
    return ('unknown', null);
  }

  // --- Cuentas y servidores (protocolo 5) --------------------------------

  /// Los servidores guardados en el aparato.
  List<Map<String, dynamic>> _servers() {
    if (!_getIt.isRegistered<ServerRepository>() || !_getIt.isRegistered<AuthenticationStore>()) return const [];
    final active = _getIt.isRegistered<SessionRepository>() ? _getIt<SessionRepository>().activeServerId : null;
    final auth = _getIt<AuthenticationStore>();
    return [
      for (final server in _getIt<ServerRepository>().servers)
        {
          'id': server.id,
          'name': server.name,
          'users': auth.getUsers(server.id).length,
          'active': server.id == active,
        },
    ];
  }

  /// Quita una cuenta guardada que no es la abierta, como «Quitar» en
  /// «¿Quién va a ver?».
  Future<String?> _removeAccount(String? id) async {
    final account = _accounts().where((a) => a['id'] == id).firstOrNull;
    if (account == null) return 'unknown';
    if (account['active'] == true) return 'active';
    final separator = id!.indexOf(':');
    final server = _getIt<ServerRepository>().getServer(id.substring(0, separator));
    final userId = id.substring(separator + 1);
    final user = server == null ? null : _getIt<AuthenticationStore>().getUsers(server.id).where((u) => u.id == userId).firstOrNull;
    if (server == null || user == null) return 'unknown';
    await fluxerRemoveAccount(server, user);
    return null;
  }

  /// Quita un servidor que no es el abierto, con sus cuentas.
  Future<String?> _removeServer(String? id) async {
    if (id == null || !_getIt.isRegistered<ServerRepository>() || !_getIt.isRegistered<SessionRepository>()) return 'unknown';
    final server = _getIt<ServerRepository>().getServer(id);
    if (server == null) return 'unknown';
    if (_getIt<SessionRepository>().activeServerId == id) return 'active';
    for (final user in _getIt<AuthenticationStore>().getUsers(id)) {
      await FluxerHubClient.instance.logoutUser(serverId: id, userId: user.id);
      await FluxerServers.removeUser(id, user.id);
      await FluxerCompanions.removeFor(id, user.id);
    }
    await _getIt<SessionRepository>().removeServer(id);
    return null;
  }

  /// Cierra la sesión abierta, como en el menú del usuario. Se contesta
  /// antes: luego el Hub ya no puede hablar con esta sesión.
  Future<String?> _signOut() async {
    if (!_getIt.isRegistered<SessionRepository>()) return 'failed';
    unawaited(Future<void>.delayed(const Duration(seconds: 2), () async {
      await FluxerHubClient.instance.logout();
      await _getIt<SessionRepository>().signOutSiloAccount();
      appRouter.go(Destinations.serverSelect);
    }));
    return null;
  }

  // --- Actualizar y datos (protocolo 5) ----------------------------------

  /// Busca versión nueva (aunque estén apagados los avisos) y la instala por
  /// donde se pueda. En Android, sin preguntar si Android lo deja; si no, con
  /// su instalador, que hay que confirmar en el aparato. En Windows se
  /// reinicia con la versión nueva. Se contesta antes de instalar.
  Future<String?> _installUpdate() async {
    if (!_getIt.isRegistered<AppUpdateService>()) return 'unsupported';
    final result = await _getIt<AppUpdateService>().checkForUpdateNowDetailed();
    final update = result.update;
    if (update == null) {
      return switch (result.status) {
        DesktopUpdateCheckStatus.unsupportedPlatform || DesktopUpdateCheckStatus.managedByStore => 'unsupported',
        DesktopUpdateCheckStatus.checkFailed || DesktopUpdateCheckStatus.rateLimited => 'failed',
        _ => 'no_update',
      };
    }
    fluxerKnownUpdate.value = update;
    unawaited(_installAfterNotice(update));
    return null;
  }

  /// Descarga sin molestar, espera a que no se esté viendo nada, avisa arriba
  /// unos segundos y entonces instala. Si en ese rato se pone un vídeo, vuelve
  /// a esperar a que acabe.
  Future<void> _installAfterNotice(DesktopUpdateInfo update) async {
    final apk = fluxerAndroidInAppUpdate && update.downloadUri.isScheme('https') && fluxerIsApk(update.downloadUri);
    if (apk && Platform.isAndroid && await FluxerBackgroundUpdate.prepare(update, force: true) != FluxerUpdateDownload.ready) return;
    do {
      await fluxerWaitForNoPlayer();
      _wake();
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        final s = FluxerStrings.of(context);
        showFluxerServerMessage(header: s.updateRemoteNoticeTitle, text: s.updateRemoteNoticeBody, timeoutMs: '$_noticeMs');
      }
      await Future<void>.delayed(const Duration(milliseconds: _noticeMs + 500));
    } while (fluxerPlayerOnScreen());
    if (apk) {
      await FluxerBackgroundUpdate.installReady();
      return;
    }
    final context = appRouter.routerDelegate.navigatorKey.currentContext;
    if (context != null && context.mounted) await fluxerStartUpdate(context, update);
  }

  /// Lo que dura el aviso antes de actualizar desde el control remoto.
  static const _noticeMs = 10000;

  /// Vacía las cachés (imágenes, listas guardadas en memoria y, en Android,
  /// la carpeta de caché de la app) y recarga el inicio. La sesión y los
  /// ajustes se quedan.
  Future<void> _clearCache() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    try {
      await DefaultCacheManager().emptyCache();
    } catch (_) {}
    ItemMembershipService.instance.clearCache();
    if (_getIt.isRegistered<MediaBrowseService>()) _getIt<MediaBrowseService>().clearCache();
    // En Windows la carpeta temporal es la de todo el sistema: solo Android.
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final dir = await getTemporaryDirectory();
        await for (final entry in dir.list()) {
          if (entry.path.endsWith('fluxer_update')) continue;
          try {
            await entry.delete(recursive: true);
          } catch (_) {}
        }
      } catch (_) {}
    }
    await FluxerHomeLayout.refresh(minAge: Duration.zero, sagas: true);
    homeRefreshBus.request(newMediaBar: true);
  }

  /// Borra todos los datos de la app, como en los ajustes de Android: se
  /// cierra y al abrirla hay que volver a entrar. Solo en Android.
  Future<String?> _clearData() async {
    if (kIsWeb || !Platform.isAndroid) return 'unsupported';
    unawaited(Future<void>.delayed(const Duration(seconds: 1), () async {
      for (final account in _accounts()) {
        final id = account['id'] as String;
        final separator = id.indexOf(':');
        try {
          await FluxerHubClient.instance.logoutUser(serverId: id.substring(0, separator), userId: id.substring(separator + 1));
        } catch (_) {}
      }
      try {
        await const MethodChannel('fluxer/app_data').invokeMethod<bool>('clearData');
      } catch (_) {}
    }));
    return null;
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
