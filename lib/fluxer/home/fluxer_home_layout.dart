// FluxerPlayer: el contenido de las filas propias del inicio (listas,
// plataformas y sagas), que salen del Hub (fluxer_hub_rows.dart). Valen igual
// en Emby y en Jellyfin y juntan el servidor principal y sus acompañantes.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/repositories/multi_server_repository.dart';
import '../../util/server_url.dart';
import '../hub/fluxer_companions.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_home.dart';
import '../hub/fluxer_hub_rows.dart';
import '../hub/fluxer_servers.dart';
import '../sagas/fluxer_sagas.dart';

class FluxerHomeLayout {
  FluxerHomeLayout._();

  static const _empty = {'Items': [], 'TotalRecordCount': 0};

  static const _fields = 'PrimaryImageAspectRatio,BasicSyncInfo,Overview,ProductionYear,Genres,'
      'CommunityRating,OfficialRating,ProviderIds,ChildCount,RecursiveItemCount';

  static DateTime? _lastRefresh;

  /// Al entrar en el inicio (como mucho cada 30 s) o al abrir los ajustes
  /// (cada minuto): lo último del Hub. Con [sagas], también las portadas de
  /// las sagas (si no, solo cuando la lista tiene más de 10 minutos).
  static Future<void> refresh({Duration minAge = const Duration(seconds: 30), bool sagas = false}) async {
    if (!FluxerServers.activeIsFluxer) return;
    final last = _lastRefresh;
    if (last != null && DateTime.now().difference(last) < minAge) return;
    _lastRefresh = DateTime.now();
    await Future.wait([FluxerHubHome.refresh(), _checkSagaPosters(force: sagas)]);
  }

  static Map<String, dynamic> _query(String? additionalData) {
    try {
      return (jsonDecode(additionalData ?? '{}') as Map).cast<String, dynamic>();
    } catch (_) {
      return const {};
    }
  }

  /// La publicidad de una fila de FluxerPlayer (`fluxer:<clave>`), o null si
  /// no lo es: lo que va en su único elemento.
  static Map<String, dynamic>? adOf(String section, String? additionalData) {
    if (!section.startsWith(FluxerHubRows.sectionPrefix)) return null;
    final query = _query(additionalData);
    final ad = query['ad'];
    return query['kind'] == 'ad' && ad is Map ? ad.cast<String, dynamic>() : null;
  }

  /// Contenido de una fila de FluxerPlayer (`fluxer:<clave>`) en el servidor
  /// de [client]. Null si la fila no es de FluxerPlayer.
  static Future<Map<String, dynamic>?> serverRowItems(
    MediaServerClient client,
    String section,
    String? additionalData,
  ) async {
    if (!section.startsWith(FluxerHubRows.sectionPrefix)) return null;
    final query = _query(additionalData);
    try {
      return switch (query['kind']) {
        'sagas' => await _sagaItems(client),
        'list' => await _listItems(client, (query['list'] ?? '').toString()),
        'platforms' => await _platformItems(client),
        _ => _empty,
      };
    } catch (_) {
      return _empty;
    }
  }

  /// Lo mismo en cada servidor acompañante, sin repetir lo que ya trae el
  /// principal. Cada respuesta con el id de su servidor.
  static Future<List<(String, Map<String, dynamic>)>> companionRowItems(
    MediaServerClient primary,
    String primaryServerId,
    Map<String, dynamic> primaryResponse,
    String? additionalData,
  ) async {
    final query = _query(additionalData);
    final kind = query['kind'];
    if (kind != 'sagas' && kind != 'list' && kind != 'platforms') return const [];
    if (!GetIt.instance.isRegistered<MultiServerRepository>()) return const [];
    final seenNames = {
      for (final it in ((primaryResponse['Items'] as List?) ?? const []).whereType<Map>())
        (it['Name'] as String? ?? '').trim().toLowerCase(),
    };
    final result = <(String, Map<String, dynamic>)>[];
    try {
      final sessions = await GetIt.instance<MultiServerRepository>().getLoggedInServers();
      for (final session in sessions) {
        if (session.client == primary || session.server.id == primaryServerId) continue;
        if (!FluxerCompanions.isCompanionServer(session.server.id)) continue;
        final client = FluxerSagas.clientFor(session.client.baseUrl);
        if (client == null) continue;
        try {
          final row = switch (kind) {
            'sagas' => await _sagaItems(client),
            'list' => await _listItems(client, (query['list'] ?? '').toString()),
            _ => await _platformItems(client, skip: seenNames),
          };
          final items = (row['Items'] as List).whereType<Map>();
          if (items.isEmpty) continue;
          result.add((session.server.id, row));
          // Lo de este acompañante tampoco se repite en el siguiente.
          seenNames.addAll(items.map((it) => (it['Name'] as String? ?? '').trim().toLowerCase()));
        } catch (_) {
          // Un acompañante caído no rompe la fila: sale lo de los demás.
        }
      }
    } catch (_) {}
    return result;
  }

  static bool _sameServer(Object? url, MediaServerClient client) =>
      normalizeServerBaseUrl((url ?? '').toString()) == normalizeServerBaseUrl(client.baseUrl);

  /// Los ítems de [ids] en el servidor de [client], en ese orden; los que no
  /// puede ver, fuera.
  static Future<List<Map<String, dynamic>>> itemsInOrder(MediaServerClient client, List<String> ids) async {
    if (ids.isEmpty) return const [];
    final response = await client.itemsApi.getItems(
      ids: ids,
      fields: _fields,
      enableImageTypes: 'Primary,Backdrop,Thumb,Logo',
      imageTypeLimit: 1,
      enableTotalRecordCount: false,
    );
    final byId = {
      for (final it in ((response['Items'] as List?) ?? const []).whereType<Map>()) it['Id'].toString(): it.cast<String, dynamic>(),
    };
    return [for (final id in ids) ?byId[id]];
  }

  // ── Listas (Navidad, Series turcas…) ───────────────────────────────────────

  static final _listCache = <String, (DateTime, List<Map<String, dynamic>>)>{};

  /// Los títulos de la lista que puede abrir (un momento en memoria: la piden
  /// a la vez el principal y los acompañantes).
  static Future<List<Map<String, dynamic>>> _list(String key) async {
    final cached = _listCache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < const Duration(minutes: 1)) return cached.$2;
    final list = await FluxerHubClient.instance.playerList(key).timeout(const Duration(seconds: 15));
    _listCache[key] = (DateTime.now(), list);
    return list;
  }

  /// Los títulos de la lista cuya primera copia (el Hub pone primero el
  /// servidor de la app) está en el servidor de [client].
  static Future<Map<String, dynamic>> _listItems(MediaServerClient client, String key) async {
    if (key.isEmpty) return _empty;
    final ids = <String>[];
    for (final title in await _list(key)) {
      final first = ((title['items'] as List?) ?? const []).whereType<Map>().firstOrNull;
      if (first != null && _sameServer(first['server_url'], client)) ids.add(first['item_id'].toString());
    }
    final items = await itemsInOrder(client, ids);
    return {'Items': items, 'TotalRecordCount': items.length};
  }

  // ── Plataformas ────────────────────────────────────────────────────────────

  /// Las colecciones del servidor que son plataformas según el Hub, por
  /// nombre; sin las de [skip] (ya salen de otro servidor).
  static Future<Map<String, dynamic>> _platformItems(MediaServerClient client, {Set<String> skip = const {}}) async {
    final names = FluxerHubRows.platformNames;
    if (names.isEmpty) return _empty;
    final response = await client.itemsApi.getItems(
      includeItemTypes: const ['BoxSet'],
      recursive: true,
      sortBy: 'SortName',
      sortOrder: 'Ascending',
      fields: 'PrimaryImageAspectRatio,ChildCount,RecursiveItemCount',
      enableImageTypes: 'Primary,Backdrop,Thumb,Banner',
      imageTypeLimit: 1,
      limit: 300,
    );
    final items = <Map<String, dynamic>>[];
    final seen = <String>{...skip};
    for (final it in ((response['Items'] as List?) ?? const []).whereType<Map>()) {
      final name = (it['Name'] as String? ?? '').trim().toLowerCase();
      if (names.contains(name) && seen.add(name)) items.add(it.cast<String, dynamic>());
    }
    return {'Items': items, 'TotalRecordCount': items.length};
  }

  /// La pantalla «Plataformas»: el nombre de la fila y las plataformas del
  /// servidor de la app. Null sin el inicio del Hub.
  static Future<(String, List<Map<String, dynamic>>)?> platforms(MediaServerClient client) async {
    if (FluxerHubHome.data == null) await FluxerHubHome.refresh();
    if (FluxerHubRows.platformNames.isEmpty) return null;
    final row = await _platformItems(client);
    return (FluxerHubRows.platformsTitle ?? '', (row['Items'] as List).cast<Map<String, dynamic>>());
  }

  // ── Sagas ──────────────────────────────────────────────────────────────────

  /// Sagas como mucho en la fila del inicio; con más, «Ver todo» al final
  /// abre [sagasRoute] con todas.
  static const homeSagasLimit = 20;

  static const sagasRoute = '/fluxer/sagas';

  static bool _moreSagas = false;

  static final _sagasRowId = jsonEncode({'kind': 'sagas'});

  /// «Ver todo» de la fila «Sagas» del inicio cuando no caben todas.
  static String? seeAllRoute(String rowId) =>
      _moreSagas && rowId.startsWith('pluginDynamic:') && rowId.endsWith(':$_sagasRowId') ? sagasRoute : null;

  static (DateTime, List<Map<String, dynamic>>)? _sagasCache;

  /// Cuánto vale la lista de sagas antes de volver a pedirla al Hub.
  static const _sagasMaxAge = Duration(minutes: 10);

  /// Las portadas de saga que han cambiado (id → nueva, o null si ya no
  /// tiene): el inicio las pone en sus tarjetas sin recargar la fila.
  static final sagaPostersChanged = ValueNotifier<Map<int, String?>>(const {});

  static Future<List<Map<String, dynamic>>> _sagas() async {
    final cached = _sagasCache;
    if (cached != null && DateTime.now().difference(cached.$1) < _sagasMaxAge) return cached.$2;
    final list = await FluxerHubClient.instance.sagasHome().timeout(const Duration(seconds: 15));
    _sagasCache = (DateTime.now(), list);
    return list;
  }

  static String? _posterOf(Map<String, dynamic> saga) =>
      saga['poster_url'] is String && (saga['poster_url'] as String).isNotEmpty ? saga['poster_url'] as String : null;

  /// Vuelve a pedir la lista de sagas (con [force], o si tiene más de 10
  /// minutos) y avisa de las portadas que han cambiado. Solo es la lista: las
  /// imágenes se descargan cuando cambia su dirección.
  static Future<void> _checkSagaPosters({bool force = false}) async {
    final before = _sagasCache;
    if (before == null) return; // aún no se ha pedido: se pedirá al pintar la fila
    if (!force && DateTime.now().difference(before.$1) < _sagasMaxAge) return;
    _sagasCache = null;
    final List<Map<String, dynamic>> after;
    try {
      after = await _sagas();
    } catch (_) {
      _sagasCache ??= before;
      return;
    }
    final old = {for (final saga in before.$2) saga['id']: _posterOf(saga)};
    final changed = <int, String?>{
      for (final saga in after)
        if (saga['id'] case final int id when old.containsKey(id) && old[id] != _posterOf(saga)) id: _posterOf(saga),
    };
    if (changed.isNotEmpty) sagaPostersChanged.value = changed;
  }

  /// La portada de la saga [id] elegida en el Hub, o null.
  static Future<String?> sagaPoster(int id) async {
    try {
      final sagas = await _sagas().timeout(const Duration(seconds: 4), onTimeout: () => _sagasCache?.$2 ?? const []);
      final poster = sagas.where((s) => s['id'] == id).firstOrNull?['poster_url'];
      return poster is String && poster.isNotEmpty ? poster : null;
    } catch (_) {
      return null;
    }
  }

  /// Cada saga es la película por la que se entra, con el nombre de la saga
  /// (al abrirla, su pestaña «Saga»). Solo las del servidor de [client], de
  /// las [homeSagasLimit] más populares.
  static Future<Map<String, dynamic>> _sagaItems(MediaServerClient client) async {
    final all = await _sagas();
    _moreSagas = all.length > homeSagasLimit;
    final mine = [
      for (final saga in all.take(homeSagasLimit))
        if (_sameServer((saga['item'] as Map?)?['server_url'], client)) saga,
    ];
    if (mine.isEmpty) return _empty;
    final found = await itemsInOrder(client, [for (final saga in mine) (saga['item'] as Map)['item_id'].toString()]);
    final byId = {for (final it in found) it['Id'].toString(): it};
    final items = <Map<String, dynamic>>[];
    for (final saga in mine) {
      final it = byId[(saga['item'] as Map)['item_id'].toString()];
      if (it == null) continue; // no la puede ver: fuera
      items.add(_sagaItem(saga, it));
    }
    return {'Items': items, 'TotalRecordCount': items.length};
  }

  static Map<String, dynamic> _sagaItem(Map<String, dynamic> saga, Map<String, dynamic> item) => {
        ...item,
        'Name': saga['name'] ?? item['Name'],
        'FluxerSaga': true,
        'FluxerSagaId': saga['id'],
        if (saga['poster_url'] case final String poster when poster.isNotEmpty) 'FluxerSagaPoster': poster,
        'FluxerSagaAvailable': saga['available'],
        'FluxerSagaTotal': saga['total'],
        'FluxerSagaKeys': ?saga['keys'],
      };

  /// Todas las sagas (pantalla «Sagas»), en el orden del Hub, cada una con su
  /// película de entrada y el cliente de su servidor.
  static Future<List<(MediaServerClient, Map<String, dynamic>)>> allSagas() async {
    final sagas = await _sagas();
    final byServer = <String, List<String>>{};
    for (final saga in sagas) {
      final ref = saga['item'] as Map?;
      final url = ref?['server_url']?.toString();
      final id = ref?['item_id']?.toString();
      if (url != null && id != null) (byServer[url] ??= []).add(id);
    }
    final found = <String, (MediaServerClient, Map<String, dynamic>)>{};
    for (final MapEntry(key: url, value: ids) in byServer.entries) {
      final client = FluxerSagas.clientFor(url);
      if (client == null) continue;
      try {
        for (final it in await itemsInOrder(client, ids)) {
          found['$url|${it['Id']}'] = (client, it);
        }
      } catch (_) {
        // Un servidor caído: sus sagas no salen.
      }
    }
    return [
      for (final saga in sagas)
        if (found['${(saga['item'] as Map?)?['server_url']}|${(saga['item'] as Map?)?['item_id']}'] case (final client, final it))
          (client, _sagaItem(saga, it)),
    ];
  }
}
