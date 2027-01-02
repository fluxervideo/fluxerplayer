// FluxerPlayer: La copia en un servidor acompañante del mismo archivo que
// tiene el servidor de la cuenta. Es la que se reproduce y la que abre la
// barra de inicio.

import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart';

import '../../auth/repositories/session_repository.dart';
import '../../data/models/aggregated_item.dart';
import '../../data/models/media_bar_slide_item.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../syncplay/syncplay_manager.dart';
import '../group/fluxer_group.dart';
import 'fluxer_companions.dart';
import 'fluxer_direct_paths.dart';
import 'fluxer_same_file.dart';
import 'fluxer_servers.dart';

class FluxerTwins {
  FluxerTwins._();

  static const _timeout = Duration(seconds: 5);
  static const _keepFor = Duration(minutes: 30);
  static const _listFields = 'Path,MediaSources,MediaStreams,Chapters,Overview,ProviderIds';

  static final _cache = <String, (DateTime, AggregatedItem?)>{};

  static void install(PlaybackManager manager) => manager.fluxerSwapItems = _swap;

  // ── Al reproducir ─────────────────────────────────────────────────────────

  static Future<FluxerSwap?> _swap(
    List<dynamic> items,
    int startIndex, {
    String? mediaSourceId,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
  }) async {
    // En una sala, todos ven el mismo archivo.
    if (items.isEmpty || FluxerGroup.inRoom || GetIt.instance.isRegistered<SyncPlayManager>() && GetIt.instance<SyncPlayManager>().state.groupId != null) {
      return null;
    }
    final start = startIndex.clamp(0, items.length - 1);
    final item = items[start];
    if (item is! AggregatedItem || !_mayHaveTwin(item)) return null;
    try {
      return await _swapFrom(items, start, item, mediaSourceId, audioStreamIndex, subtitleStreamIndex).timeout(_timeout);
    } catch (_) {
      return null;
    }
  }

  static Future<FluxerSwap?> _swapFrom(
    List<dynamic> items,
    int start,
    AggregatedItem item,
    String? mediaSourceId,
    int? audio,
    int? subtitle,
  ) async {
    final raw = _asVersion(await _withPath(item), mediaSourceId);
    if (raw == null || !_worthAsking(item.serverId, raw)) return null;

    if (item.type == 'Movie') {
      final found = await _movieTwin(raw);
      if (found == null) return null;
      final twin = await _full(found);
      return (
        items: [...items]..[start] = twin,
        audioStreamIndex: twinStream(raw, twin.rawData, 'Audio', audio),
        subtitleStreamIndex: twinStream(raw, twin.rawData, 'Subtitle', subtitle),
      );
    }

    // Un episodio: se cambian todos los de la cola que estén en la otra copia.
    final episodes = await _twinEpisodes(raw);
    final twin = _matchIn(raw, episodes);
    if (twin == null) return null;
    final full = await _full(twin);
    final swapped = <dynamic>[];
    for (final (index, queued) in items.indexed) {
      if (index == start) {
        swapped.add(full);
      } else if (queued is AggregatedItem && queued.type == 'Episode' && queued.serverId == item.serverId) {
        swapped.add(_matchIn(queued.rawData, episodes) ?? queued);
      } else {
        swapped.add(queued);
      }
    }
    return (
      items: swapped,
      audioStreamIndex: twinStream(raw, full.rawData, 'Audio', audio),
      subtitleStreamIndex: twinStream(raw, full.rawData, 'Subtitle', subtitle),
    );
  }

  /// La pista [index] de [from] en [to]: la misma en orden, entre las de su
  /// tipo. Null si no se puede saber (se elige como siempre).
  static int? twinStream(Map<String, dynamic> from, Map<String, dynamic> to, String type, int? index) {
    if (index == null || index < 0) return index;
    List<Map> streams(Map<String, dynamic> raw) => [
          for (final s in (((raw['MediaSources'] as List?)?.whereType<Map>().firstOrNull?['MediaStreams'] ??
                  raw['MediaStreams']) as List? ??
              const []))
            if (s is Map && s['Type'] == type && s['IsExternal'] != true) s,
        ];
    final a = streams(from);
    final b = streams(to);
    final at = a.indexWhere((s) => s['Index'] == index);
    return at < 0 || a.length != b.length ? null : (b[at]['Index'] as num?)?.toInt();
  }

  // ── En la barra de inicio ─────────────────────────────────────────────────

  /// [slides] abriendo la copia del acompañante cuando es el mismo archivo.
  static Future<List<MediaBarSlideItem>> onSlides(List<MediaBarSlideItem> slides) async {
    if (!_active) return slides;
    try {
      final owner = GetIt.instance<SessionRepository>().activeServerId;
      final client = owner == null ? null : GetIt.instance<MediaServerClientFactory>().getClientIfExists(owner);
      final ids = [
        for (final s in slides)
          if (s.serverId == owner && (s.itemType == 'Movie' || s.itemType == 'Series')) s.itemId,
      ];
      if (client == null || ids.isEmpty) return slides;
      return await _slides(slides, client, owner!, ids).timeout(_timeout);
    } catch (_) {
      return slides;
    }
  }

  static Future<List<MediaBarSlideItem>> _slides(
    List<MediaBarSlideItem> slides,
    MediaServerClient client,
    String owner,
    List<String> ids,
  ) async {
    final response = await client.itemsApi.getItems(ids: ids, fields: 'Path', enableTotalRecordCount: false);
    final twins = <String, AggregatedItem>{};
    await Future.wait([
      for (final raw in (response['Items'] as List? ?? const []).whereType<Map>())
        () async {
          final data = raw.cast<String, dynamic>();
          if (!_worthAsking(owner, data)) return;
          try {
            final twin = await (data['Type'] == 'Series' ? _seriesTwin(data) : _movieTwin(data));
            if (twin != null) twins[data['Id'].toString()] = twin;
          } catch (_) {}
        }(),
    ]);
    if (twins.isEmpty) return slides;
    return [
      for (final slide in slides)
        if (slide.serverId != owner || twins[slide.itemId] == null)
          slide
        else
          MediaBarSlideItem.fromJson({
                ...slide.toJson(),
                'itemId': twins[slide.itemId]!.id,
                'serverId': twins[slide.itemId]!.serverId,
              }) ??
              slide,
    ];
  }

  // ── Buscar la copia ───────────────────────────────────────────────────────

  static bool get _active =>
      FluxerServers.activeIsFluxer &&
      FluxerCompanions.serverIds.isNotEmpty &&
      GetIt.instance.isRegistered<MultiServerRepository>();

  static bool _mayHaveTwin(AggregatedItem item) =>
      _active &&
      (item.type == 'Movie' || item.type == 'Episode') &&
      item.serverId == GetIt.instance<SessionRepository>().activeServerId;

  /// Con la lista de carpetas, solo lo que esté en ellas; sin ella, todo.
  static bool _worthAsking(String serverId, Map<String, dynamic> raw) {
    final path = raw['Path'];
    if (path is! String) return false;
    if (!FluxerDirectPaths.hasAny) return true;
    final baseUrl = GetIt.instance<MediaServerClientFactory>().getClientIfExists(serverId)?.baseUrl;
    return baseUrl != null && FluxerDirectPaths.urlFor(baseUrl, path) != null;
  }

  static Future<Map<String, dynamic>> _withPath(AggregatedItem item) async {
    if (item.rawData['Path'] is String && item.rawData['MediaSources'] is List) return item.rawData;
    final client = GetIt.instance<MediaServerClientFactory>().getClientIfExists(item.serverId);
    return await client?.itemsApi.getItem(item.id, fields: 'Path,MediaSources') ?? item.rawData;
  }

  /// [raw] con la versión elegida como su archivo.
  static Map<String, dynamic>? _asVersion(Map<String, dynamic> raw, String? mediaSourceId) {
    final sources = (raw['MediaSources'] as List? ?? const []).whereType<Map>().toList();
    final picked = mediaSourceId != null && mediaSourceId.isNotEmpty
        ? sources.where((s) => s['Id'] == mediaSourceId).firstOrNull
        : sources.where((s) => s['Path'] == raw['Path']).firstOrNull ?? sources.firstOrNull;
    if (picked == null) return mediaSourceId == null || mediaSourceId.isEmpty ? raw : null;
    return {...raw, 'Path': picked['Path'] ?? raw['Path'], 'MediaSources': [picked]};
  }

  static Future<AggregatedItem?> _cached(Map<String, dynamic> raw, Future<AggregatedItem?> Function() find) async {
    final key = '${GetIt.instance<SessionRepository>().activeUserId}|${raw['Path']}';
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < _keepFor) return cached.$2;
    final found = await find();
    _cache[key] = (DateTime.now(), found);
    return found;
  }

  static Future<AggregatedItem?> _movieTwin(Map<String, dynamic> raw) => _cached(raw, () async {
        for (final name in _names(raw['Name'], raw['Path'])) {
          final twin = _matchIn(raw, await _search(name, 'Movie'));
          if (twin != null) return twin;
        }
        return null;
      });

  static Future<AggregatedItem?> _seriesTwin(Map<String, dynamic> raw) => _cached(raw, () async {
        for (final name in _names(raw['Name'], raw['Path'])) {
          final twin = _matchIn(raw, await _search(name, 'Series'));
          if (twin != null) return twin;
        }
        return null;
      });

  /// Los episodios, en el acompañante, de la serie del episodio [raw].
  static Future<List<AggregatedItem>> _twinEpisodes(Map<String, dynamic> raw) async {
    final folders = FluxerSameFile.partsOf(raw['Path'] as String);
    for (final name in _names(raw['SeriesName'], null)) {
      for (final series in await _search(name, 'Series')) {
        final path = series.rawData['Path'];
        if (path is! String || !folders.contains(FluxerSameFile.partsOf(path).last)) continue;
        final client = GetIt.instance<MediaServerClientFactory>().getClientIfExists(series.serverId);
        if (client == null) continue;
        final response = await client.itemsApi.getItems(
          parentId: series.id,
          includeItemTypes: const ['Episode'],
          recursive: true,
          fields: _listFields,
          enableTotalRecordCount: false,
        );
        return _items(response, series.serverId);
      }
    }
    return const [];
  }

  static Future<List<AggregatedItem>> _search(String name, String type) async {
    final sessions = await GetIt.instance<MultiServerRepository>().getLoggedInServers();
    final found = await Future.wait([
      for (final session in sessions)
        if (FluxerCompanions.isCompanionServer(session.server.id))
          session.client.itemsApi
              .getItems(
                searchTerm: name,
                includeItemTypes: [type],
                recursive: true,
                limit: 30,
                fields: 'Path,MediaSources',
                enableTotalRecordCount: false,
              )
              .then((response) => _items(response, session.server.id)),
    ]);
    return found.expand((items) => items).toList();
  }

  static List<AggregatedItem> _items(Map<String, dynamic> response, String serverId) => [
        for (final raw in (response['Items'] as List? ?? const []).whereType<Map>())
          AggregatedItem(id: raw['Id'].toString(), serverId: serverId, rawData: raw.cast<String, dynamic>()),
      ];

  static Future<AggregatedItem> _full(AggregatedItem twin) async {
    final client = GetIt.instance<MediaServerClientFactory>().getClientIfExists(twin.serverId);
    if (client == null) return twin;
    return AggregatedItem(id: twin.id, serverId: twin.serverId, rawData: await client.itemsApi.getItem(twin.id));
  }

  static AggregatedItem? _matchIn(Map<String, dynamic> raw, List<AggregatedItem> candidates) =>
      candidates.where((c) => FluxerSameFile.matches(raw, c.rawData)).firstOrNull;

  /// El título y, por si cambia de un servidor a otro, el de su archivo.
  static Set<String> _names(Object? name, Object? path) => {
        if (name is String && name.trim().isNotEmpty) name.trim(),
        if (path is String && FluxerSameFile.titleOf(path).isNotEmpty) FluxerSameFile.titleOf(path),
      };
}
