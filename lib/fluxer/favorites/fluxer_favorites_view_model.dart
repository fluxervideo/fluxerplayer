// FluxerPlayer: datos de la vista de Favoritos propia de Fluxer.
//
// Pestañas Todo / Películas / Series y filtro Todos / Pendientes / Vistas.
// «Todo» son grupos (una fila por tipo con algo); Películas y Series, una
// cuadrícula que se carga por partes. Aparte de la de Moonfin a propósito:
// si Moonfin cambia la suya, esta no se entera.
//
// Pregunta a todos los servidores con sesión (como la fila «Favoritos» del
// inicio), no solo al activo: un favorito de beryl no salía estando en Amber.
// Un servidor que falla no se lleva la lista. Se vuelve a pedir sola cuando
// cambian los favoritos (FluxerFavoritesChanges).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../data/models/aggregated_item.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../../data/utils/aggregated_item_sort.dart';
import '../../data/services/user_data_sync.dart';
import '../../data/utils/blocked_ratings.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../util/network_errors.dart';
import 'fluxer_favorites_changes.dart';

enum FluxerFavoritesTab { all, movies, series }

enum FluxerFavoritesStatus { all, pending, watched }

enum FluxerFavoritesState { loading, ready, error }

/// Una fila de «Todo»: lo primero de un tipo y cuántos hay en total.
class FluxerFavoritesGroup {
  const FluxerFavoritesGroup(this.type, this.items, this.total);
  final FavoriteTypeFilter type;
  final List<AggregatedItem> items;
  final int total;
}

/// Un servidor del que salen favoritos: su id (el de las tarjetas, para abrir
/// la ficha y pedir las imágenes) y su cliente.
class _Source {
  _Source(this.serverId, this.client);
  final String serverId;
  final MediaServerClient client;

  // Cuadrícula: lo pedido a este servidor y aún no enseñado, cuántos lleva
  // pedidos y cuántos tiene.
  List<AggregatedItem> buffer = const [];
  int fetched = 0;
  int? total;
  bool failed = false;
  bool get exhausted => failed || (total != null && fetched >= total!);
}

class FluxerFavoritesViewModel extends ChangeNotifier {
  FluxerFavoritesViewModel({required MediaServerClient client, required UserPreferences prefs})
      : _client = client, // ignore: prefer_initializing_formals
        _prefs = prefs { // ignore: prefer_initializing_formals
    _tab = _prefs.get(tabPreference);
    _status = _prefs.get(statusPreference);
    _sortBy = _prefs.get(UserPreferences.librarySortBy(_sortKey));
    _sortDirection = _prefs.get(UserPreferences.librarySortDirection(_sortKey));
    userDataSync.addListener(_onUserDataChanged);
    FluxerFavoritesChanges.revision.addListener(_onFavoritesChanged);
  }

  final MediaServerClient _client;
  final UserPreferences _prefs;

  /// El orden es el mismo que el de las otras vistas de Favoritos.
  static const _sortKey = 'favorites';
  static const groupLimit = 20;
  static const _pageSize = 60;
  static const _fields =
      'Type,UserData,CommunityRating,CriticRating,OfficialRating,RunTimeTicks,ProductionYear,Status,'
      'ImageTags,BackdropImageTags,ParentBackdropItemId,ParentBackdropImageTags,Overview,Genres,'
      'SeriesName,SeriesId,ParentIndexNumber,IndexNumber,ParentLogoItemId,ParentLogoImageTag,'
      'ParentThumbItemId,ParentThumbImageTag,ChildCount,RecursiveItemCount,'
      // Para ordenar juntos los de varios servidores (sortAggregatedItems).
      'SortName,DateCreated,PremiereDate,DateLastContentAdded';

  static final tabPreference = EnumPreference(
    key: 'fluxer_favorites_tab',
    defaultValue: FluxerFavoritesTab.all,
    values: FluxerFavoritesTab.values,
  );
  static final statusPreference = EnumPreference(
    key: 'fluxer_favorites_status',
    defaultValue: FluxerFavoritesStatus.all,
    values: FluxerFavoritesStatus.values,
  );

  /// Los grupos de «Todo», en este orden. Lista para ver no: va por Seerr,
  /// que en Fluxer está apagado.
  static const allGroups = [
    FavoriteTypeFilter.series,
    FavoriteTypeFilter.movie,
    FavoriteTypeFilter.episode,
    FavoriteTypeFilter.collection,
    FavoriteTypeFilter.person,
    FavoriteTypeFilter.musicVideo,
    FavoriteTypeFilter.musicArtist,
    FavoriteTypeFilter.musicAlbum,
    FavoriteTypeFilter.audio,
  ];

  /// Lo único que tiene sentido marcar como visto o pendiente.
  static const watchableGroups = [
    FavoriteTypeFilter.series,
    FavoriteTypeFilter.movie,
    FavoriteTypeFilter.episode,
  ];

  late FluxerFavoritesTab _tab;
  FluxerFavoritesTab get tab => _tab;
  late FluxerFavoritesStatus _status;
  FluxerFavoritesStatus get status => _status;
  late LibrarySortBy _sortBy;
  LibrarySortBy get sortBy => _sortBy;
  late SortDirection _sortDirection;
  SortDirection get sortDirection => _sortDirection;

  FluxerFavoritesState _state = FluxerFavoritesState.loading;
  FluxerFavoritesState get state => _state;
  Object? _error;
  Object? get error => _error;
  bool _networkError = false;
  bool get isNetworkError => _networkError;

  /// Totales sin filtrar, por tipo: pestañas y cabecera.
  final Map<FavoriteTypeFilter, int> _totals = {};
  int totalOf(FavoriteTypeFilter type) => _totals[type] ?? 0;
  int get total => _totals.values.fold(0, (a, b) => a + b);
  int get allTabTotal => total;

  /// Pendientes y vistas de lo que abarca la pestaña.
  int? _pendingCount;
  int? get pendingCount => _pendingCount;
  int? _watchedCount;
  int? get watchedCount => _watchedCount;

  List<FluxerFavoritesGroup> _groups = const [];
  List<FluxerFavoritesGroup> get groups => _groups;

  /// Grupo de «Todo» abierto entero («Ver las N»), o null.
  FavoriteTypeFilter? _openGroup;
  FavoriteTypeFilter? get openedGroup => _openGroup;

  List<AggregatedItem> _gridItems = const [];
  List<AggregatedItem> get gridItems => _gridItems;
  int _gridTotal = 0;
  int get gridTotal => _gridTotal;
  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _sources.any((s) => s.buffer.isNotEmpty || !s.exhausted);

  /// Los servidores de la última carga.
  List<_Source> _sources = const [];

  /// ¿Cuadrícula (Películas, Series o un grupo abierto) o filas de «Todo»?
  bool get showsGrid => _tab != FluxerFavoritesTab.all || _openGroup != null;

  AggregatedItem? _focused;
  AggregatedItem? get focusedItem => _focused;

  /// «T1 E17» del siguiente episodio de la serie enfocada.
  String? _nextUp;
  String? get nextUp => _nextUp;
  final Map<String, String?> _nextUpCache = {};

  int _generation = 0;
  bool _disposed = false;

  /// Imágenes del servidor de [item] (cada tarjeta puede ser de uno).
  ImageApi imageApiFor(AggregatedItem? item) {
    if (item == null) return _client.imageApi;
    for (final s in _sources) {
      if (s.serverId == item.serverId) return s.client.imageApi;
    }
    return _client.imageApi;
  }

  MediaServerClient _clientFor(AggregatedItem item) {
    for (final s in _sources) {
      if (s.serverId == item.serverId) return s.client;
    }
    return _client;
  }

  String get _sortOrder => _sortDirection == SortDirection.ascending ? 'Ascending' : 'Descending';

  /// Todos los servidores con sesión; si no hay o falla, el activo.
  Future<List<_Source>> _loadSources() async {
    final getIt = GetIt.instance;
    if (_prefs.get(UserPreferences.enableMultiServerLibraries) && getIt.isRegistered<MultiServerRepository>()) {
      try {
        final sessions = await getIt<MultiServerRepository>().getLoggedInServers();
        if (sessions.isNotEmpty) return [for (final s in sessions) _Source(s.server.id, s.client)];
      } catch (_) {}
    }
    return [_Source(_client.baseUrl, _client)];
  }

  FavoriteTypeFilter? get _gridType => switch (_tab) {
        FluxerFavoritesTab.movies => FavoriteTypeFilter.movie,
        FluxerFavoritesTab.series => FavoriteTypeFilter.series,
        FluxerFavoritesTab.all => _openGroup,
      };

  List<String> get _scopeTypes => switch (_tab) {
        FluxerFavoritesTab.movies => const ['Movie'],
        FluxerFavoritesTab.series => const ['Series'],
        FluxerFavoritesTab.all => const ['Series', 'Movie', 'Episode'],
      };

  List<String>? _filtersFor(FavoriteTypeFilter type) {
    if (!watchableGroups.contains(type)) return null;
    return switch (_status) {
      FluxerFavoritesStatus.all => null,
      FluxerFavoritesStatus.pending => const ['IsUnplayed'],
      FluxerFavoritesStatus.watched => const ['IsPlayed'],
    };
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    userDataSync.removeListener(_onUserDataChanged);
    FluxerFavoritesChanges.revision.removeListener(_onFavoritesChanged);
    super.dispose();
  }

  Future<void> setTab(FluxerFavoritesTab value) async {
    if (_tab == value && _openGroup == null) return;
    _tab = value;
    _openGroup = null;
    unawaited(_prefs.set(tabPreference, value));
    await load();
  }

  Future<void> setStatus(FluxerFavoritesStatus value) async {
    if (_status == value) return;
    _status = value;
    unawaited(_prefs.set(statusPreference, value));
    await load();
  }

  Future<void> openGroup(FavoriteTypeFilter type) async {
    if (type == FavoriteTypeFilter.movie) return setTab(FluxerFavoritesTab.movies);
    if (type == FavoriteTypeFilter.series) return setTab(FluxerFavoritesTab.series);
    _openGroup = type;
    await load(keepCounts: true);
  }

  /// Vuelve de un grupo abierto a las filas de «Todo». false si no había.
  bool closeGroup() {
    if (_openGroup == null) return false;
    _openGroup = null;
    unawaited(load(keepCounts: true));
    return true;
  }

  Future<void> setSortBy(LibrarySortBy value) async {
    if (_sortBy == value) return;
    _sortBy = value;
    await _prefs.set(UserPreferences.librarySortBy(_sortKey), value);
    await load(keepCounts: true);
  }

  Future<void> toggleSortDirection() async {
    _sortDirection =
        _sortDirection == SortDirection.ascending ? SortDirection.descending : SortDirection.ascending;
    await _prefs.set(UserPreferences.librarySortDirection(_sortKey), _sortDirection);
    await load(keepCounts: true);
  }

  /// [silent]: sin pasar por «cargando» ni vaciar lo que se ve; lo nuevo
  /// sustituye a lo de antes cuando llega (al cambiar los favoritos).
  Future<void> load({bool keepCounts = false, bool silent = false}) async {
    final generation = ++_generation;
    if (!silent) {
      _state = FluxerFavoritesState.loading;
      _groups = const [];
      _gridItems = const [];
      _gridTotal = 0;
      if (!keepCounts) {
        _pendingCount = null;
        _watchedCount = null;
      }
      notifyListeners();
    }
    try {
      final sources = await _loadSources();
      if (generation != _generation) return;
      _sources = sources;
      final counts = keepCounts && _totals.isNotEmpty ? Future<void>.value() : _loadCounts(generation);
      final gridType = _gridType;
      if (gridType != null) {
        await Future.wait([counts, _fetchGridPage(gridType, generation, fresh: true)]);
      } else {
        await Future.wait([counts, _loadGroups(generation)]);
      }
      if (generation != _generation) return;
      if (silent && gridType == null) _gridItems = const [];
      if (silent && gridType != null) _groups = const [];
      _state = FluxerFavoritesState.ready;
    } catch (e) {
      if (generation != _generation) return;
      // Recarga callada que falla: se queda lo que había.
      if (silent && _state == FluxerFavoritesState.ready) return;
      _error = e;
      _networkError = isNetworkException(e);
      _state = FluxerFavoritesState.error;
    }
    notifyListeners();
  }

  /// Suma de todos los servidores. Lanza solo si fallan todos.
  Future<int> _count(List<String> types, {List<String>? filters}) async {
    final counts = await Future.wait([
      for (final source in _sources)
        source.client.itemsApi
            .getItems(
              recursive: true,
              isFavorite: true,
              includeItemTypes: types,
              filters: filters,
              limit: 0,
              enableTotalRecordCount: true,
            )
            .then<int?>((r) => r['TotalRecordCount'] as int? ?? 0)
            .catchError((_) => null),
    ]);
    if (counts.every((c) => c == null)) throw StateError('favorites count');
    return counts.fold<int>(0, (sum, c) => sum + (c ?? 0));
  }

  Future<void> _loadCounts(int generation) async {
    final totals = await Future.wait([for (final type in allGroups) _count(type.itemTypes!).catchError((_) => 0)]);
    final scope = _scopeTypes;
    final status = await Future.wait([
      _count(scope, filters: const ['IsUnplayed']).catchError((_) => -1),
      _count(scope, filters: const ['IsPlayed']).catchError((_) => -1),
    ]);
    if (generation != _generation) return;
    _totals
      ..clear()
      ..addEntries([for (var i = 0; i < allGroups.length; i++) MapEntry(allGroups[i], totals[i])]);
    _pendingCount = status[0] < 0 ? null : status[0];
    _watchedCount = status[1] < 0 ? null : status[1];
  }

  /// Una página de un servidor: lo que se enseña, cuántos devolvió y cuántos tiene.
  Future<(List<AggregatedItem>, int, int)> _fetch(_Source source, FavoriteTypeFilter type, int start, int limit) async {
    final response = await source.client.itemsApi.getItems(
      recursive: true,
      isFavorite: true,
      includeItemTypes: type.itemTypes,
      filters: _filtersFor(type),
      sortBy: _sortBy.apiValue,
      sortOrder: _sortOrder,
      startIndex: start,
      limit: limit,
      fields: _fields,
      enableTotalRecordCount: true,
    );
    final raws = (response['Items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final items = [
      for (final raw in raws) AggregatedItem(id: raw['Id']?.toString() ?? '', serverId: source.serverId, rawData: raw),
    ];
    return (withoutBlockedItems(items), raws.length, response['TotalRecordCount'] as int? ?? raws.length);
  }

  /// Los primeros [limit] de [type] entre todos los servidores, ya ordenados,
  /// y el total sumado. null si fallan todos.
  Future<(List<AggregatedItem>, int, int)?> _fetchMerged(FavoriteTypeFilter type, int limit) async {
    final results = await Future.wait([
      for (final source in _sources)
        _fetch(source, type, 0, limit).then<(List<AggregatedItem>, int, int)?>((r) => r).catchError((_) => null),
    ]);
    if (results.every((r) => r == null)) return null;
    final merged = sortAggregatedItems(
      [for (final r in results) ...?r?.$1],
      sortBy: _sortBy.apiValue,
      sortOrder: _sortOrder,
    );
    final total = results.fold<int>(0, (sum, r) => sum + (r?.$3 ?? 0));
    final taken = merged.take(limit).toList();
    return (taken, taken.length, total);
  }

  Future<void> _loadGroups(int generation) async {
    final types = _status == FluxerFavoritesStatus.all ? allGroups : watchableGroups;
    final results = await Future.wait([for (final type in types) _fetchMerged(type, groupLimit)]);
    if (generation != _generation) return;
    if (results.every((r) => r == null)) throw StateError('favorites');
    _groups = [
      for (var i = 0; i < types.length; i++)
        if (results[i] != null && results[i]!.$1.isNotEmpty) FluxerFavoritesGroup(types[i], results[i]!.$1, results[i]!.$3),
    ];
  }

  /// La página siguiente de la cuadrícula: cada servidor rellena lo suyo
  /// hasta tener una página por delante, se ordena todo junto y se enseñan
  /// los primeros; lo que sobra espera a la página siguiente. Así no se
  /// pierde ni se repite ninguno.
  Future<void> _fetchGridPage(FavoriteTypeFilter type, int generation, {bool fresh = false}) async {
    if (fresh) {
      for (final s in _sources) {
        s
          ..buffer = const []
          ..fetched = 0
          ..total = null
          ..failed = false;
      }
    }
    final sources = _sources;
    await Future.wait([
      for (final source in sources)
        if (source.buffer.length < _pageSize && !source.exhausted)
          _fetch(source, type, source.fetched, _pageSize).then((r) {
            final (items, fetched, total) = r;
            source
              ..buffer = [...source.buffer, ...items]
              ..fetched = source.fetched + fetched
              ..total = total;
            // El servidor dice que hay más pero no da nada: no insistir.
            if (fetched == 0) source.total = source.fetched;
          }).catchError((_) {
            source.failed = true;
          }),
    ]);
    if (generation != _generation || !identical(sources, _sources)) return;
    if (fresh && sources.every((s) => s.failed)) throw StateError('favorites');
    final merged = sortAggregatedItems(
      [for (final s in sources) ...s.buffer],
      sortBy: _sortBy.apiValue,
      sortOrder: _sortOrder,
    );
    final page = merged.take(_pageSize).toList();
    final shown = Set<AggregatedItem>.identity()..addAll(page);
    for (final s in sources) {
      s.buffer = [for (final i in s.buffer) if (!shown.contains(i)) i];
    }
    _gridItems = fresh ? page : [..._gridItems, ...page];
    _gridTotal = sources.fold<int>(0, (sum, s) => sum + (s.total ?? 0));
  }

  Future<void> loadMore() async {
    final type = _gridType;
    if (type == null || _loadingMore || !hasMore || _state != FluxerFavoritesState.ready) return;
    _loadingMore = true;
    notifyListeners();
    final generation = _generation;
    try {
      await _fetchGridPage(type, generation);
    } catch (_) {}
    _loadingMore = false;
    notifyListeners();
  }

  void setFocusedItem(AggregatedItem? item) {
    if (item?.id == _focused?.id) return;
    _focused = item;
    _nextUp = item == null ? null : _nextUpCache[item.id];
    notifyListeners();
    if (item != null && item.type == 'Series' && !_nextUpCache.containsKey(item.id)) {
      unawaited(_loadNextUp(item));
    }
  }

  Future<void> _loadNextUp(AggregatedItem series) async {
    String? label;
    try {
      final response =
          await _clientFor(series).itemsApi.getNextUp(seriesId: series.id, limit: 1, fields: 'ParentIndexNumber,IndexNumber');
      final items = (response['Items'] as List? ?? const []).cast<Map<String, dynamic>>();
      if (items.isNotEmpty) {
        final season = items.first['ParentIndexNumber'];
        final episode = items.first['IndexNumber'];
        if (season != null && episode != null) label = 'T$season E$episode';
      }
    } catch (_) {
      return;
    }
    _nextUpCache[series.id] = label;
    if (_focused?.id == series.id) {
      _nextUp = label;
      notifyListeners();
    }
  }

  /// Lo visto en otro sitio se repinta, y lo que deja de ser favorito sale.
  void _onUserDataChanged() {
    bool unfavorited(AggregatedItem item) => userDataSync.favoriteFor(item.id) == false;
    var changed = false;
    final grid = userDataSync.applyAll(_gridItems);
    final keptGrid = grid.where((i) => !unfavorited(i)).toList();
    if (!identical(grid, _gridItems) || keptGrid.length != grid.length) {
      final removed = grid.length - keptGrid.length;
      _gridTotal = (_gridTotal - removed).clamp(0, _gridTotal);
      _gridItems = keptGrid;
      changed = true;
    }
    final groups = <FluxerFavoritesGroup>[];
    for (final group in _groups) {
      final patched = userDataSync.applyAll(group.items);
      final kept = patched.where((i) => !unfavorited(i)).toList();
      if (!identical(patched, group.items) || kept.length != patched.length) changed = true;
      final removed = patched.length - kept.length;
      if (kept.isNotEmpty) groups.add(FluxerFavoritesGroup(group.type, kept, group.total - removed));
    }
    if (changed) {
      _groups = groups;
      _nextUpCache.clear();
      notifyListeners();
    }
  }

  /// Se ha añadido o quitado un favorito (aquí o en otra pantalla): se vuelve
  /// a pedir lo que se ve, sin pasar por «cargando».
  void _onFavoritesChanged() {
    if (_disposed) return;
    _nextUpCache.clear();
    unawaited(load(silent: true));
  }
}
