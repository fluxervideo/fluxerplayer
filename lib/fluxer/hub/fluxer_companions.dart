// FluxerPlayer: Servidores acompañantes de la cuenta de Fluxer.
//
// Parte del contenido está en otros servidores (p. ej. un Jellyfin). FluxerHub
// dice cuáles son (me → server.companions) y da una sesión en cada uno con el
// mismo usuario (companion-sessions). La app los guarda como servidores más y
// la fusión de bibliotecas de Moonfin (fijada en cuentas de Fluxer) los junta.
// No salen como perfiles: se apuntan aparte, ligados a su usuario de Fluxer.

import 'dart:convert';

import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../auth/models/user.dart';
import '../../auth/repositories/server_repository.dart';
import '../../auth/repositories/session_repository.dart';
import '../../auth/store/authentication_store.dart';
import '../../preference/user_preferences.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_servers.dart';

class FluxerCompanions {
  FluxerCompanions._();

  /// `{"<servidor>:<usuario> de Fluxer": {"at": ms, "accounts": ["<servidor>:<usuario>", …]}}`
  static final _pref = Preference<String>(key: 'fluxer_companion_accounts', defaultValue: '');

  static const _refreshEvery = Duration(hours: 12);

  static UserPreferences? get _prefs =>
      GetIt.instance.isRegistered<UserPreferences>() ? GetIt.instance<UserPreferences>() : null;

  static Map<String, dynamic> _read() {
    final raw = _prefs?.get(_pref) ?? '';
    if (raw.isEmpty) return {};
    try {
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  static Future<void> _write(Map<String, dynamic> data) async =>
      _prefs?.set(_pref, data.isEmpty ? '' : jsonEncode(data));

  /// Servidores guardados que son acompañantes (de cualquier usuario).
  static Set<String> get serverIds => {
        for (final entry in _read().values)
          for (final key in ((entry as Map)['accounts'] as List? ?? const []))
            (key as String).split(':').first,
      };

  static bool isCompanionServer(String serverId) => serverIds.contains(serverId);

  /// El usuario acompañante en [serverId] del usuario de Fluxer
  /// [ownerServerId]:[ownerUserId], o null si ese servidor no es suyo.
  static String? companionUserFor(String ownerServerId, String ownerUserId, String serverId) =>
      companionUserIn(_read(), '$ownerServerId:$ownerUserId', serverId);

  /// [companionUserFor] sobre los datos guardados (para los tests).
  static String? companionUserIn(Map<String, dynamic> data, String owner, String serverId) {
    for (final key in (((data[owner] as Map?)?['accounts'] as List?) ?? const [])) {
      final parts = (key as String).split(':');
      if (parts.length == 2 && parts[0] == serverId) return parts[1];
    }
    return null;
  }

  /// Pone al día los acompañantes del usuario activo con lo que dice
  /// FluxerHub en [me]. Sin acompañantes, borra los que hubiera.
  static Future<void> sync(Map<String, dynamic> me) async {
    final session = GetIt.instance<SessionRepository>();
    final serverId = session.activeServerId;
    final userId = session.activeUserId;
    if (serverId == null || userId == null || !FluxerServers.isFluxerUser(serverId, userId)) return;
    final owner = '$serverId:$userId';

    final companions = ((me['server'] as Map?)?['companions'] as List?) ?? const [];
    final data = _read();
    final entry = (data[owner] as Map?)?.cast<String, dynamic>();

    if (companions.isEmpty) {
      if (entry != null) await removeFor(serverId, userId);
      return;
    }

    final stored = ((entry?['accounts'] as List?) ?? const []).cast<String>();
    final at = DateTime.fromMillisecondsSinceEpoch((entry?['at'] as num?)?.toInt() ?? 0);
    final fresh = stored.length >= companions.length && DateTime.now().difference(at) < _refreshEvery;
    if (fresh) return;

    final sessions = await FluxerHubClient.instance.companionSessions();
    if (sessions == null) return;

    final accounts = <String>[];
    for (final s in sessions) {
      final url = s['server_url'] as String?;
      final token = s['access_token'] as String?;
      final companionUserId = s['user_id'] as String?;
      if (url == null || token == null || companionUserId == null) continue;
      final server = await GetIt.instance<ServerRepository>().addServer(url);
      if (server == null) continue;
      await GetIt.instance<AuthenticationStore>().putUser(
        PrivateUser(
          id: companionUserId,
          name: s['user_name'] as String? ?? '',
          serverId: server.id,
          accessToken: token,
          // Nunca «el último usado»: el que manda es el de Fluxer.
          lastUsed: DateTime.fromMillisecondsSinceEpoch(0),
        ),
      );
      accounts.add('${server.id}:$companionUserId');
    }

    // Lo que ya no viene (otro servidor, cuenta borrada) se quita del aparato.
    for (final key in stored.where((k) => !accounts.contains(k))) {
      await _forget(key);
    }
    data[owner] = {'at': DateTime.now().millisecondsSinceEpoch, 'accounts': accounts};
    await _write(data);
  }

  /// Al cerrar la sesión de un usuario de Fluxer: fuera sus acompañantes.
  static Future<void> removeFor(String serverId, String userId) async {
    final data = _read();
    final entry = (data.remove('$serverId:$userId') as Map?)?.cast<String, dynamic>();
    for (final key in ((entry?['accounts'] as List?) ?? const []).cast<String>()) {
      await _forget(key);
    }
    await _write(data);
  }

  static Future<void> _forget(String key) async {
    final parts = key.split(':');
    if (parts.length != 2) return;
    final store = GetIt.instance<AuthenticationStore>();
    await store.removeUser(parts[0], parts[1]);
    if (store.getUsers(parts[0]).isEmpty) {
      await GetIt.instance<ServerRepository>().deleteServer(parts[0]);
    }
  }
}
