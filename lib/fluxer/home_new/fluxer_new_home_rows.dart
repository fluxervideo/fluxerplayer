// FluxerPlayer: lo que enseña el inicio nuevo: las filas de Inicio, por
// apartados, y lo suyo (recomendados, géneros, temáticas, logros y quiz).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/models/home_row.dart';
import '../../data/repositories/user_views_repository.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../l10n/current_app_localizations.dart';
import '../../ui/screens/home/home_row_source.dart';
import '../../util/live_tv_library.dart';
import '../ads/fluxer_ad.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../gaming/fluxer_menu_lists.dart';
import '../gaming/fluxer_rewards.dart';
import '../gaming/quiz/fluxer_quiz.dart';
import '../home/fluxer_home_layout.dart';
import '../topics/fluxer_topics.dart';

/// Lo que se ve: todo, o solo un tipo.
enum FluxerHomeTab { all, movies, series }

/// Cómo se dibuja un apartado.
enum FluxerSectionKind {
  /// Tarjetas apaisadas: lo que se está viendo y lo recomendado.
  wide,

  /// Las tres grandes: Sorpréndeme, Mis logros y Fluxer Quiz.
  cards,

  /// Los botones de colores.
  tiles,

  /// Carátulas.
  row,
  ad,
  parties,
  genres,
  topics,
}

class FluxerHomeSection {
  const FluxerHomeSection(this.kind, this.id, [this.rows = const []]);

  final FluxerSectionKind kind;
  final String id;

  /// Su fila; en [FluxerSectionKind.wide] pueden ser dos, una junto a la otra.
  final List<HomeRow> rows;

  @override
  bool operator ==(Object other) =>
      other is FluxerHomeSection && other.kind == kind && other.id == id && listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hash(kind, id, Object.hashAll(rows));
}

class FluxerNewHomeModel extends ChangeNotifier {
  FluxerNewHomeModel(this.source) {
    source.addListener(_onSource);
    FluxerRewards.changed.addListener(_onRewards);
    FluxerQuiz.available.addListener(_onQuiz);
    _onSource();
  }

  static const recommendedId = 'fluxer-new:recommended';

  final HomeRowSource source;
  bool _disposed = false;

  FluxerHomeTab _tab = FluxerHomeTab.all;
  FluxerHomeTab get tab => _tab;
  set tab(FluxerHomeTab value) {
    if (_tab == value) return;
    _tab = value;
    _changed();
  }

  HomeRow? _recommended;
  @visibleForTesting
  set recommended(HomeRow? row) {
    _recommended = row;
    _changed();
  }

  List<FluxerMenuEntry> genres = const [];
  List<FluxerTopic> topics = const [];
  bool hasLiveTv = false;

  /// Logros conseguidos y cuántos hay; null si no se sabe.
  ({int owned, int total})? achievements;

  /// Los puntos del reto de hoy, si ya lo ha jugado.
  int? dailyScore;

  DateTime? _extrasAt;
  static const _extrasAge = Duration(minutes: 15);

  @override
  void dispose() {
    _disposed = true;
    source.removeListener(_onSource);
    FluxerRewards.changed.removeListener(_onRewards);
    FluxerQuiz.available.removeListener(_onQuiz);
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _onSource() {
    // Lo suyo se pide cuando ya hay algo que ver.
    if (source.rows.any((row) => !row.isLoading)) _loadExtras();
    _changed();
  }

  Future<void> refresh() {
    _loadExtras(force: true);
    return source.refresh(newMediaBar: true);
  }

  // ── Los apartados ──────────────────────────────────────────────────────────

  /// Las filtradas, para que cada una siga siendo la misma mientras no cambie la suya.
  final _filtered = <String, (HomeRow, FluxerHomeTab, HomeRow?)>{};

  static bool _isWide(HomeRow row) => row.rowType == HomeRowType.resume || row.rowType == HomeRowType.nextUp;

  /// Con pocos a medias y sitio de sobra ([sideBySide]), lo recomendado va en
  /// la misma línea.
  List<FluxerHomeSection> sections({required bool sideBySide}) {
    final all = _tab == FluxerHomeTab.all;
    final base = [for (final row in source.rows) if (row.rowType != HomeRowType.liveTv && (row.isLoading || row.items.isNotEmpty)) ?(all ? row : _only(row))];
    final recommended = switch (_recommended) {
      null => null,
      final row => all ? row : _only(row),
    };
    final lead = <FluxerHomeSection>[];
    final rest = <FluxerHomeSection>[];
    // Los anuncios que van los primeros en el Hub siguen los primeros.
    var leading = true;
    for (final row in base) {
      if (_isWide(row)) {
        lead.add(FluxerHomeSection(FluxerSectionKind.wide, row.id, [row]));
        leading = false;
      } else if (row.rowType == HomeRowType.watchParties) {
        lead.insert(0, FluxerHomeSection(FluxerSectionKind.parties, row.id, [row]));
      } else if (FluxerAd.ofRow(row) != null) {
        (leading ? lead : rest).add(FluxerHomeSection(FluxerSectionKind.ad, row.id, [row]));
      } else {
        rest.add(FluxerHomeSection(FluxerSectionKind.row, row.id, [row]));
        leading = false;
      }
    }
    if (recommended != null) {
      final last = lead.lastOrNull;
      if (sideBySide && last != null && last.kind == FluxerSectionKind.wide && !last.rows.first.isLoading && last.rows.first.items.length <= 2) {
        lead.last = FluxerHomeSection(FluxerSectionKind.wide, last.id, [last.rows.first, recommended]);
      } else {
        lead.add(FluxerHomeSection(FluxerSectionKind.wide, recommendedId, [recommended]));
      }
    }
    return [
      ...lead,
      if (all && hasCards) const FluxerHomeSection(FluxerSectionKind.cards, 'cards'),
      if (all) const FluxerHomeSection(FluxerSectionKind.tiles, 'tiles'),
      if (genres.isNotEmpty) const FluxerHomeSection(FluxerSectionKind.genres, 'genres'),
      if (all && topics.isNotEmpty) const FluxerHomeSection(FluxerSectionKind.topics, 'topics'),
      // Las filas del Hub, al final.
      ...rest,
    ];
  }

  /// Sin logros ni quiz, «Sorpréndeme» va con los demás botones.
  static bool get hasCards => FluxerGaming.enabled || FluxerQuiz.offered;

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

  Future<void> loadMore(HomeRow row) async {
    if (!row.hasMore) return;
    final index = source.rows.indexWhere((r) => r.id == row.id);
    if (index >= 0) await source.loadMoreForRow(index);
  }

  /// [row] está a punto de verse: si el Hub la dejó para después, se pide.
  void near(HomeRow row) {
    if (!source.hasDeferredSections) return;
    final own = source.rows.where((r) => r.id == row.id);
    if (own.isNotEmpty) source.loadSectionsNear(own);
  }

  // ── Lo propio ──────────────────────────────────────────────────────────────

  void _loadExtras({bool force = false}) {
    if (_disposed) return;
    final at = _extrasAt;
    if (!force && at != null && DateTime.now().difference(at) < _extrasAge) return;
    _extrasAt = DateTime.now();
    _get(_loadRecommended, (items) {
      _recommended = items.isEmpty
          ? null
          : HomeRow(
              id: recommendedId,
              title: FluxerStrings.forLanguage(currentAppLocalizations().localeName).newHomeRecommended,
              rowType: HomeRowType.pluginDynamic,
              items: items,
              totalCount: items.length,
              followsAllRows: true,
            );
    });
    _get(FluxerMenuLists.genres, (list) => genres = list);
    if (FluxerTopics.available) _get(FluxerTopics.load, (list) => topics = list ?? topics);
    _get(_loadLiveTv, (value) => hasLiveTv = value);
    _onRewards();
    _loadQuiz();
  }

  Future<bool> _loadLiveTv() async =>
      GetIt.instance.isRegistered<UserViewsRepository>() &&
      (await GetIt.instance<UserViewsRepository>().getUserViews()).any(isLiveTvLibrary);

  DateTime? _quizAt;

  /// También al volver a Inicio, por si se viene de jugar.
  void _loadQuiz() {
    final at = _quizAt;
    if (_disposed || !FluxerQuiz.offered || (at != null && DateTime.now().difference(at) < const Duration(seconds: 20))) return;
    _quizAt = DateTime.now();
    _get(FluxerQuiz.home, (home) => dailyScore = home.dailyStatus == QuizDailyStatus.done ? home.dailyGame?.score : null, extra: false);
  }

  /// De vuelta en Inicio.
  void onReturn() => _loadQuiz();

  void _onQuiz() {
    _loadQuiz();
    _changed();
  }

  void _onRewards() {
    if (_disposed || !FluxerGaming.enabled) return;
    _get(FluxerRewards.load, (data) {
      if (data == null) return;
      achievements = (owned: data.achievements.where((a) => a.owned).length, total: data.achievements.length);
    });
  }

  /// Lo que no se pueda leer se queda como estaba; se vuelve a pedir en un minuto.
  Future<void> _get<T>(Future<T> Function() load, void Function(T value) keep, {bool extra = true}) async {
    try {
      final value = await load();
      if (_disposed) return;
      keep(value);
      _changed();
    } catch (_) {
      if (extra) _extrasAt = DateTime.now().subtract(_extrasAge - const Duration(minutes: 1));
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
