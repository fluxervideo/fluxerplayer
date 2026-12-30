// FluxerPlayer: las listas de los submenús «Sagas», «Universos» y «Géneros» de la barra.
// Se piden al entrar en el submenú y se guardan un rato, para que volver a
// entrar sea inmediato.

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_library.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../data/utils/genre_browse_utils.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/genre_grid_card.dart';
import '../fluxer_genres.dart';
import '../home/fluxer_home_layout.dart';
import '../hub/fluxer_hub_client.dart';
import '../sagas/fluxer_sagas_screen.dart';
import '../universes/fluxer_universe_screen.dart';
import '../universes/fluxer_universes.dart';

/// Una opción de la lista: lo que se lee y la pantalla que abre.
typedef FluxerMenuEntry = ({String key, String name, String? image, String Function() route});

class FluxerMenuLists {
  const FluxerMenuLists._();

  static const _maxAge = Duration(minutes: 10);

  static (DateTime, String?, List<FluxerMenuEntry>)? _sagas;
  static (DateTime, String?, List<FluxerMenuEntry>)? _universes;
  static (DateTime, MediaServerClient, List<FluxerMenuEntry>)? _genres;
  static (DateTime, MediaServerClient, List<FluxerMenuEntry>)? _platforms;

  /// La carátula pequeña: la portada de la saga del Hub, o la del elemento.
  static String? _poster(MediaServerClient client, Map<String, dynamic> item) {
    if (item['FluxerSagaPoster'] case final String poster when poster.isNotEmpty) return poster;
    final tag = (item['ImageTags'] as Map?)?['Primary'] as String?;
    if (tag == null) return null;
    return client.imageApi.getPrimaryImageUrl(item['Id'] as String, maxWidth: 120, tag: tag);
  }

  /// La imagen principal de una biblioteca, pequeña, para el menú. Sin ella,
  /// la fila se queda con su icono.
  static String? libraryImage(AggregatedLibrary lib) {
    final tag = lib.imageTags?['Primary'];
    if (tag is! String || !GetIt.instance.isRegistered<MediaServerClientFactory>()) return null;
    try {
      final client = GetIt.instance<MediaServerClientFactory>().clientForServerOrActive(lib.serverId);
      return client.imageApi.getPrimaryImageUrl(lib.imageItemId ?? lib.id, maxWidth: 120, tag: tag);
    } catch (_) {
      return null;
    }
  }

  static List<FluxerMenuEntry>? cachedPlatforms() {
    final cached = _platforms;
    if (cached == null || !GetIt.instance.isRegistered<MediaServerClient>()) return null;
    if (!identical(cached.$2, GetIt.instance<MediaServerClient>())) return null;
    return DateTime.now().difference(cached.$1) < _maxAge ? cached.$3 : null;
  }

  /// Las plataformas, como en la pantalla «Plataformas».
  static Future<List<FluxerMenuEntry>> platforms() async {
    if (cachedPlatforms() case final list?) return list;
    final client = GetIt.instance<MediaServerClient>();
    final serverId = GetIt.instance<MediaServerClientFactory>().serverIdOf(client);
    final result = await FluxerHomeLayout.platforms(client);
    final list = [
      for (final item in result?.$2 ?? const <Map<String, dynamic>>[])
        if (item['Id'] case final String id)
          (
            key: id,
            name: item['Name'] as String? ?? '',
            image: _poster(client, item),
            route: () => Destinations.item(id, serverId: serverId),
          ),
    ];
    _platforms = (DateTime.now(), client, list);
    return list;
  }

  /// Para las pruebas: listas ya cargadas.
  @visibleForTesting
  static void debugSet({List<FluxerMenuEntry>? sagas, List<FluxerMenuEntry>? universes, List<FluxerMenuEntry>? platforms}) {
    final now = DateTime.now();
    _sagas = sagas == null ? null : (now, FluxerHubClient.activeOwner, sagas);
    _universes = universes == null ? null : (now, FluxerHubClient.activeOwner, universes);
    _platforms = platforms == null || !GetIt.instance.isRegistered<MediaServerClient>()
        ? null
        : (now, GetIt.instance<MediaServerClient>(), platforms);
  }

  /// Lo que ya hay sin pedir nada (null: hay que esperar a [sagas]).
  static List<FluxerMenuEntry>? cachedSagas() => _ofOwner(_sagas);

  static List<FluxerMenuEntry>? cachedUniverses() => _ofOwner(_universes);

  static List<FluxerMenuEntry>? _ofOwner((DateTime, String?, List<FluxerMenuEntry>)? cached) {
    if (cached == null || cached.$2 != FluxerHubClient.activeOwner) return null;
    return DateTime.now().difference(cached.$1) < _maxAge ? cached.$3 : null;
  }

  static List<FluxerMenuEntry>? cachedGenres() {
    final cached = _genres;
    if (cached == null || !GetIt.instance.isRegistered<MediaServerClient>()) return null;
    if (!identical(cached.$2, GetIt.instance<MediaServerClient>())) return null;
    return DateTime.now().difference(cached.$1) < _maxAge ? cached.$3 : null;
  }

  /// Todas las sagas, como en la pantalla «Sagas».
  static Future<List<FluxerMenuEntry>> sagas() async {
    if (cachedSagas() case final list?) return list;
    final owner = FluxerHubClient.activeOwner;
    final list = [
      for (final (client, item) in await FluxerHomeLayout.allSagas())
        (
          key: '${item['FluxerSagaId'] ?? item['Id']}',
          name: item['Name'] as String? ?? '',
          image: _poster(client, item),
          route: () => FluxerSagasScreen.routeOf(client, item),
        ),
    ];
    _sagas = (DateTime.now(), owner, list);
    return list;
  }

  /// Todos los universos, en el orden de su pantalla.
  static Future<List<FluxerMenuEntry>> universes() async {
    if (cachedUniverses() case final list?) return list;
    final owner = FluxerHubClient.activeOwner;
    final all = await FluxerUniverses.all();
    if (all == null) throw StateError('universes');
    final list = [
      for (final universe in all)
        (
          key: '${universe.id}',
          name: universe.name,
          image: universe.cardImage?.replaceFirst('/t/p/w1280/', '/t/p/w300/'),
          route: () => FluxerUniverseScreen.location(universe.id),
        ),
    ];
    _universes = (DateTime.now(), owner, list);
    return list;
  }

  static const _videoTypes = ['Movie', 'Series'];
  static const _pageSize = 200;

  /// Los géneros del servidor, juntos los iguales, como en «Todos los géneros».
  static Future<List<FluxerMenuEntry>> genres() async {
    if (cachedGenres() case final list?) return list;
    final client = GetIt.instance<MediaServerClient>();
    final items = <Map<String, dynamic>>[];
    var start = 0;
    while (true) {
      final response = await client.itemsApi.getGenres(
        sortBy: 'SortName',
        sortOrder: 'Ascending',
        recursive: true,
        startIndex: start,
        limit: _pageSize,
        fields: 'ItemCounts',
        includeItemTypes: _videoTypes,
      );
      final page = ((response['Items'] as List?) ?? const []).cast<Map<String, dynamic>>();
      items.addAll(page);
      start += page.length;
      final total = response['TotalRecordCount'] as int?;
      if (page.length < _pageSize || (total != null && start >= total)) break;
    }
    final cards = [
      for (final data in items)
        if (browsableGenreCount(data, normalizedItemTypes: _videoTypes) case final count
            when count > 0 || !genreReportsCounts(data))
          GenreCardData(id: data['Id']?.toString() ?? '', name: data['Name'] as String? ?? '', itemCount: count),
    ];
    final list = [
      for (final genre in fluxerGroupGenres(cards))
        (key: genre.id, name: genre.name, image: null, route: () => Destinations.genre(genre.name, genreId: genre.id)),
    ];
    _genres = (DateTime.now(), client, list);
    return list;
  }
}
