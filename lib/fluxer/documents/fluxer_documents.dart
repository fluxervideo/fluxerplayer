// FluxerPlayer: Documentos (PDF) de una película o serie. Se suben desde el
// Hub a un servidor y el Hub da a la app la lista con enlaces firmados. Salen
// entre los extras de la ficha, un grupo por categoría, y se abren en
// FluxerDocumentScreen.
//
// Enganches: los extras de la ficha (item_detail_view_model.dart), sus grupos
// (detail_extras.dart), la portada (ImageApi.fluxerPrimaryUrls), la ruta
// /item/fluxerdoc-<id> (app_router.dart) y los estilos que reproducen el
// extra en vez de abrirlo (spotlight y minimalist).

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_item.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';

class FluxerDocument {
  FluxerDocument({
    required this.id,
    required this.title,
    required this.category,
    required this.url,
    required this.type,
    required this.tmdbId,
    this.season,
    this.episode,
    this.spoilerUntilSeason,
    this.language,
    this.pages,
    this.coverUrl,
    this.expiresAt,
  });

  final int id;
  final String title;

  /// books, art u other.
  final String category;
  final String url;

  /// movie o series, y el id de TMDb de la película o serie.
  final String type;
  final String tmdbId;

  /// De una temporada o un episodio; null = de toda la serie.
  final int? season;
  final int? episode;

  /// Oculto hasta tener vista entera esta temporada.
  final int? spoilerUntilSeason;
  final String? language;
  final int? pages;
  final String? coverUrl;

  /// Cuándo caduca [url].
  final DateTime? expiresAt;

  String get itemId => '${FluxerDocuments.idPrefix}$id';

  bool get expired => expiresAt != null && DateTime.now().isAfter(expiresAt!.subtract(const Duration(minutes: 2)));

  static FluxerDocument? fromJson(Map<String, dynamic> json, {required String type, required String tmdbId}) {
    final id = (json['id'] as num?)?.toInt();
    final url = json['url'] as String?;
    final title = (json['title'] as String?)?.trim();
    if (id == null || url == null || url.isEmpty || title == null || title.isEmpty) return null;
    int? number(String key) => (json[key] as num?)?.toInt();
    final expires = number('expires_at');
    return FluxerDocument(
      id: id,
      title: title,
      category: FluxerDocuments.categories.contains(json['category']) ? json['category'] as String : 'other',
      url: url,
      type: type,
      tmdbId: tmdbId,
      season: number('season'),
      episode: number('episode'),
      spoilerUntilSeason: number('spoiler_until_season'),
      language: (json['language'] as String?)?.trim(),
      pages: number('pages'),
      coverUrl: json['cover_url'] as String?,
      expiresAt: expires == null ? null : DateTime.fromMillisecondsSinceEpoch(expires * 1000),
    );
  }
}

class FluxerDocuments {
  FluxerDocuments._();

  static const idPrefix = 'fluxerdoc-';
  static const categories = ['books', 'art', 'other'];
  static const route = '/fluxer/document/:id';

  static String location(int id) => '/fluxer/document/$id';

  /// Los ya leídos, por id, para abrirlos.
  static final Map<int, FluxerDocument> _byId = {};
  static final Map<String, (DateTime, List<FluxerDocument>)> _cache = {};

  /// Id de TMDb de cada serie, por su id en el servidor.
  static final Map<String, String> _seriesTmdb = {};

  static FluxerDocument? byId(int id) => _byId[id];

  static bool isDocument(AggregatedItem item) => item.id.startsWith(idPrefix);

  /// Solo en un servidor de Fluxer, y en películas, series, temporadas y episodios.
  static bool appliesTo(AggregatedItem? item) =>
      item != null &&
      const {'Movie', 'Series', 'Season', 'Episode'}.contains(item.type) &&
      FluxerServers.activeIsFluxer;

  /// Los documentos de una película o serie, de la caché si son de hace poco.
  static Future<List<FluxerDocument>> fetch(String type, String tmdbId, {bool fresh = false}) async {
    final key = '$type:$tmdbId';
    final cached = _cache[key];
    if (!fresh && cached != null && DateTime.now().difference(cached.$1) < const Duration(minutes: 5) &&
        !cached.$2.any((d) => d.expired)) {
      return cached.$2;
    }
    try {
      final data = await FluxerHubClient.instance.documents(type, tmdbId).timeout(const Duration(seconds: 10));
      if (data == null) return cached?.$2 ?? const [];
      final docs = [
        for (final raw in (data['documents'] as List?) ?? const [])
          if (raw is Map) ?FluxerDocument.fromJson(raw.cast<String, dynamic>(), type: type, tmdbId: tmdbId),
      ];
      for (final doc in docs) {
        _byId[doc.id] = doc;
        final cover = doc.coverUrl;
        if (cover != null && cover.isNotEmpty) ImageApi.fluxerPrimaryUrls[doc.itemId] = cover;
      }
      _cache[key] = (DateTime.now(), docs);
      return docs;
    } catch (_) {
      return cached?.$2 ?? const [];
    }
  }

  /// Los documentos que puede ver quien está en la ficha de [item]: los de su
  /// película o serie, sin los que destriparían una temporada sin terminar.
  static Future<List<FluxerDocument>> loadFor(AggregatedItem item, MediaServerClient client) async {
    if (!appliesTo(item)) return const [];
    final isMovie = item.type == 'Movie';
    final seriesId = item.type == 'Series' ? item.id : item.seriesId;
    final tmdbId = isMovie || item.type == 'Series' ? item.tmdbId : await _tmdbOfSeries(seriesId, client);
    if (tmdbId == null || tmdbId.isEmpty) return const [];
    final docs = await fetch(isMovie ? 'movie' : 'series', tmdbId);
    if (isMovie || !docs.any((d) => d.spoilerUntilSeason != null)) return docs;
    final watched = await _watchedSeasons(seriesId, client);
    return visibleWithWatched(docs, watched);
  }

  /// [docs] sin los que esperan a una temporada que no está en [watched].
  static List<FluxerDocument> visibleWithWatched(List<FluxerDocument> docs, Set<int>? watched) => [
        for (final doc in docs)
          if (doc.spoilerUntilSeason == null || (watched?.contains(doc.spoilerUntilSeason) ?? false)) doc,
      ];

  static Future<String?> _tmdbOfSeries(String? seriesId, MediaServerClient client) async {
    if (seriesId == null || seriesId.isEmpty) return null;
    final known = _seriesTmdb[seriesId];
    if (known != null) return known;
    try {
      final raw = await client.itemsApi.getItem(seriesId, fields: 'ProviderIds');
      final tmdb = AggregatedItem(id: seriesId, serverId: '', rawData: raw).tmdbId;
      if (tmdb != null && tmdb.isNotEmpty) _seriesTmdb[seriesId] = tmdb;
      return tmdb;
    } catch (_) {
      return null;
    }
  }

  /// Las temporadas vistas enteras; null si no se ha podido saber.
  static Future<Set<int>?> _watchedSeasons(String? seriesId, MediaServerClient client) async {
    if (seriesId == null || seriesId.isEmpty) return null;
    try {
      final data = await client.itemsApi.getSeasons(seriesId, fields: 'UserData');
      return {
        for (final raw in (data['Items'] as List?) ?? const [])
          if (raw is Map)
            if (AggregatedItem(id: '', serverId: '', rawData: raw.cast<String, dynamic>()) case final season
                when season.isPlayed && season.indexNumber != null)
              season.indexNumber!,
      };
    } catch (_) {
      return null;
    }
  }

  /// Los de [docs] que van en la ficha de [item]. En una película, todos; en
  /// una serie, los de toda la serie y los de la temporada elegida
  /// ([pickedSeason]); en una temporada, los suyos; en un episodio, los suyos.
  static List<FluxerDocument> forPage(List<FluxerDocument> docs, AggregatedItem? item, {int? pickedSeason}) {
    if (item == null || docs.isEmpty) return const [];
    bool shown(FluxerDocument d) => switch (item.type) {
          'Movie' => d.type == 'movie',
          'Series' => d.type == 'series' && d.episode == null && (d.season == null || d.season == pickedSeason),
          'Season' => d.type == 'series' && d.episode == null && d.season != null && d.season == item.indexNumber,
          'Episode' => d.type == 'series' &&
              d.season != null &&
              d.season == item.parentIndexNumber &&
              d.episode == item.indexNumber,
          _ => false,
        };
    return [for (final d in docs) if (shown(d)) d];
  }

  static final Expando<AggregatedItem> _items = Expando();

  /// [doc] como un extra más de la ficha (el mismo cada vez, para que la
  /// ficha no lo tome por otro al repintar).
  static AggregatedItem toItem(FluxerDocument doc, String serverId) {
    final known = _items[doc];
    if (known != null && known.serverId == serverId) return known;
    final language = doc.language;
    return _items[doc] = AggregatedItem(
      id: doc.itemId,
      serverId: serverId,
      rawData: {
        'Id': doc.itemId,
        'Name': doc.title,
        'Type': 'Book',
        if (doc.coverUrl != null && doc.coverUrl!.isNotEmpty) 'ImageTags': {'Primary': 'fluxer'},
        'Subtitle': language == null || language.isEmpty || language == 'es' ? 'PDF' : 'PDF · ${language.toUpperCase()}',
        categoryKey: doc.category,
      },
    );
  }

  /// La clave de [AggregatedItem.rawData] con la categoría (detail_extras.dart).
  static const categoryKey = 'FluxerDocumentCategory';

  /// La pantalla de un documento en lugar de la ficha de su «ítem».
  static String? redirect(String path) {
    final match = RegExp('^/item/$idPrefix(\\d+)\$').firstMatch(path);
    return match == null ? null : location(int.parse(match.group(1)!));
  }

  /// Abre [item] si es un documento; false si no lo es.
  static bool open(BuildContext context, AggregatedItem item) {
    if (!isDocument(item)) return false;
    final id = int.tryParse(item.id.substring(idPrefix.length));
    if (id != null) context.push(location(id));
    return true;
  }
}
