// FluxerPlayer: las filas del inicio nuevo: las de Inicio y, entre ellas, las
// suyas. Con el inicio de siempre, las de Inicio tal cual.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/models/home_row.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../l10n/current_app_localizations.dart';
import '../../ui/screens/home/home_row_source.dart';
import '../ads/fluxer_ad.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../gaming/fluxer_menu_lists.dart';
import '../gaming/fluxer_rewards.dart';
import '../gaming/quiz/fluxer_quiz.dart';
import '../home/fluxer_home_layout.dart';
import '../topics/fluxer_topics.dart';
import 'fluxer_new_home.dart';

/// Lo que se ve: todo, o solo un tipo.
enum FluxerHomeTab { all, movies, series }

class FluxerNewHomeRows extends ChangeNotifier implements HomeRowSource {
  FluxerNewHomeRows(this._base) {
    _base.addListener(_onBase);
    FluxerRewards.changed.addListener(_onRewards);
    FluxerQuiz.available.addListener(_changed);
    _wasOn = FluxerNewHome.enabled;
    _onBase();
  }

  final HomeRowSource _base;
  late bool _wasOn;
  bool _disposed = false;

  FluxerHomeTab _tab = FluxerHomeTab.all;
  FluxerHomeTab get tab => _tab;
  set tab(FluxerHomeTab value) {
    if (_tab == value) return;
    _tab = value;
    _changed();
  }

  HomeRow? _recommendedRow;
  List<FluxerMenuEntry> genres = const [];
  List<FluxerTopic> topics = const [];

  /// Logros conseguidos y cuántos hay; null si no se sabe.
  ({int owned, int total})? achievements;

  DateTime? _extrasAt;
  static const _extrasAge = Duration(minutes: 15);

  @override
  void dispose() {
    _disposed = true;
    _base.removeListener(_onBase);
    FluxerRewards.changed.removeListener(_onRewards);
    FluxerQuiz.available.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_disposed) return;
    _shown = null;
    notifyListeners();
  }

  void _onBase() {
    // Lo suyo se pide cuando ya hay algo que ver.
    if (_base.rows.any((row) => !row.isLoading)) _loadExtras();
    if (!_disposed) notifyListeners();
  }

  /// Con cada cambio de ajustes: ¿se ha cambiado de inicio? Lo dice.
  bool sync() {
    final on = FluxerNewHome.enabled;
    if (on == _wasOn) return false;
    _wasOn = on;
    _tab = FluxerHomeTab.all;
    _loadExtras();
    _changed();
    return true;
  }

  // ── Las filas ──────────────────────────────────────────────────────────────

  List<HomeRow>? _shown;
  List<HomeRow> _shownFrom = const [];

  /// Las filtradas, para que cada una siga siendo la misma mientras no cambie la suya.
  final _filtered = <String, (HomeRow, FluxerHomeTab, HomeRow?)>{};

  @override
  List<HomeRow> get rows {
    final base = _base.rows;
    if (!_wasOn || base.isEmpty) return base;
    if (_shown case final shown? when listEquals(base, _shownFrom)) return shown;
    _shownFrom = List.of(base);
    return _shown = _compose(base);
  }

  /// Las que van las primeras, antes de «Recomendado para ti».
  static bool _leads(HomeRow row) =>
      FluxerAd.ofRow(row) != null ||
      switch (row.rowType) {
        HomeRowType.watchParties || HomeRowType.resume || HomeRowType.resumeAudio || HomeRowType.nextUp => true,
        _ => false,
      };

  List<HomeRow> _compose(List<HomeRow> base) {
    if (_tab != FluxerHomeTab.all) {
      return [
        FluxerNewRow.tabs.homeRow,
        for (final row in [...base, ?_recommendedRow]) ?_only(row),
        if (genres.isNotEmpty) FluxerNewRow.genres.homeRow,
      ];
    }
    final lead = base.indexWhere((row) => !_leads(row));
    final at = lead < 0 ? base.length : lead;
    return [
      FluxerNewRow.tabs.homeRow,
      ...base.take(at),
      ?_recommendedRow,
      FluxerNewRow.buttons.homeRow,
      ...base.skip(at),
      if (hasCards) FluxerNewRow.cards.homeRow,
      if (genres.isNotEmpty) FluxerNewRow.genres.homeRow,
      if (topics.isNotEmpty) FluxerNewRow.topics.homeRow,
    ];
  }

  /// Sin logros ni quiz, «Sorpréndeme» ya está en los botones.
  bool get hasCards => FluxerGaming.enabled || FluxerQuiz.offered;

  static bool _matches(AggregatedItem item, FluxerHomeTab tab) => switch (item.type) {
        'Movie' => tab == FluxerHomeTab.movies,
        'Series' || 'Season' || 'Episode' => tab == FluxerHomeTab.series,
        _ => false,
      };

  /// [row] con los títulos de la pestaña; null si no le queda ninguno.
  HomeRow? _only(HomeRow row) {
    if (row.isLoading) return row;
    if (_filtered[row.id] case (final from, final tab, final result) when identical(from, row) && tab == _tab) {
      return result;
    }
    final items = [for (final item in row.items) if (_matches(item, _tab)) item];
    final result = items.isEmpty
        ? null
        : items.length == row.items.length
            ? row
            // Con pocos de los suyos no se carga más: habría que traer la lista entera.
            : row.copyWith(
                items: items,
                totalCount: items.length + (row.hasMore && items.length * 4 >= row.items.length ? 1 : 0),
              );
    _filtered[row.id] = (row, _tab, result);
    return result;
  }

  // ── Lo propio ──────────────────────────────────────────────────────────────

  void _loadExtras({bool force = false}) {
    if (!_wasOn || _disposed) return;
    final at = _extrasAt;
    if (!force && at != null && DateTime.now().difference(at) < _extrasAge) return;
    _extrasAt = DateTime.now();
    _get(_loadRecommended, (items) {
      _recommendedRow = items.isEmpty
          ? null
          : HomeRow(
              id: FluxerNewRow.recommendedId,
              title: FluxerStrings.forLanguage(currentAppLocalizations().localeName).newHomeRecommended,
              rowType: HomeRowType.pluginDynamic,
              items: items,
              totalCount: items.length,
              followsAllRows: true,
            );
    });
    _get(FluxerMenuLists.genres, (list) => genres = list);
    if (FluxerTopics.available) _get(FluxerTopics.load, (list) => topics = list ?? topics);
    _onRewards();
  }

  void _onRewards() {
    if (!_wasOn || _disposed || !FluxerGaming.enabled) return;
    _get(FluxerRewards.load, (data) {
      if (data == null) return;
      achievements = (owned: data.achievements.where((a) => a.owned).length, total: data.achievements.length);
    });
  }

  /// Lo que no se pueda leer se queda como estaba; se vuelve a pedir en un minuto.
  Future<void> _get<T>(Future<T> Function() load, void Function(T value) keep) async {
    try {
      final value = await load();
      if (_disposed) return;
      keep(value);
      _changed();
    } catch (_) {
      _extrasAt = DateTime.now().subtract(_extrasAge - const Duration(minutes: 1));
    }
  }

  static const _sources = 5;
  static const _perSource = 12;
  static const _most = 20;

  /// Parecidos a lo último que ha visto, uno de cada por turnos, sin lo ya visto.
  Future<List<AggregatedItem>> _loadRecommended() async {
    final client = GetIt.instance<MediaServerClient>();
    final watched = await client.itemsApi.getItems(
      includeItemTypes: const ['Movie', 'Episode'],
      filters: const ['IsPlayed'],
      sortBy: 'DatePlayed',
      sortOrder: 'Descending',
      recursive: true,
      limit: 40,
      enableTotalRecordCount: false,
    );
    final sources = <String>{
      for (final item in _items(watched)) ?(item['Type'] == 'Episode' ? item['SeriesId'] : item['Id'])?.toString(),
    }.take(_sources).toList();
    final similar = await Future.wait([
      for (final id in sources)
        client.itemsApi.getSimilarItems(id, limit: _perSource).then(_items).catchError((_) => const <Map>[]),
    ]);
    final ids = fluxerInterleave([
      for (final list in similar)
        [for (final item in list) if (item['Type'] == 'Movie' || item['Type'] == 'Series') item['Id'].toString()],
    ])..removeWhere(sources.contains);
    final serverId = GetIt.instance<MediaServerClientFactory>().serverIdOf(client);
    return [
      for (final raw in await FluxerHomeLayout.itemsInOrder(client, ids.take(_most * 2).toList()))
        if ((raw['UserData'] as Map?)?['Played'] != true)
          AggregatedItem(id: raw['Id'].toString(), serverId: serverId, rawData: raw),
    ].take(_most).toList();
  }

  static List<Map> _items(Map<String, dynamic> response) => ((response['Items'] as List?) ?? const []).whereType<Map>().toList();

  // ── Lo demás, de Inicio ────────────────────────────────────────────────────

  @override
  bool get isLoading => _base.isLoading;

  @override
  bool get hasDeferredSections => _base.hasDeferredSections;

  @override
  ImageApi imageApiForServer(String serverId) => _base.imageApiForServer(serverId);

  @override
  Future<void> refresh({bool preserveExisting = true, bool newMediaBar = false}) {
    _loadExtras(force: true);
    return _base.refresh(preserveExisting: preserveExisting, newMediaBar: newMediaBar);
  }

  @override
  Future<void> loadMoreForRow(int rowIndex) async {
    final shown = rows;
    if (rowIndex < 0 || rowIndex >= shown.length) return;
    final id = shown[rowIndex].id;
    final index = _base.rows.indexWhere((row) => row.id == id);
    if (index >= 0) await _base.loadMoreForRow(index);
  }

  @override
  void loadSectionsNear(Iterable<HomeRow> nearRows) => _base.loadSectionsNear(nearRows);
}

/// Uno de cada lista por turnos, sin repetir.
@visibleForTesting
List<String> fluxerInterleave(List<List<String>> lists) {
  final result = <String>{};
  for (var i = 0; lists.any((list) => i < list.length); i++) {
    for (final list in lists) {
      if (i < list.length) result.add(list[i]);
    }
  }
  return result.toList();
}
