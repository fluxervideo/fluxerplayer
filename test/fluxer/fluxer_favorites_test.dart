import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/utils/blocked_ratings.dart';
import 'package:moonfin/fluxer/favorites/fluxer_favorites_reset.dart';
import 'package:moonfin/fluxer/favorites/fluxer_favorites_view_model.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements MediaServerClient {}

class _ItemsApi extends Mock implements ItemsApi {}

/// Favoritos de prueba: tipo y si está visto.
const _library = <(String, String, bool)>[
  ('m1', 'Movie', false),
  ('m2', 'Movie', true),
  ('m3', 'Movie', false),
  ('s1', 'Series', false),
  ('s2', 'Series', true),
  ('p1', 'Person', false),
];

Map<String, dynamic> _answer(Invocation call) {
  final named = call.namedArguments;
  final types = (named[#includeItemTypes] as List<String>?) ?? const [];
  final filters = (named[#filters] as List<String>?) ?? const [];
  final limit = named[#limit] as int?;
  final matching = [
    for (final (id, type, played) in _library)
      if (types.contains(type) &&
          (!filters.contains('IsPlayed') || played) &&
          (!filters.contains('IsUnplayed') || !played))
        {
          'Id': id,
          'Name': id,
          'Type': type,
          'UserData': {'Played': played},
        },
  ];
  return {
    'Items': limit == 0 ? const [] : matching.take(limit ?? matching.length).toList(),
    'TotalRecordCount': matching.length,
  };
}

void main() {
  late UserPreferences prefs;
  late PreferenceStore store;
  late _ItemsApi api;
  late FluxerFavoritesViewModel vm;

  setUp(() async {
    await GetIt.instance.reset();
    resetParentalFilterCache();
    SharedPreferences.setMockInitialValues({});
    store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance.registerSingleton<UserPreferences>(prefs);

    api = _ItemsApi();
    when(
      () => api.getItems(
        recursive: any(named: 'recursive'),
        isFavorite: any(named: 'isFavorite'),
        includeItemTypes: any(named: 'includeItemTypes'),
        filters: any(named: 'filters'),
        limit: any(named: 'limit'),
        enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
      ),
    ).thenAnswer((call) async => _answer(call));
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
    ).thenAnswer((call) async => _answer(call));
    final client = _Client();
    when(() => client.itemsApi).thenReturn(api);
    when(() => client.baseUrl).thenReturn('https://jellyfin.test');
    vm = FluxerFavoritesViewModel(client: client, prefs: prefs);
  });

  tearDown(() async {
    vm.dispose();
    await GetIt.instance.reset();
  });

  List<FavoriteTypeFilter> groupTypes() => [for (final g in vm.groups) g.type];

  test('«Todo» lleva una fila por tipo con algo, y los totales reales', () async {
    await vm.load();

    expect(vm.state, FluxerFavoritesState.ready);
    expect(groupTypes(), [FavoriteTypeFilter.series, FavoriteTypeFilter.movie, FavoriteTypeFilter.person]);
    expect(vm.total, 6);
    expect(vm.totalOf(FavoriteTypeFilter.movie), 3);
    expect(vm.totalOf(FavoriteTypeFilter.series), 2);
    // Pendientes y vistas solo cuentan películas, series y episodios.
    expect(vm.pendingCount, 3);
    expect(vm.watchedCount, 2);
  });

  test('con «Pendientes» solo quedan películas y series sin ver', () async {
    await vm.load();
    await vm.setStatus(FluxerFavoritesStatus.pending);

    expect(groupTypes(), [FavoriteTypeFilter.series, FavoriteTypeFilter.movie]);
    expect([for (final g in vm.groups) for (final i in g.items) i.id], ['s1', 'm1', 'm3']);
    // El total de arriba no cambia con el filtro.
    expect(vm.total, 6);
  });

  test('la pestaña Películas es una cuadrícula filtrada', () async {
    await vm.load();
    await vm.setTab(FluxerFavoritesTab.movies);
    await vm.setStatus(FluxerFavoritesStatus.watched);

    expect(vm.showsGrid, isTrue);
    expect([for (final i in vm.gridItems) i.id], ['m2']);
    expect(vm.pendingCount, 2);
    expect(vm.watchedCount, 1);
  });

  test('pestaña y filtro se recuerdan', () async {
    await vm.setTab(FluxerFavoritesTab.series);
    await vm.setStatus(FluxerFavoritesStatus.pending);

    expect(prefs.get(FluxerFavoritesViewModel.tabPreference), FluxerFavoritesTab.series);
    expect(prefs.get(FluxerFavoritesViewModel.statusPreference), FluxerFavoritesStatus.pending);
  });

  test('«Ver todo» de un grupo lo abre entero y atrás vuelve a las filas', () async {
    await vm.load();
    await vm.openGroup(FavoriteTypeFilter.person);

    expect(vm.openedGroup, FavoriteTypeFilter.person);
    expect([for (final i in vm.gridItems) i.id], ['p1']);

    expect(vm.closeGroup(), isTrue);
    await pumpEventQueue();
    expect(vm.openedGroup, isNull);
    expect(vm.showsGrid, isFalse);
  });

  test('«Ver todo» de Películas salta a su pestaña', () async {
    await vm.load();
    await vm.openGroup(FavoriteTypeFilter.movie);

    expect(vm.tab, FluxerFavoritesTab.movies);
    expect(vm.openedGroup, isNull);
  });

  group('vista nueva para todos', () {
    test('la vista de Fluxer es la de por defecto', () {
      expect(prefs.get(UserPreferences.favoritesViewStyle), FavoritesViewStyle.fluxer);
    });

    test('lo elegido antes se olvida al arrancar hasta que llega el Hub', () async {
      await prefs.set(UserPreferences.favoritesViewStyle, FavoritesViewStyle.library);
      fluxerResetFavoritesViewLocally(store);
      expect(prefs.get(UserPreferences.favoritesViewStyle), FavoritesViewStyle.fluxer);
    });

    test('lo que trae el Hub no se aplica una vez; luego sí', () async {
      final first = <String, dynamic>{'favoritesViewStyle': 'home', 'other': 1};
      fluxerResetFavoritesViewFromHub(first, store);
      expect(first.containsKey('favoritesViewStyle'), isFalse);
      expect(first['other'], 1);

      // Elegida otra vez después: se respeta.
      await prefs.set(UserPreferences.favoritesViewStyle, FavoritesViewStyle.home);
      fluxerResetFavoritesViewLocally(store);
      final later = <String, dynamic>{'favoritesViewStyle': 'home'};
      fluxerResetFavoritesViewFromHub(later, store);
      expect(later['favoritesViewStyle'], 'home');
      expect(prefs.get(UserPreferences.favoritesViewStyle), FavoritesViewStyle.home);
    });
  });
}
