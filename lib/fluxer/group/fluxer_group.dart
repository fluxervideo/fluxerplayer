// FluxerPlayer: «Ver en grupo», lo que comparten sus pantallas: si la cuenta
// lo tiene, qué se ve en cada sala y entrar o salir. La sala la lleva el Hub
// (fluxer_group_backend.dart) y el reproductor lo mueve SiloWatchPartyManager.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';
import 'package:server_silo/server_silo.dart' show SiloRoom;

import '../../auth/repositories/server_repository.dart';
import '../../auth/repositories/session_repository.dart';
import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../watch_party/silo_watch_party_manager.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import 'fluxer_group_backend.dart';

typedef GroupJson = Map<String, dynamic>;

/// Lo que se ve en una sala: un título de un servidor concreto.
class GroupContent {
  const GroupContent({
    required this.serverUrl,
    required this.itemId,
    required this.title,
    this.type,
    this.seriesName,
    this.season,
    this.episode,
    this.seconds = 0,
  });

  static GroupContent? fromJson(Object? json) {
    if (json is! Map || json['item_id'] is! String) return null;
    return GroupContent(
      serverUrl: '${json['server_url'] ?? ''}',
      itemId: json['item_id'] as String,
      title: '${json['title'] ?? ''}',
      type: json['type'] as String?,
      seriesName: json['series_name'] as String?,
      season: (json['season'] as num?)?.toInt(),
      episode: (json['episode'] as num?)?.toInt(),
      seconds: (json['duration'] as num?)?.toDouble() ?? 0,
    );
  }

  static GroupContent? ofItem(AggregatedItem item) {
    final url = FluxerGroup.serverUrl(item.serverId);
    if (url == null) return null;
    final raw = item.rawData;
    final ticks = raw['RunTimeTicks'];
    return GroupContent(
      serverUrl: url,
      itemId: item.id,
      title: item.name,
      type: item.type,
      seriesName: item.type == 'Episode' ? raw['SeriesName'] as String? : null,
      season: item.type == 'Episode' ? (raw['ParentIndexNumber'] as num?)?.toInt() : null,
      episode: item.type == 'Episode' ? (raw['IndexNumber'] as num?)?.toInt() : null,
      seconds: ticks is num ? ticks / 10000000 : 0,
    );
  }

  final String serverUrl;
  final String itemId;
  final String title;
  final String? type;
  final String? seriesName;
  final int? season;
  final int? episode;
  final double seconds;

  /// «Serie» o el título de la película.
  String get heading => seriesName ?? title;

  /// «T1 E3 · Título», solo en episodios.
  String? subtitle(FluxerStrings s) => seriesName == null
      ? null
      : [if (season != null && episode != null) s.groupEpisode(season!, episode!), title].join(' · ');

  GroupJson toJson() => {
        'server_url': serverUrl,
        'item_id': itemId,
        'title': title,
        'type': ?type,
        'series_name': ?seriesName,
        'season': ?season,
        'episode': ?episode,
        'duration': seconds,
      };
}

/// Una sala en una lista, o la de un código antes de entrar.
class GroupSummary {
  GroupSummary(GroupJson j)
      : id = '${j['room_id']}',
        name = '${j['name'] ?? ''}',
        hostName = '${j['host_name'] ?? ''}',
        public = j['public'] == true,
        mine = j['mine'] == true,
        full = j['full'] == true,
        playing = j['phase'] == 'playing',
        members = (j['member_count'] as num?)?.toInt() ?? 0,
        max = (j['max_members'] as num?)?.toInt() ?? 0,
        position = Duration(seconds: (j['position_seconds'] as num?)?.toInt() ?? 0),
        content = GroupContent.fromJson(j['content']);

  final String id, name, hostName;
  final bool public, mine, full, playing;
  final int members, max;
  final Duration position;
  final GroupContent? content;
}

/// Lo de la sala en la que se está que [SiloRoom] no lleva.
class GroupRoomInfo {
  GroupRoomInfo(GroupJson j)
      : name = '${j['name'] ?? ''}',
        public = j['public'] == true,
        max = (j['max_members'] as num?)?.toInt() ?? 0,
        wait = (j['wait_seconds'] as num?)?.toInt() ?? 10,
        content = GroupContent.fromJson(j['content']);

  final String name;
  final bool public;
  final int max;

  /// Cuánto se espera a quien está cargando, en segundos.
  final int wait;
  final GroupContent? content;
}

typedef GroupDevice = ({int id, String name, String platform});

/// No se ha podido: con el motivo del Hub (`full`, `not_found`…), o null si no
/// hay conexión.
class GroupError implements Exception {
  const GroupError(this.code);

  factory GroupError.of(Object error) {
    if (error is GroupError) return error;
    final data = error is DioException ? error.response?.data : null;
    final code = data is Map ? data['code'] : null;
    if (code is String) return GroupError(code);
    return GroupError(error is DioException && error.response?.statusCode == 429 ? 'too_many' : null);
  }

  final String? code;
}

abstract final class FluxerGroup {
  /// Usuarios («servidor:usuario») que lo tienen, y si pueden crear públicas.
  static final available = ValueNotifier<Map<String, bool>>(const {});

  static bool get offered => available.value.containsKey(FluxerHubClient.activeOwner);

  static bool get canCreatePublic => available.value[FluxerHubClient.activeOwner] == true;

  /// Con cada «me» del Hub.
  static void remember(String? owner, Object? value) {
    if (owner == null) return;
    final public = value is Map ? value['public'] == true : null;
    if (available.value[owner] == public && available.value.containsKey(owner) == (public != null)) return;
    final next = {...available.value}..remove(owner);
    if (public != null) next[owner] = public;
    available.value = next;
  }

  /// Las pruebas ponen la suya.
  static Future<GroupJson> Function(String method, String path, [GroupJson? data]) send = FluxerHubClient.instance.group;

  static SiloWatchPartyManager? get manager =>
      GetIt.instance.isRegistered<SiloWatchPartyManager>() ? GetIt.instance<SiloWatchPartyManager>() : null;

  /// La sala en la que se está; null fuera.
  static SiloRoom? get room => manager?.fluxerBackend == null ? null : manager?.room;

  static bool get inRoom => room != null;

  static GroupRoomInfo? get info => manager?.fluxerBackend?.info;

  // ── Servidores y títulos ────────────────────────────────────────────────

  static String? serverUrl(String serverId) {
    if (!GetIt.instance.isRegistered<ServerRepository>()) return null;
    for (final server in GetIt.instance<ServerRepository>().servers) {
      if (server.id == serverId) return server.address;
    }
    return null;
  }

  /// El servidor guardado en la app que está en esa dirección.
  static String? serverIdAt(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase();
    if (host == null || host.isEmpty || !GetIt.instance.isRegistered<ServerRepository>()) return null;
    for (final server in GetIt.instance<ServerRepository>().servers) {
      if (Uri.tryParse(server.address)?.host.toLowerCase() == host) return server.id;
    }
    return null;
  }

  /// Cómo leer de ese servidor con la cuenta de ahora.
  static MediaServerClient? clientOf(String serverId) {
    final getIt = GetIt.instance;
    if (getIt.isRegistered<SessionRepository>() &&
        getIt<SessionRepository>().activeServerId == serverId &&
        getIt.isRegistered<MediaServerClient>()) {
      return getIt<MediaServerClient>();
    }
    return getIt.isRegistered<MediaServerClientFactory>() ? getIt<MediaServerClientFactory>().getClientIfExists(serverId) : null;
  }

  static ({String serverId, MediaServerClient client})? placeOf(GroupContent content) {
    final id = serverIdAt(content.serverUrl);
    final client = id == null ? null : clientOf(id);
    return id == null || client == null ? null : (serverId: id, client: client);
  }

  static final _items = <String, AggregatedItem>{};

  /// El título, o null si esta cuenta no puede verlo.
  static Future<AggregatedItem?> item(GroupContent content) async {
    final key = '${content.serverUrl}|${content.itemId}|${FluxerHubClient.activeOwner}';
    if (_items[key] case final known?) return known;
    final place = placeOf(content);
    if (place == null) return null;
    try {
      final raw = await place.client.itemsApi.getItem(content.itemId).timeout(const Duration(seconds: 10));
      if (_items.length > 60) _items.clear();
      return _items[key] = AggregatedItem(id: content.itemId, serverId: place.serverId, rawData: raw);
    } catch (_) {
      return null;
    }
  }

  /// La imagen apaisada de un título, o el póster si no tiene.
  static String? imageOf(AggregatedItem item, {int width = 1280}) {
    final api = clientOf(item.serverId)?.imageApi;
    if (api == null) return null;
    final raw = item.rawData;
    String? first(Object? list) => list is List && list.isNotEmpty ? '${list.first}' : null;
    final own = first(raw['BackdropImageTags']);
    if (own != null) return api.getBackdropImageUrl(item.id, maxWidth: width, tag: own);
    final parent = first(raw['ParentBackdropImageTags']);
    if (parent != null && raw['ParentBackdropItemId'] is String) {
      return api.getBackdropImageUrl(raw['ParentBackdropItemId'] as String, maxWidth: width, tag: parent);
    }
    final primary = (raw['ImageTags'] as Map?)?['Primary'];
    return primary == null ? null : api.getPrimaryImageUrl(item.id, maxWidth: width, tag: '$primary');
  }

  /// Lo que se puede ver de verdad: de una serie o temporada, el episodio que
  /// toca; lo demás, lo mismo. Null si no hay ninguno.
  static Future<AggregatedItem?> playable(AggregatedItem item) async {
    if (item.type != 'Series' && item.type != 'Season') return item;
    final client = clientOf(item.serverId);
    final series = item.type == 'Series' ? item.id : item.rawData['SeriesId'];
    if (client == null || series is! String) return null;
    try {
      final data = await client.itemsApi.getEpisodes(series, seasonId: item.type == 'Season' ? item.id : null);
      final episodes = [
        for (final e in data['Items'] as List? ?? const [])
          if (e is Map<String, dynamic> && e['Id'] is String && e['LocationType'] != 'Virtual')
            AggregatedItem(id: e['Id'] as String, serverId: item.serverId, rawData: e),
      ];
      final regular = item.type == 'Season' ? episodes : [...episodes.where((e) => e.parentIndexNumber != 0)];
      return regular.where((e) => !e.isPlayed).firstOrNull ?? regular.firstOrNull;
    } catch (_) {
      return null;
    }
  }

  // ── El Hub ──────────────────────────────────────────────────────────────

  static Future<GroupJson> _ask(String method, String path, [GroupJson? data]) async {
    try {
      return await send(method, path, data);
    } catch (e) {
      throw GroupError.of(e);
    }
  }

  static Future<List<GroupSummary>> rooms() async {
    final data = await _ask('GET', '');
    remember(FluxerHubClient.activeOwner, {'public': data['can_public']});
    return [for (final r in data['rooms'] as List? ?? const []) if (r is Map) GroupSummary(Map<String, dynamic>.from(r))];
  }

  static Future<GroupSummary> find(String code) async =>
      GroupSummary(Map<String, dynamic>.from((await _ask('POST', '/find', {'code': code}))['room'] as Map));

  static Future<List<GroupDevice>> devices() async => [
        for (final d in (await _ask('GET', '/devices'))['devices'] as List? ?? const [])
          if (d is Map) (id: (d['id'] as num).toInt(), name: '${d['name'] ?? ''}', platform: '${d['platform'] ?? ''}'),
      ];

  static Future<void> sendTo(GroupDevice device, String code) => _ask('POST', '/devices/send', {'device': device.id, 'code': code});

  /// Pasa la sala de este móvil a [device]: cuando ha entrado, se sale aquí, y
  /// si se era el anfitrión, lo es él. False si no llega a entrar.
  static Future<bool> moveTo(GroupDevice device) async {
    final party = manager;
    final start = room;
    if (party == null || start == null) return false;
    await sendTo(device, start.code);
    final member = 'd${device.id}';
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final now = room;
      if (now?.roomId != start.roomId) return false;
      if (!now!.members.any((m) => m.profileId == member && m.connected)) continue;
      if (now.isHost && !await party.makeHost(member)) throw GroupError(party.errorCode);
      party.leave();
      return true;
    }
    return false;
  }

  // ── Entrar ──────────────────────────────────────────────────────────────

  static Future<void> _enter(Future<bool> Function(SiloWatchPartyManager manager, FluxerGroupBackend backend) go) async {
    final party = manager;
    if (party == null) throw const GroupError(null);
    if (!await go(party, FluxerGroupBackend())) throw GroupError(party.errorCode);
  }

  static Future<void> create({required String name, required bool public, required bool othersPause, GroupContent? content}) =>
      _enter((party, backend) => party.enterFluxer(
            backend,
            (api) => backend.createRoom(name: name, public: public, othersPause: othersPause, content: content),
          ));

  static Future<void> join({String? code, String? roomId}) =>
      _enter((party, backend) => party.enterFluxer(backend, (api) => backend.join(code ?? '', roomId: roomId)));

  /// El anfitrión cambia lo que se va a ver; si ya se está viendo algo, para todos.
  static Future<void> choose(AggregatedItem item) async {
    final party = manager;
    final backend = party?.fluxerBackend;
    final content = GroupContent.ofItem(item);
    if (party == null || backend == null || content == null) throw const GroupError('no_access');
    backend.remember(content);
    if (!await party.pick(item)) throw GroupError(party.errorCode);
  }
}
