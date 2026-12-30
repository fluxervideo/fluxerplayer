// FluxerPlayer: «Universos»: todo lo que tiene que ver con algo (Harry Potter,
// Star Wars…), películas y series juntas. Los hace el Hub, que manda solo lo
// que este cliente puede abrir.

import '../../data/models/aggregated_item.dart';
import '../../util/accent_folding.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_home.dart';
import '../hub/fluxer_servers.dart';
import '../topics/fluxer_topics.dart';

/// Los apartados de un universo, en el orden en que salen.
enum FluxerUniverseKind { movies, series, animation, extras }

enum FluxerUniverseStatus { all, unwatched, started, watched }

enum FluxerUniverseSort { release, newest, name, rating }

class FluxerUniverse {
  const FluxerUniverse({
    required this.id,
    required this.name,
    this.description = '',
    this.cardImage,
    this.heroImage,
    this.movies = 0,
    this.series = 0,
  });

  final int id;
  final String name;
  final String description;
  final String? cardImage;
  final String? heroImage;
  final int movies;
  final int series;

  static FluxerUniverse? parse(Map raw) {
    final id = (raw['id'] as num?)?.toInt();
    if (id == null) return null;
    String? image(Object? url) => url is String && url.isNotEmpty ? url : null;
    return FluxerUniverse(
      id: id,
      name: (raw['name'] ?? '').toString(),
      description: (raw['description'] ?? '').toString(),
      cardImage: image(raw['card_image']),
      heroImage: image(raw['hero_image']),
      movies: (raw['movies'] as num?)?.toInt() ?? 0,
      series: (raw['series'] as num?)?.toInt() ?? 0,
    );
  }
}

class FluxerUniverses {
  FluxerUniverses._();

  /// Los títulos se piden al servidor de tantos en tantos.
  static const _batch = 80;

  /// ¿Sale en el menú? Solo si el Hub tiene alguno.
  static bool get available => FluxerServers.activeIsFluxer && FluxerHubHome.data?['universes'] == true;

  /// Null si no se han podido leer.
  static Future<List<FluxerUniverse>?> all() async {
    final raw = await FluxerHubClient.instance.universes().timeout(const Duration(seconds: 15));
    return raw == null ? null : [for (final universe in raw) ?FluxerUniverse.parse(universe)];
  }

  /// Un universo y sus títulos. Null si no se ha podido leer.
  static Future<(FluxerUniverse, FluxerUniverseTitles)?> load(int id) async {
    final raw = await FluxerHubClient.instance.universe(id).timeout(const Duration(seconds: 20));
    final universe = raw == null ? null : FluxerUniverse.parse(raw);
    if (universe == null) return null;
    final titles = [for (final title in (raw!['items'] as List?) ?? const []) if (title is Map) title.cast<String, dynamic>()];
    final parts = await Future.wait([
      for (var start = 0; start < titles.length; start += _batch)
        FluxerTopics.items(titles.skip(start).take(_batch).toList()),
    ]);
    return (universe, FluxerUniverseTitles([for (final part in parts) ...part]));
  }
}

/// Los títulos de un universo, repartidos, filtrados y ordenados.
class FluxerUniverseTitles {
  FluxerUniverseTitles(this.all);

  final List<AggregatedItem> all;

  static const _extraGenres = ['document', 'reality', 'telerreal', 'talk', 'entrevista', 'concurso', 'game show', 'cocina', 'food', 'news', 'noticias'];

  static FluxerUniverseKind kindOf(AggregatedItem item) {
    final genres = item.genres.map(foldForSearch);
    if (genres.any((g) => _extraGenres.any(g.startsWith))) return FluxerUniverseKind.extras;
    if (genres.any((g) => g.startsWith('anima') || g == 'anime')) return FluxerUniverseKind.animation;
    return item.type == 'Series' ? FluxerUniverseKind.series : FluxerUniverseKind.movies;
  }

  /// Los apartados que tienen algo.
  late final kinds = [
    for (final kind in FluxerUniverseKind.values)
      if (all.any((item) => kindOf(item) == kind)) kind,
  ];

  int count(FluxerUniverseKind? kind) => kind == null ? all.length : all.where((item) => kindOf(item) == kind).length;

  int get watched => all.where((item) => item.isPlayed).length;

  static bool _started(AggregatedItem item) {
    if (item.isPlayed) return false;
    if ((item.playedPercentage ?? 0) > 0 || (item.playbackPositionTicks ?? 0) > 0) return true;
    final episodes = (item.rawData['RecursiveItemCount'] as num?)?.toInt() ?? 0;
    final left = item.unplayedItemCount;
    return item.type == 'Series' && left != null && left > 0 && left < episodes;
  }

  static bool _has(AggregatedItem item, FluxerUniverseStatus status) => switch (status) {
        FluxerUniverseStatus.all => true,
        FluxerUniverseStatus.unwatched => !item.isPlayed && !_started(item),
        FluxerUniverseStatus.started => _started(item),
        FluxerUniverseStatus.watched => item.isPlayed,
      };

  /// Lo que se ve, por apartados; los que se quedan sin nada, fuera.
  List<(FluxerUniverseKind, List<AggregatedItem>)> sections({
    FluxerUniverseKind? kind,
    FluxerUniverseStatus status = FluxerUniverseStatus.all,
    FluxerUniverseSort sort = FluxerUniverseSort.release,
    String query = '',
  }) {
    final words = foldForSearch(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    bool matches(AggregatedItem item) {
      if (!_has(item, status)) return false;
      final name = foldForSearch(item.name);
      return words.every(name.contains);
    }

    return [
      for (final section in kinds)
        if (kind == null || section == kind)
          if (_sorted(all.where((item) => kindOf(item) == section && matches(item)), sort) case final items when items.isNotEmpty)
            (section, items),
    ];
  }

  static List<AggregatedItem> _sorted(Iterable<AggregatedItem> items, FluxerUniverseSort sort) {
    final rows = [
      // Con el orden del Hub para desempatar.
      for (final (i, item) in items.indexed) (i: i, item: item, name: foldForSearch(item.name)),
    ];
    rows.sort((a, b) {
      final order = switch (sort) {
        FluxerUniverseSort.release => (a.item.productionYear ?? 9999).compareTo(b.item.productionYear ?? 9999),
        FluxerUniverseSort.newest => (b.item.productionYear ?? 0).compareTo(a.item.productionYear ?? 0),
        FluxerUniverseSort.name => a.name.compareTo(b.name),
        FluxerUniverseSort.rating => (b.item.communityRating ?? 0).compareTo(a.item.communityRating ?? 0),
      };
      return order != 0 ? order : a.i.compareTo(b.i);
    });
    return [for (final row in rows) row.item];
  }
}
