// FluxerPlayer: las listas de los submenús «Sagas» y «Géneros» de la barra.
// Se piden al entrar en el submenú y se guardan un rato, para que volver a
// entrar sea inmediato.

import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/utils/genre_browse_utils.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/genre_grid_card.dart';
import '../fluxer_genres.dart';
import '../home/fluxer_home_layout.dart';
import '../hub/fluxer_hub_client.dart';
import '../sagas/fluxer_sagas_screen.dart';

/// Una opción de la lista: lo que se lee y la pantalla que abre.
typedef FluxerMenuEntry = ({String key, String name, String Function() route});

class FluxerMenuLists {
  const FluxerMenuLists._();

  static const _maxAge = Duration(minutes: 10);

  static (DateTime, String?, List<FluxerMenuEntry>)? _sagas;
  static (DateTime, MediaServerClient, List<FluxerMenuEntry>)? _genres;

  /// Lo que ya hay sin pedir nada (null: hay que esperar a [sagas]).
  static List<FluxerMenuEntry>? cachedSagas() {
    final cached = _sagas;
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
          route: () => FluxerSagasScreen.routeOf(client, item),
        ),
    ];
    _sagas = (DateTime.now(), owner, list);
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
        (key: genre.id, name: genre.name, route: () => Destinations.genre(genre.name, genreId: genre.id)),
    ];
    _genres = (DateTime.now(), client, list);
    return list;
  }
}
