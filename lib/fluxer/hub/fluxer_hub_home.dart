// FluxerPlayer: los valores por defecto y fijados de los ajustes que manda el
// Hub (api/app/player-home) para este tipo de aparato. Se guardan en el
// aparato; sin Hub, valen los que lleva la app (fluxer_locks.dart).

import 'dart:convert';

import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../data/services/plugin_sync_service.dart';
import '../../data/services/synced_fields.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/navigation_layout.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_servers.dart';

class FluxerHubHome {
  FluxerHubHome._();

  /// {"profile": "tv", "data": <respuesta de player-home>}
  static final _pref = Preference<String>(key: 'fluxer_hub_home', defaultValue: '');

  static Map<String, Object>? _defaults;
  static Map<String, Object>? _locked;
  static Set<String>? _covered;
  static bool _running = false;

  static GetIt get _getIt => GetIt.instance;

  /// ¿El Hub decide esta opción? Las que se pueden mandar desde el Hub, en
  /// cuanto ha llegado algo; las demás siguen en la app.
  static bool covers(String key) => _defaults != null && (_covered ??= _coveredKeys()).contains(key);

  static Object? defaultFor(String key) => _defaults?[key];

  static Object? lockedFor(String key) => _locked?[key];

  static Set<String> _coveredKeys() => {
        for (final field in syncedFields) field.pref.key,
        UserPreferences.mediaBarMode.key,
        UserPreferences.mediaBarEnabled.key,
      };

  static String? get _profile =>
      _getIt.isRegistered<PluginSyncService>() ? _getIt<PluginSyncService>().currentDeviceProfile : null;

  /// Lo guardado en el aparato (al arrancar).
  static void restore() {
    if (!_getIt.isRegistered<UserPreferences>()) return;
    final raw = _getIt<UserPreferences>().get(_pref);
    if (raw.isEmpty) return;
    try {
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      if (saved['profile'] != _profile) return;
      _apply((saved['data'] as Map).cast<String, dynamic>());
    } catch (_) {}
  }

  /// Pide al Hub lo de este tipo de aparato y, si ha cambiado, lo guarda
  /// (guardarlo avisa a quien escucha los ajustes).
  static Future<void> refresh() async {
    final profile = _profile;
    if (_running || profile == null || !FluxerServers.activeIsFluxer) return;
    _running = true;
    try {
      final data = await FluxerHubClient.instance.playerHome(profile);
      if (data == null) return;
      final raw = jsonEncode({'profile': profile, 'data': data});
      final prefs = _getIt<UserPreferences>();
      if (raw == prefs.get(_pref) && _defaults != null) return;
      _apply(data);
      await prefs.set(_pref, raw);
      // La barra de navegación sigue a su aviso, no a la opción.
      NavigationLayout.positionNotifier.value =
          NavigationLayout.sanitizeNavbarPosition(prefs.get(UserPreferences.navbarPosition));
    } catch (_) {
      // Sin Hub se sigue con lo guardado.
    } finally {
      _running = false;
    }
  }

  static void _apply(Map<String, dynamic> data) {
    if (!_getIt.isRegistered<PluginSyncService>()) return;
    final sync = _getIt<PluginSyncService>();
    Map<String, Object> read(Object? wire) => wire is Map
        ? {for (final e in sync.fluxerReadWire(wire.cast<String, dynamic>()).entries) e.key.key: e.value}
        : const <String, Object>{};
    _locked = read(data['locked']);
    _defaults = read(data['settings']);
  }
}
