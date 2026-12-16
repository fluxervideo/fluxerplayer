// FluxerPlayer: los títulos de una plataforma: los de su colección en el
// servidor de la app y los de la colección del mismo nombre en los demás
// servidores de la cuenta, sin repetir. La imagen de fondo la pone el Hub.

import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../data/utils/blocked_ratings.dart';
import '../../util/accent_folding.dart';
import '../hub/fluxer_companions.dart';
import '../hub/fluxer_hub_home.dart';
import '../hub/fluxer_hub_rows.dart';
import '../hub/fluxer_same_file.dart';

enum FluxerPlatformTab { all, movies, series, documentaries }

enum FluxerPlatformSort { added, name, year, rating }

class FluxerPlatform {
  FluxerPlatform._();

  static const _fields = 'ProductionYear,Genres,CommunityRating,OfficialRating,ProviderIds,DateCreated,SortName,Path,'
      'ChildCount,RecursiveItemCount';
  static const _page = 300;

  /// ¿Es la colección de una plataforma, según el Hub?
  static bool isPlatform(AggregatedItem? item) =>
      item != null && item.type == 'BoxSet' && FluxerHubRows.platformNames.contains(_key(item.name));

  static String _key(String name) => name.trim().toLowerCase();

  /// Su imagen de fondo, si el Hub le ha puesto una.
  static String? heroImage(String name) {
    final images = FluxerHubHome.data?['platform_images'];
    if (images is! Map) return null;
    for (final MapEntry(:key, :value) in images.entries) {
      if (value is String && value.isNotEmpty && _key('$key') == _key(name)) return value;
    }
    return null;
  }

  static Future<List<AggregatedItem>> titles(AggregatedItem platform) async {
    final factory = GetIt.instance<MediaServerClientFactory>();
    final own = factory.getClientIfExists(platform.serverId) ?? GetIt.instance<MediaServerClient>();
    final results = await Future.wait([
      _children(own, platform.serverId, platform.id),
      _elsewhere(platform),
    ]);
    return FluxerSameFile.fold(withoutBlockedItems([for (final part in results) ...part]));
  }

  /// Los de los acompañantes; uno que falle o tarde no impide ver los demás.
  static Future<List<AggregatedItem>> _elsewhere(AggregatedItem platform) async {
    try {
      final sessions = await GetIt.instance<MultiServerRepository>().getLoggedInServers();
      final parts = await Future.wait([
        for (final session in sessions)
          if (session.server.id != platform.serverId && FluxerCompanions.isCompanionServer(session.server.id))
            () async {
              try {
                final sets = await session.client.itemsApi
                    .getItems(includeItemTypes: const ['BoxSet'], recursive: true, limit: 300)
                    .timeout(const Duration(seconds: 8));
                final same = _items(sets, session.server.id).where((it) => _key(it.name) == _key(platform.name)).firstOrNull;
                if (same == null) return const <AggregatedItem>[];
                return await _children(session.client, session.server.id, same.id).timeout(const Duration(seconds: 12));
              } catch (_) {
                return const <AggregatedItem>[];
              }
            }(),
      ]);
      return [for (final part in parts) ...part];
    } catch (_) {
      return const [];
    }
  }

  static Future<List<AggregatedItem>> _children(MediaServerClient client, String serverId, String id) async {
    Future<Map<String, dynamic>> page(int start) => client.itemsApi
        .getItems(
          parentId: id,
          includeItemTypes: const ['Movie', 'Series'],
          sortBy: 'SortName',
          sortOrder: 'Ascending',
          startIndex: start,
          limit: _page,
          fields: _fields,
          enableImageTypes: 'Primary',
          imageTypeLimit: 1,
        )
        .timeout(const Duration(seconds: 25));
    final first = await page(0);
    final total = (first['TotalRecordCount'] as num?)?.toInt() ?? 0;
    final rest = await Future.wait([for (var start = _page; start < total; start += _page) page(start)]);
    return [
      for (final response in [first, ...rest]) ..._items(response, serverId),
    ];
  }

  static Iterable<AggregatedItem> _items(Map<String, dynamic> response, String serverId) =>
      ((response['Items'] as List?) ?? const []).whereType<Map>().map(
            (raw) => AggregatedItem(id: raw['Id'].toString(), serverId: serverId, rawData: raw.cast<String, dynamic>()),
          );
}

/// Los títulos de una plataforma, repartidos, filtrados y ordenados.
class FluxerPlatformTitles {
  FluxerPlatformTitles(this.all);

  final List<AggregatedItem> all;

  /// Títulos por fila de «Todo».
  static const rowLimit = 20;

  /// Por debajo de esto, las filas repetirían lo que ya se ve en la cuadrícula.
  static const rowsFrom = 30;

  static bool _isDocumentary(AggregatedItem item) => item.genres.any((g) => foldForSearch(g).startsWith('document'));

  late final tabs = [
    for (final tab in FluxerPlatformTab.values)
      if (tab == FluxerPlatformTab.all || of(tab).isNotEmpty) tab,
  ];

  List<AggregatedItem> of(FluxerPlatformTab tab) => switch (tab) {
        FluxerPlatformTab.all => all,
        FluxerPlatformTab.movies => [...all.where((i) => i.type == 'Movie')],
        FluxerPlatformTab.series => [...all.where((i) => i.type == 'Series')],
        FluxerPlatformTab.documentaries => [...all.where(_isDocumentary)],
      };

  /// Los géneros de la pestaña y cuántos títulos tiene cada uno, por nombre.
  List<(String, int)> genres(FluxerPlatformTab tab) {
    final counts = <String, int>{};
    for (final item in of(tab)) {
      for (final genre in item.genres.toSet()) {
        counts[genre] = (counts[genre] ?? 0) + 1;
      }
    }
    return [for (final MapEntry(:key, :value) in counts.entries) (key, value)]
      ..sort((a, b) => foldForSearch(a.$1).compareTo(foldForSearch(b.$1)));
  }

  List<AggregatedItem> list({
    FluxerPlatformTab tab = FluxerPlatformTab.all,
    String? genre,
    String query = '',
    FluxerPlatformSort sort = FluxerPlatformSort.added,
  }) {
    final words = foldForSearch(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    bool matches(AggregatedItem item) {
      if (genre != null && !item.genres.contains(genre)) return false;
      if (words.isEmpty) return true;
      final name = foldForSearch(item.name);
      return words.every(name.contains);
    }

    return _sorted(of(tab).where(matches), sort);
  }

  late final rows = all.length < rowsFrom
      ? const <List<AggregatedItem>>[]
      : [
          [..._sorted(all.where(_hasFairRating), FluxerPlatformSort.rating).take(rowLimit)],
          [..._sorted(all, FluxerPlatformSort.added).take(rowLimit)],
        ];

  /// Un 9,8 es de un título con cuatro votos, no del mejor.
  static bool _hasFairRating(AggregatedItem item) => (item.communityRating ?? 0) > 0 && item.communityRating! < 9.3;


  static List<AggregatedItem> _sorted(Iterable<AggregatedItem> items, FluxerPlatformSort sort) {
    final never = DateTime(1900);
    final rows = [
      for (final item in items) (item: item, name: foldForSearch(item.rawData['SortName'] as String? ?? item.name)),
    ];
    rows.sort((a, b) {
      final order = switch (sort) {
        FluxerPlatformSort.added => (b.item.dateCreated ?? never).compareTo(a.item.dateCreated ?? never),
        FluxerPlatformSort.name => 0,
        FluxerPlatformSort.year => (b.item.productionYear ?? 0).compareTo(a.item.productionYear ?? 0),
        FluxerPlatformSort.rating => (b.item.communityRating ?? 0).compareTo(a.item.communityRating ?? 0),
      };
      return order != 0 ? order : a.name.compareTo(b.name);
    });
    return [for (final row in rows) row.item];
  }
}
