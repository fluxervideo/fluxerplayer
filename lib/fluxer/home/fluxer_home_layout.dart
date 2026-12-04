// FluxerPlayer: Filas de inicio según las secciones de inicio del servidor Emby.

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:server_core/server_core.dart';

import '../../auth/repositories/session_repository.dart';
import '../../preference/home_section_config.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/home_refresh_bus.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../../util/server_url.dart';
import '../hub/fluxer_companions.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';
import '../sagas/fluxer_sagas.dart';

class FluxerHomeLayout {
  FluxerHomeLayout._();

  /// {"owner": "<serverId>:<userId>", "json": "<home_sections_config>"}
  static final _pref = Preference<String>(key: 'fluxer_home_layout', defaultValue: '');

  /// Prefijo de las filas del servidor que carga FluxerPlayer.
  static const sectionPrefix = 'fluxer:';

  static UserPreferences? get _prefs =>
      GetIt.instance.isRegistered<UserPreferences>() ? GetIt.instance<UserPreferences>() : null;

  static String? get _owner {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<SessionRepository>()) return null;
    final session = getIt<SessionRepository>();
    final serverId = session.activeServerId;
    final userId = session.activeUserId;
    return serverId == null || userId == null ? null : '$serverId:$userId';
  }

  /// La configuración de filas que manda el servidor para la sesión activa,
  /// o null si aún no se ha leído (entonces se usa la de Moonfin).
  static String? get lockedJson {
    if (!FluxerServers.activeIsFluxer) return null;
    final raw = _prefs?.get(_pref) ?? '';
    if (raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['owner'] != _owner) return null;
      final json = data['json'] as String?;
      return json == null || json.isEmpty ? null : json;
    } catch (_) {
      return null;
    }
  }

  static bool _running = false;

  /// Lee las secciones de Emby y, si han cambiado, guarda la nueva
  /// configuración y pide recargar el inicio.
  static Future<void> refresh() async {
    if (_running || !FluxerServers.activeIsFluxer) return;
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<MediaServerClient>()) return;
    final owner = _owner;
    if (owner == null) return;
    _running = true;
    try {
      final client = getIt<MediaServerClient>();
      final sections = await _fetchSections(client);
      if (sections == null) return;
      // Con bibliotecas multiservidor el inicio solo deja las filas cuyo
      // servidor es la dirección del cliente activo (no el id guardado).
      final json = HomeSectionConfig.toJsonString(_translate(sections, client.baseUrl));
      if (json == lockedJson) return;
      await _prefs?.set(_pref, jsonEncode({'owner': owner, 'json': json}));
      homeRefreshBus.requestNowOrAfterNavigation();
    } catch (_) {
      // Sin conexión o Emby caído: se queda la última configuración leída.
    } finally {
      _running = false;
    }
  }

  static Future<List<Map<String, dynamic>>?> _fetchSections(MediaServerClient client) async {
    final userId = client.userId;
    final token = client.accessToken;
    if (userId == null || token == null) return null;
    final response = await _dio(client).get<List<dynamic>>('/Users/$userId/HomeSections');
    return response.data?.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList();
  }

  static Dio _dio(MediaServerClient client) => Dio(
    BaseOptions(
      baseUrl: client.baseUrl.endsWith('/') ? client.baseUrl.substring(0, client.baseUrl.length - 1) : client.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: {'X-Emby-Token': client.accessToken ?? '', 'Accept': 'application/json'},
    ),
  );

  static List<HomeSectionConfig> _translate(List<Map<String, dynamic>> sections, String serverId) {
    final configs = <HomeSectionConfig>[];
    var spotlightUsed = false;
    var latestUsed = false;

    void builtin(HomeSectionType type) {
      if (configs.any((c) => c.isBuiltin && c.type == type)) return;
      configs.add(HomeSectionConfig(type: type, order: configs.length));
    }

    void serverRow(Map<String, dynamic> section, Map<String, dynamic> query) {
      final name = (section['CustomName'] ?? section['Name'] ?? '').toString();
      configs.add(
        HomeSectionConfig.pluginDynamic(
          serverId: serverId,
          pluginSection: '$sectionPrefix${section['Id']}',
          pluginAdditionalData: jsonEncode(query),
          pluginDisplayText: name,
          pluginSource: HomeSectionPluginSource.server,
          order: configs.length,
        ),
      );
    }

    // Fila «Sagas» (del Hub, no de Emby): detrás de «Plataformas» o al final.
    var sagasUsed = false;
    void sagasRow() {
      if (sagasUsed) return;
      sagasUsed = true;
      configs.add(
        HomeSectionConfig.pluginDynamic(
          serverId: serverId,
          pluginSection: '${sectionPrefix}sagas',
          pluginAdditionalData: jsonEncode({'kind': 'sagas'}),
          pluginDisplayText: 'Sagas',
          pluginSource: HomeSectionPluginSource.server,
          order: configs.length,
        ),
      );
    }

    List<String> ids(Object? value) =>
        value is List ? value.map((v) => v.toString()).where((v) => v.isNotEmpty).toList() : const [];

    for (final section in sections) {
      final type = (section['SectionType'] ?? '').toString().toLowerCase();
      final query = (section['Query'] as Map?)?.cast<String, dynamic>() ?? const {};
      switch (type) {
        case 'boxset':
          final parentId = (section['ParentId'] ?? '').toString();
          if (parentId.isEmpty) break;
          if (!spotlightUsed && (section['ViewType'] ?? '').toString().toLowerCase() == 'spotlight') {
            spotlightUsed = true;
            builtin(HomeSectionType.mediaBar);
          } else {
            serverRow(section, {'kind': 'boxset', 'parentId': parentId});
          }
        case 'resume':
          builtin(HomeSectionType.resume);
        case 'nextup':
          builtin(HomeSectionType.nextUp);
        case 'userviews':
        case 'mymedia':
          builtin(HomeSectionType.libraryTilesSmall);
        case 'latestmedia':
          if (!latestUsed) {
            latestUsed = true;
            builtin(HomeSectionType.latestMedia);
          }
        case 'collections':
          serverRow(section, {
            'kind': 'collections',
            'sortBy': section['SortBy'],
            'sortOrder': section['SortOrder'],
          });
          sagasRow();
        case 'items':
          serverRow(section, {
            'kind': 'items',
            'query': {
              // Filtros que Emby puede poner en la propia sección.
              for (final k in const ['IsFavorite', 'Filters', 'IsPlayed', 'IsResumable'])
                if (section[k] != null) k: section[k],
              ...query,
            },
            'itemTypes': ids(section['ItemTypes']),
            'tagIds': ids(query['TagIds']),
            'genreIds': ids(query['GenreIds']),
            'studioIds': ids(query['StudioIds']),
            'sortBy': section['SortBy'],
            'sortOrder': section['SortOrder'],
          });
        default:
          // Tipos que Moonfin no sabe enseñar igual (TV en directo…): fuera.
          break;
      }
    }
    sagasRow();
    return configs;
  }

  /// Contenido de una fila del servidor (`fluxer:<id>`), como lo pediría la
  /// web de Emby. Null si la fila no es de FluxerPlayer.
  static Future<Map<String, dynamic>?> serverRowItems(
    MediaServerClient client,
    String section,
    String? additionalData,
  ) async {
    if (!section.startsWith(sectionPrefix)) return null;
    final userId = client.userId;
    if (userId == null) return const {'Items': [], 'TotalRecordCount': 0};
    Map<String, dynamic> query = const {};
    try {
      query = (jsonDecode(additionalData ?? '{}') as Map).cast<String, dynamic>();
    } catch (_) {}

    String? csv(Object? value) {
      final list = value is List ? value.map((v) => v.toString()).where((v) => v.isNotEmpty).toList() : const <String>[];
      return list.isEmpty ? null : list.join(',');
    }

    final params = <String, dynamic>{
      'Limit': 60,
      'Fields': 'PrimaryImageAspectRatio,BasicSyncInfo,Overview,ProductionYear,Genres,'
          'CommunityRating,OfficialRating,ProviderIds,ChildCount,RecursiveItemCount',
      'EnableImageTypes': 'Primary,Backdrop,Thumb,Logo',
      'ImageTypeLimit': 1,
      'EnableTotalRecordCount': false,
    };
    switch (query['kind']) {
      case 'sagas':
        return _sagaItems(client);
      case 'boxset':
        params['ParentId'] = query['parentId'];
      case 'collections':
        params['Recursive'] = true;
        params['IncludeItemTypes'] = 'BoxSet';
        params['SortBy'] = query['sortBy'] ?? 'SortName';
        params['SortOrder'] = query['sortOrder'] ?? 'Ascending';
      case 'items':
        // Filtros de la sección tal cual (favoritos, vistos…).
        final extra = query['query'];
        if (extra is Map) {
          extra.forEach((key, value) {
            if (value is List) {
              if (csv(value) case final v?) params[key.toString()] = v;
            } else if (value is String || value is num || value is bool) {
              params[key.toString()] = value;
            }
          });
        }
        params['Recursive'] = true;
        if (csv(query['itemTypes']) case final types?) params['IncludeItemTypes'] = types;
        if (csv(query['tagIds']) case final tags?) params['TagIds'] = tags;
        if (csv(query['genreIds']) case final genres?) params['GenreIds'] = genres;
        if (csv(query['studioIds']) case final studios?) params['StudioIds'] = studios;
        if (query['sortBy'] != null) params['SortBy'] = query['sortBy'];
        if (query['sortOrder'] != null) params['SortOrder'] = query['sortOrder'];
      default:
        return const {'Items': [], 'TotalRecordCount': 0};
    }
    final response = await _dio(client).get<Map<String, dynamic>>('/Users/$userId/Items', queryParameters: params);
    final data = response.data ?? const {'Items': [], 'TotalRecordCount': 0};
    if (query['kind'] != 'collections') return data;
    final items = ((data['Items'] as List?) ?? const []).whereType<Map>().where(_isPlatform).toList();
    return {...data, 'Items': items, 'TotalRecordCount': items.length};
  }

  /// Colecciones que no son plataformas: en FluxerPlayer no salen en
  /// «Plataformas» (en Emby siguen en la fila tal cual). Tampoco las sagas de
  /// TMDb que Emby tenga como colección («Cars - Colección»).
  static const _notPlatforms = {'tendencias de hoy', 'halloween', 'navidad'};
  static final _sagaName = RegExp(r'-\s*colecci[oó]n$|\scollection$');

  static bool _isPlatform(Map item) {
    final name = (item['Name'] as String? ?? '').trim().toLowerCase();
    return !_notPlatforms.contains(name) && !_sagaName.hasMatch(name);
  }

  /// La fila de colecciones del inicio de Emby («Plataformas»): su nombre y
  /// sus colecciones en el mismo orden. Null si el servidor no tiene esa fila.
  static Future<(String, List<Map<String, dynamic>>)?> platforms(MediaServerClient client) async {
    final userId = client.userId;
    if (userId == null || client.accessToken == null) return null;
    final sections = await _fetchSections(client) ?? const [];
    final section = sections.where((s) => (s['SectionType'] ?? '').toString().toLowerCase() == 'collections').firstOrNull;
    if (section == null) return null;
    final response = await _dio(client).get<Map<String, dynamic>>('/Users/$userId/Items', queryParameters: {
      'Recursive': true,
      'IncludeItemTypes': 'BoxSet',
      'SortBy': section['SortBy'] ?? 'SortName',
      'SortOrder': section['SortOrder'] ?? 'Ascending',
      'Fields': 'PrimaryImageAspectRatio,ChildCount,RecursiveItemCount',
      'EnableImageTypes': 'Primary,Backdrop,Thumb,Banner',
      'ImageTypeLimit': 1,
      'Limit': 300,
    });
    final items = ((response.data?['Items'] as List?) ?? const [])
        .whereType<Map>()
        .where(_isPlatform)
        .map((m) => m.cast<String, dynamic>())
        .toList();
    return ((section['CustomName'] ?? section['Name'] ?? '').toString(), items);
  }

  /// Una fila de colección (kind boxset) junta la colección del mismo nombre
  /// de cada servidor acompañante (otra parte del contenido). Devuelve la
  /// respuesta de cada uno con el id de su servidor, sin lo que ya trae la
  /// colección principal (mismo id de TMDb).
  static Future<List<(String, Map<String, dynamic>)>> companionRowItems(
    MediaServerClient primary,
    String primaryServerId,
    Map<String, dynamic> primaryResponse,
    String? additionalData,
  ) async {
    Map<String, dynamic> query = const {};
    try {
      query = (jsonDecode(additionalData ?? '{}') as Map).cast<String, dynamic>();
    } catch (_) {}
    if (query['kind'] == 'sagas') return _companionSagaItems(primary);
    final parentId = query['parentId'] as String?;
    if (query['kind'] != 'boxset' || parentId == null) return const [];
    if (!GetIt.instance.isRegistered<MultiServerRepository>()) return const [];
    final sessions = (await GetIt.instance<MultiServerRepository>().getLoggedInServers())
        .where((s) => s.server.id != primaryServerId && FluxerCompanions.isCompanionServer(s.server.id))
        .toList();
    if (sessions.isEmpty) return const [];

    final name = await _collectionName(primary, parentId);
    if (name == null) return const [];
    final seen = _tmdbIds(primaryResponse);

    final result = <(String, Map<String, dynamic>)>[];
    for (final session in sessions) {
      try {
        final api = session.client.itemsApi;
        final found = await api.getItems(includeItemTypes: const ['BoxSet'], recursive: true, searchTerm: name, limit: 20);
        final match = ((found['Items'] as List?) ?? const [])
            .whereType<Map>()
            .firstWhere((c) => (c['Name'] as String?)?.toLowerCase() == name.toLowerCase(), orElse: () => const {});
        final id = match['Id'] as String?;
        if (id == null) continue;
        final items = await api.getItems(
          parentId: id,
          limit: 60,
          fields: 'PrimaryImageAspectRatio,BasicSyncInfo,Overview,ProductionYear,Genres,'
              'CommunityRating,OfficialRating,ProviderIds,ChildCount,RecursiveItemCount',
          enableImageTypes: 'Primary,Backdrop,Thumb,Logo',
          imageTypeLimit: 1,
          enableTotalRecordCount: false,
        );
        final fresh = ((items['Items'] as List?) ?? const []).whereType<Map>().where((it) {
          final tmdb = _tmdbOf(it);
          return tmdb == null || seen.add(tmdb);
        }).toList();
        if (fresh.isNotEmpty) result.add((session.server.id, {'Items': fresh, 'TotalRecordCount': fresh.length}));
      } catch (_) {
        // Un acompañante caído no rompe la fila: sale solo lo del principal.
      }
    }
    return result;
  }

  static final _collectionNames = <String, String>{};

  static Future<String?> _collectionName(MediaServerClient client, String id) async {
    final cached = _collectionNames[id];
    if (cached != null) return cached;
    try {
      final res = await client.itemsApi.getItems(ids: [id], limit: 1);
      final name = ((res['Items'] as List?)?.firstOrNull as Map?)?['Name'] as String?;
      if (name != null) _collectionNames[id] = name;
      return name;
    } catch (_) {
      return null;
    }
  }

  static Set<String> _tmdbIds(Map<String, dynamic> response) => {
        for (final it in ((response['Items'] as List?) ?? const []).whereType<Map>())
          if (_tmdbOf(it) case final t?) t,
      };

  static String? _tmdbOf(Map it) {
    final ids = it['ProviderIds'];
    if (ids is! Map) return null;
    final v = ids['Tmdb'] ?? ids['tmdb'];
    return v == null || '$v'.isEmpty ? null : '${it['Type']}:$v';
  }

  // ── Fila «Sagas» ───────────────────────────────────────────────────────────

  static (DateTime, List<Map<String, dynamic>>)? _sagasCache;

  /// Las sagas del inicio que da el Hub (un momento en memoria: la piden a la
  /// vez la fila del principal y la de los acompañantes).
  static Future<List<Map<String, dynamic>>> _sagas() async {
    final cached = _sagasCache;
    if (cached != null && DateTime.now().difference(cached.$1) < const Duration(minutes: 1)) return cached.$2;
    final list = await FluxerHubClient.instance.sagasHome().timeout(const Duration(seconds: 15));
    _sagasCache = (DateTime.now(), list);
    return list;
  }

  /// Cada saga es la película por la que se entra, con el nombre de la saga
  /// (al abrirla, su pestaña «Saga»). Solo las del servidor de [client].
  static Future<Map<String, dynamic>> _sagaItems(MediaServerClient client) async {
    const empty = {'Items': [], 'TotalRecordCount': 0};
    try {
      final sagas = await _sagas();
      final mine = [
        for (final saga in sagas)
          if (normalizeServerBaseUrl(((saga['item'] as Map?)?['server_url'] ?? '').toString()) ==
              normalizeServerBaseUrl(client.baseUrl))
            saga,
      ];
      if (mine.isEmpty) return empty;
      final ids = [for (final saga in mine) (saga['item'] as Map)['item_id'].toString()];
      final response = await client.itemsApi.getItems(
        ids: ids,
        fields: 'PrimaryImageAspectRatio,BasicSyncInfo,Overview,ProductionYear,ProviderIds',
        enableImageTypes: 'Primary,Backdrop,Thumb,Logo',
        imageTypeLimit: 1,
        enableTotalRecordCount: false,
      );
      final byId = {
        for (final it in ((response['Items'] as List?) ?? const []).whereType<Map>()) it['Id'].toString(): it,
      };
      final items = <Map<String, dynamic>>[];
      for (final saga in mine) {
        final it = byId[(saga['item'] as Map)['item_id'].toString()];
        if (it == null) continue; // no la puede ver: fuera
        items.add({...it.cast<String, dynamic>(), 'Name': saga['name'] ?? it['Name'], 'FluxerSaga': true});
      }
      return {'Items': items, 'TotalRecordCount': items.length};
    } catch (_) {
      return empty;
    }
  }

  static Future<List<(String, Map<String, dynamic>)>> _companionSagaItems(MediaServerClient primary) async {
    if (!GetIt.instance.isRegistered<MultiServerRepository>()) return const [];
    final result = <(String, Map<String, dynamic>)>[];
    try {
      final sessions = await GetIt.instance<MultiServerRepository>().getLoggedInServers();
      for (final session in sessions) {
        if (session.client == primary || !FluxerCompanions.isCompanionServer(session.server.id)) continue;
        final client = FluxerSagas.clientFor(session.client.baseUrl);
        if (client == null) continue;
        final row = await _sagaItems(client);
        if ((row['Items'] as List).isNotEmpty) result.add((session.server.id, row));
      }
    } catch (_) {}
    return result;
  }
}
