// FluxerPlayer: «Universos»: todo lo que tiene que ver con algo (Harry Potter,
// Star Wars…), películas y series juntas, repartido en sagas. Los hace el Hub,
// que manda solo lo que este cliente puede abrir.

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

/// Los de la lista: con [started], los que tienen algo visto.
enum FluxerUniversesFilter { all, started, fresh, series }

enum FluxerUniversesSort { featured, name, biggest }

/// Una saga del universo y sus títulos («movie:671», «series:1399»), en orden.
class FluxerUniverseSaga {
  const FluxerUniverseSaga({required this.id, required this.name, this.image, this.music, this.keys = const [], this.total = 0});

  final int id;
  final String name;
  final String? image;

  /// La suya; sin ella, suena la del universo.
  final String? music;
  final List<String> keys;

  /// Los que tiene en total, también los que aún no hay.
  final int total;
}

/// Una película y la que copia, en los universos que las enseñan juntas.
class FluxerUniversePair {
  const FluxerUniversePair({required this.key, required this.original, this.date, this.originalDate});

  /// La copia: «movie:881460».
  final String key;
  final DateTime? date;

  /// La que copia, como la manda el Hub.
  final Map<String, dynamic> original;
  final DateTime? originalDate;

  /// Cuántos días después de la original salió la copia; negativo, antes.
  int? get days => date == null || originalDate == null ? null : date!.difference(originalDate!).inDays;
}

/// Las dos, ya con los datos del servidor.
typedef FluxerUniverseDuel = ({AggregatedItem original, AggregatedItem copy, int? days, int? year});

/// Un cuadro de la página del universo: una saga, o los que no están en
/// ninguna ([saga] null).
typedef FluxerUniverseTile = ({FluxerUniverseSaga? saga, List<AggregatedItem> items});

class FluxerUniverse {
  const FluxerUniverse({
    required this.id,
    required this.name,
    this.description = '',
    this.cardImage,
    this.heroImage,
    this.logo,
    this.music,
    this.sagas = const [],
    this.titles = const [],
    this.movies = 0,
    this.series = 0,
    this.sideBySide = false,
    this.pairs = const [],
  });

  final int id;
  final String name;
  final String description;
  final String? cardImage;
  final String? heroImage;
  final String? logo;

  /// Lo que suena al entrar.
  final String? music;
  final List<FluxerUniverseSaga> sagas;

  /// Sus títulos como los manda el Hub, aún sin los datos del servidor.
  final List<Map<String, dynamic>> titles;
  final int movies;
  final int series;

  /// Cada película, al lado de la que copia ([pairs]): con aspecto propio y
  /// siempre al final de la lista.
  final bool sideBySide;
  final List<FluxerUniversePair> pairs;

  static FluxerUniverse? parse(Map raw) {
    final id = (raw['id'] as num?)?.toInt();
    if (id == null) return null;
    String? link(Object? url) => url is String && url.isNotEmpty ? url : null;
    return FluxerUniverse(
      id: id,
      name: (raw['name'] ?? '').toString(),
      description: (raw['description'] ?? '').toString(),
      cardImage: link(raw['card_image']),
      heroImage: link(raw['hero_image']),
      logo: link(raw['logo_image']),
      music: link(raw['music_url']),
      titles: [for (final title in (raw['items'] as List?) ?? const []) if (title is Map) title.cast<String, dynamic>()],
      sagas: [
        for (final saga in ((raw['sagas'] as List?) ?? const []).whereType<Map>())
          if (saga['id'] case final num id)
            FluxerUniverseSaga(
              id: id.toInt(),
              name: (saga['name'] ?? '').toString(),
              image: link(saga['image']),
              music: link(saga['music_url']),
              keys: [for (final key in (saga['keys'] as List?) ?? const []) key.toString()],
              total: (saga['total'] as num?)?.toInt() ?? 0,
            ),
      ],
      movies: (raw['movies'] as num?)?.toInt() ?? 0,
      series: (raw['series'] as num?)?.toInt() ?? 0,
      sideBySide: raw['side_by_side'] == true,
      pairs: [
        for (final pair in ((raw['pairs'] as List?) ?? const []).whereType<Map>())
          if (pair['original'] case final Map original)
            FluxerUniversePair(
              key: pair['key'].toString(),
              date: _date(pair['release_date']),
              original: original.cast<String, dynamic>(),
              originalDate: _date(original['release_date']),
            ),
      ],
    );
  }
}

/// En UTC: que un cambio de hora no quite un día.
DateTime? _date(Object? raw) => DateTime.tryParse('${raw}T00:00:00Z');

class FluxerUniverses {
  FluxerUniverses._();

  /// Los títulos se piden al servidor de tantos en tantos.
  static const _batch = 80;

  /// ¿Sale en el menú? Solo si el Hub tiene alguno.
  static bool get available => FluxerServers.activeIsFluxer && FluxerHubHome.data?['universes'] == true;

  /// Null si no se han podido leer.
  static Future<List<FluxerUniverse>?> all() async {
    final raw = await FluxerHubClient.instance.universes().timeout(const Duration(seconds: 15));
    if (raw == null) return null;
    final all = [for (final universe in raw) ?FluxerUniverse.parse(universe)];
    return [...all.where((universe) => !universe.sideBySide), ...all.where((universe) => universe.sideBySide)];
  }

  /// Un universo y sus títulos. Null si no se ha podido leer.
  static Future<(FluxerUniverse, FluxerUniverseTitles)?> load(int id) async {
    final raw = await FluxerHubClient.instance.universe(id).timeout(const Duration(seconds: 20));
    final universe = raw == null ? null : FluxerUniverse.parse(raw);
    return universe == null ? null : (universe, await titlesOf(universe));
  }

  /// Los títulos de [universe], con lo que lleva visto de cada uno.
  static Future<FluxerUniverseTitles> titlesOf(FluxerUniverse universe) async {
    final titles = [...universe.titles, for (final pair in universe.pairs) pair.original];
    final own = universe.titles.length;
    final parts = await Future.wait([
      for (var start = 0; start < titles.length; start += _batch)
        FluxerTopics.lookup(titles.skip(start).take(_batch).toList()),
    ]);
    final items = parts.expand((part) => part).toList();
    final titlesByKey = {
      for (final (i, item) in items.take(own).indexed)
        if (item != null) '${titles[i]['media_type']}:${titles[i]['tmdb_id']}': item,
    };
    return FluxerUniverseTitles.of(titlesByKey, duels: {
      for (final (i, pair) in universe.pairs.indexed)
        if ((titlesByKey[pair.key], items[own + i]) case (final copy?, final original?))
          pair.key: (original: original, copy: copy, days: pair.days, year: pair.date?.year ?? copy.productionYear),
    });
  }
}

/// Los títulos de un universo, repartidos, filtrados y ordenados.
class FluxerUniverseTitles {
  FluxerUniverseTitles(this.all) : _byKey = const {}, duels = const {};

  /// Por «movie:671», «series:1399».
  FluxerUniverseTitles.of(this._byKey, {this.duels = const {}}) : all = _byKey.values.toList();

  final List<AggregatedItem> all;
  final Map<String, AggregatedItem> _byKey;

  /// Las parejas que se pueden abrir, por la clave de la copia.
  final Map<String, FluxerUniverseDuel> duels;

  /// Las parejas por grupos: las del último año y, detrás, las demás en su
  /// saga. El nombre null, las del último año.
  List<({String? name, int? year, List<FluxerUniverseDuel> duels})> duelGroups(FluxerUniverse universe) {
    final years = [for (final duel in duels.values) ?duel.year];
    final last = years.isEmpty ? null : years.reduce((a, b) => a > b ? a : b);
    bool isLast(FluxerUniverseDuel duel) => last != null && duel.year == last;
    final seen = <String>{};
    return [
      if (last != null) (name: null, year: last, duels: duels.values.where(isLast).toList()),
      for (final saga in universe.sagas)
        if ([for (final key in saga.keys) if (duels[key] case final duel? when !isLast(duel) && seen.add(key)) duel] case final list
            when list.isNotEmpty)
          (name: saga.name, year: null, duels: list),
    ];
  }

  /// Las que no copian a ninguna.
  List<AggregatedItem> alone(FluxerUniverse universe) {
    final copies = {for (final pair in universe.pairs) pair.key};
    return [for (final MapEntry(:key, :value) in _byKey.entries) if (!copies.contains(key)) value];
  }

  /// Las sagas de [universe], también las que aún no tienen nada que abrir, y
  /// detrás los que no están en ninguna. Vacía si no hay ninguna con algo.
  List<FluxerUniverseTile> tiles(FluxerUniverse universe) {
    final sagas = <FluxerUniverseTile>[
      for (final saga in universe.sagas)
        if ([for (final key in saga.keys) ?_byKey[key]] case final items when items.isNotEmpty || (saga.keys.isEmpty && saga.total > 0))
          (saga: saga, items: items),
    ];
    if (sagas.every((tile) => tile.items.isEmpty)) sagas.clear();
    final others = this.others(universe);
    return [...sagas, if (sagas.isNotEmpty && others.isNotEmpty) (saga: null, items: others)];
  }

  List<AggregatedItem> others(FluxerUniverse universe) {
    final inside = {for (final saga in universe.sagas) ...saga.keys};
    return [for (final MapEntry(:key, :value) in _byKey.entries) if (!inside.contains(key)) value];
  }

  /// Lo que le toca ver: el primero sin ver de cada saga; si faltan, más sin
  /// ver, y por último los vistos.
  List<AggregatedItem> next(FluxerUniverse universe, int count) {
    final ordered = {for (final tile in tiles(universe)) ...tile.items, ...all};
    return <AggregatedItem>{
      for (final tile in tiles(universe)) ?tile.items.where((item) => !item.isPlayed).firstOrNull,
      ...ordered.where((item) => !item.isPlayed),
      ...ordered,
    }.take(count).toList();
  }

  bool get started => all.any((item) => item.isPlayed || _started(item));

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
