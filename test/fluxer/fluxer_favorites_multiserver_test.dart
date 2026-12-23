// Favoritos de todos los servidores (no solo del activo) y recarga al
// cambiar un favorito.

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/auth/models/server.dart';
import 'package:moonfin/data/repositories/multi_server_repository.dart';
import 'package:moonfin/data/utils/blocked_ratings.dart';
import 'package:moonfin/fluxer/favorites/fluxer_favorites_changes.dart';
import 'package:moonfin/fluxer/favorites/fluxer_favorites_view_model.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements MediaServerClient {}

class _ItemsApi extends Mock implements ItemsApi {}

class _ImageApi extends Mock implements ImageApi {}

class _Multi extends Mock implements MultiServerRepository {}

/// Un servidor de prueba: sus favoritos (id, tipo), ordenados por nombre como
/// haría el servidor, y si responde.
class _FakeServer {
  _FakeServer(this.id, this.favorites);
  final String id;
  final List<(String, String)> favorites;
  bool down = false;
  final images = _ImageApi();
  late final client = _build();

  MediaServerClient _build() {
    final api = _ItemsApi();
    Future<Map<String, dynamic>> answer(Invocation call) async {
      if (down) throw StateError('$id caído');
      final named = call.namedArguments;
      final types = (named[#includeItemTypes] as List<String>?) ?? const [];
      final start = named[#startIndex] as int? ?? 0;
      final limit = named[#limit] as int?;
      final matching = [
        for (final (itemId, type) in favorites)
          if (types.contains(type)) {'Id': itemId, 'Name': itemId, 'SortName': itemId, 'Type': type, 'UserData': {}},
      ]..sort((a, b) => (a['SortName'] as String).compareTo(b['SortName'] as String));
      final page = limit == 0 ? const <Map<String, dynamic>>[] : matching.skip(start).take(limit ?? matching.length).toList();
      return {'Items': page, 'TotalRecordCount': matching.length};
    }

    when(
      () => api.getItems(
        recursive: any(named: 'recursive'),
        isFavorite: any(named: 'isFavorite'),
        includeItemTypes: any(named: 'includeItemTypes'),
        filters: any(named: 'filters'),
        limit: any(named: 'limit'),
        enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
      ),
    ).thenAnswer(answer);
    when(
      () => api.getItems(
        recursive: any(named: 'recursive'),
        isFavorite: any(named: 'isFavorite'),
        includeItemTypes: any(named: 'includeItemTypes'),
        filters: any(named: 'filters'),
        sortBy: any(named: 'sortBy'),
        sortOrder: any(named: 'sortOrder'),
        startIndex: any(named: 'startIndex'),
        limit: any(named: 'limit'),
        fields: any(named: 'fields'),
        enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
      ),
    ).thenAnswer(answer);
    final client = _Client();
    when(() => client.itemsApi).thenReturn(api);
    when(() => client.imageApi).thenReturn(images);
    when(() => client.baseUrl).thenReturn('https://$id.test');
    return client;
  }

  ServerUserSession get session => ServerUserSession(
        server: Server(
          id: id,
          name: id,
          address: 'https://$id.test',
          version: '4.10',
          serverType: ServerType.emby,
          dateAdded: DateTime(2026),
        ),
        userId: 'u',
        client: client,
      );
}

void main() {
  late UserPreferences prefs;
  late _FakeServer amber;
  late _FakeServer beryl;
  late FluxerFavoritesViewModel vm;

  setUp(() async {
    await GetIt.instance.reset();
    resetParentalFilterCache();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    await prefs.set(UserPreferences.enableMultiServerLibraries, true);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);

    amber = _FakeServer('amber', [('La Odisea', 'Movie'), ('Los Soprano', 'Series')]);
    beryl = _FakeServer('beryl', [('Better Call Saul', 'Series')]);
    final multi = _Multi();
    when(() => multi.getLoggedInServers()).thenAnswer((_) async => [amber.session, beryl.session]);
    GetIt.instance.registerSingleton<MultiServerRepository>(multi);

    // El cliente activo es Amber, como en la tele de Miguel.
    vm = FluxerFavoritesViewModel(client: amber.client, prefs: prefs);
  });

  tearDown(() async {
    vm.dispose();
    await GetIt.instance.reset();
  });

  List<String> seriesIds() => [
        for (final g in vm.groups)
          if (g.type == FavoriteTypeFilter.series) ...[for (final i in g.items) i.id],
      ];

  test('salen los favoritos de todos los servidores, no solo del activo', () async {
    await vm.load();

    expect(vm.state, FluxerFavoritesState.ready);
    expect(seriesIds(), ['Better Call Saul', 'Los Soprano']);
    expect(vm.totalOf(FavoriteTypeFilter.series), 2);
    expect(vm.total, 3);
  });

  test('cada tarjeta lleva su servidor y pide las imágenes al suyo', () async {
    await vm.load();
    final bcs = vm.groups.expand((g) => g.items).firstWhere((i) => i.id == 'Better Call Saul');

    expect(bcs.serverId, 'beryl');
    expect(identical(vm.imageApiFor(bcs), beryl.images), isTrue);
  });

  test('un servidor caído no se lleva la lista', () async {
    beryl.down = true;
    await vm.load();

    expect(vm.state, FluxerFavoritesState.ready);
    expect(seriesIds(), ['Los Soprano']);
  });

  test('la cuadrícula pagina entre servidores sin perder ni repetir', () async {
    amber.favorites
      ..clear()
      ..addAll([for (var i = 0; i < 70; i++) ('a${i.toString().padLeft(3, '0')}', 'Movie')]);
    beryl.favorites
      ..clear()
      ..addAll([for (var i = 0; i < 30; i++) ('b${i.toString().padLeft(3, '0')}', 'Movie')]);

    await vm.setTab(FluxerFavoritesTab.movies);
    expect(vm.gridItems.length, 60);
    expect(vm.gridTotal, 100);
    expect(vm.hasMore, isTrue);
    while (vm.hasMore) {
      await vm.loadMore();
    }

    final ids = [for (final i in vm.gridItems) i.id];
    expect(ids.length, 100);
    expect(ids.toSet().length, 100);
    expect(ids, [...ids]..sort());
  });

  test('al añadir un favorito la lista se vuelve a pedir sola', () async {
    await vm.load();
    expect(seriesIds(), isNot(contains('Breaking Bad')));

    beryl.favorites.add(('Breaking Bad', 'Series'));
    FluxerFavoritesChanges.changed();
    await Future<void>.delayed(const Duration(milliseconds: 900));
    await pumpEventQueue();

    expect(vm.state, FluxerFavoritesState.ready);
    expect(seriesIds(), ['Better Call Saul', 'Breaking Bad', 'Los Soprano']);
  });

  group('socket', () {
    test('cuenta como cambio un favorito nuevo o uno que cambia', () {
      expect(FluxerFavoritesChanges.socketChanges(null, true), isTrue);
      expect(FluxerFavoritesChanges.socketChanges(false, true), isTrue);
      expect(FluxerFavoritesChanges.socketChanges(true, false), isTrue);
    });

    test('no cuenta lo que no cambia ni lo desconocido que llega sin favorito', () {
      expect(FluxerFavoritesChanges.socketChanges(true, true), isFalse);
      expect(FluxerFavoritesChanges.socketChanges(null, false), isFalse);
      expect(FluxerFavoritesChanges.socketChanges(null, null), isFalse);
    });
  });
}
