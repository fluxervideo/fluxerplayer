// FluxerPlayer: «SagaList», la página de una saga: sus películas en orden en
// una lista numerada, con lo que lleva visto, y los datos de la elegida sobre
// su fondo. Lo que se ve, en fluxer_saga_list_view.dart.
//
// El cliente puede elegir que las sagas se abran como las demás fichas; si la
// fila «Sagas» tiene el estilo bloqueado en el Hub, manda lo del Hub.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../fluxer_strings.dart';
import '../home/fluxer_detail_style.dart';
import '../home/fluxer_home_layout.dart';
import '../hub/fluxer_hub_home.dart';
import '../hub/fluxer_trouble.dart';
import '../universes/fluxer_universe_music.dart';
import '../widgets/fluxer_browser_menu_off.dart';
import 'fluxer_saga_list_view.dart';
import 'fluxer_sagas.dart';

class FluxerSagaList extends StatefulWidget {
  const FluxerSagaList({super.key, required this.sagaId, required this.tmdbId, this.detailStyle, this.name, this.universe, this.music});

  final int sagaId;

  /// La película por la que se entra; vacío, se abre por [sagaId] (dentro de
  /// un universo).
  final String tmdbId;

  /// Cómo se llama en el universo desde el que se abre, y él.
  final String? name;
  final String? universe;

  /// Lo que suena hasta leer la saga, y si ella no tiene la suya.
  final String? music;

  /// El estilo de ficha con que se abren sus películas, si lo fija la fila.
  final DetailScreenStyle? detailStyle;

  static const route = '/fluxer/saga/:sagaId/:tmdbId';

  static const universeRoute = '/fluxer/universe-saga/:sagaId';

  static String universeLocation(int sagaId, {required String name, required String universe, String? music}) =>
      Uri(path: '/fluxer/universe-saga/$sagaId', queryParameters: {'name': name, 'universe': universe, 'music': ?music}).toString();

  static const styleName = 'sagalist';
  static const detailName = 'detail';

  static final stylePreference = Preference<String>(key: 'fluxer_saga_style', defaultValue: styleName);

  static String location(int sagaId, String tmdbId, {DetailScreenStyle? detailStyle}) =>
      FluxerDetailStyle.withStyle('/fluxer/saga/$sagaId/$tmdbId', detailStyle);

  /// La página de [item] si es una saga y se abren con SagaList; si no, null.
  static String? locationOf(AggregatedItem item, {DetailScreenStyle? detailStyle}) {
    final sagaId = item.rawData['FluxerSagaId'];
    final tmdbId = item.tmdbId ?? '';
    if (item.rawData['FluxerSaga'] != true || sagaId is! num || tmdbId.isEmpty || !enabled) return null;
    return location(sagaId.toInt(), tmdbId, detailStyle: detailStyle);
  }

  /// La fila «Sagas» del Hub con el estilo bloqueado, o null.
  static Map? get _lockedRow {
    for (final row in (FluxerHubHome.data?['rows'] as List?) ?? const []) {
      if (row is Map && row['kind'] == 'sagas' && (row['locks'] as Map?)?['style'] == true) return row;
    }
    return null;
  }

  static bool get fixedByHub => _lockedRow != null;

  static bool get enabled {
    final locked = _lockedRow;
    if (locked != null) return FluxerDetailStyle.parse(locked['detail_style'] as String?) == null;
    return GetIt.instance<UserPreferences>().get(stylePreference) != detailName;
  }

  @override
  State<FluxerSagaList> createState() => _FluxerSagaListState();
}

class _FluxerSagaListState extends State<FluxerSagaList> {
  bool _loading = true;
  FluxerSaga? _saga;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool fresh = false}) async {
    if (widget.tmdbId.isEmpty) {
      final saga = await FluxerSagas.loadById(widget.sagaId);
      if (!mounted) return;
      return setState(() {
        _loading = false;
        _saga = saga ?? _saga;
      });
    }
    final (loaded, poster) = await (
      FluxerSagas.loadByTmdb(widget.tmdbId, fresh: fresh),
      FluxerHomeLayout.sagaPoster(widget.sagaId),
    ).wait;
    if (!mounted) return;
    final saga = loaded == null ? null : FluxerSagas.focus(loaded, widget.sagaId);
    if (saga != null && saga.id == widget.sagaId) saga.posterUrl = poster;
    setState(() {
      _loading = false;
      if (saga != null) _saga = saga;
    });
  }

  void _back() => context.canPop() ? context.pop() : context.go(Destinations.home);

  Future<void> _push(String location) async {
    await context.push(location);
    // Al volver, lo que haya visto.
    if (mounted) await _load(fresh: true);
  }

  Future<void> _open(FluxerSagaPart part, {bool play = false}) async {
    final item = part.item;
    final saga = _saga;
    if (part.available && item != null) {
      return _push(FluxerDetailStyle.withStyle(
        Destinations.item(item.id, serverId: item.serverId, autoPlay: play),
        widget.detailStyle,
      ));
    }
    if (saga != null && await showFluxerSagaPartDialog(context, saga, part) && mounted) setState(() {});
  }

  /// Se ha abierto el menú de una: al volver de lo que lleve, lo que haya visto.
  bool _menuUsed = false;

  void _menu(FluxerSagaPart part) {
    _menuUsed = true;
    showContextMenu(context, part.item!, onChanged: () {
      if (mounted) _load(fresh: true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.isCurrentOf(context) ?? true) && _menuUsed && !_loading) {
      _menuUsed = false;
      _load(fresh: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saga = _saga;
    final s = FluxerStrings.of(context);
    return FluxerUniverseMusic(
      url: saga?.music ?? widget.music,
      child: Scaffold(
      backgroundColor: AppColorScheme.background,
      body: saga != null
          ? FluxerBrowserMenuOff(child: FluxerSagaListView(
              saga: saga,
              name: widget.name,
              universe: widget.universe,
              onBack: _back,
              onOpen: _open,
              onPlay: (part) => _open(part, play: part.available && !part.isSeries),
              onMenu: _menu,
            ))
          : Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : FluxerTroubleView(
                      other: s.sagaLoadFailed,
                      onRetry: () {
                        setState(() => _loading = true);
                        _load(fresh: true);
                      },
                      onLeave: _back,
                    ),
            ),
      ),
    );
  }
}
