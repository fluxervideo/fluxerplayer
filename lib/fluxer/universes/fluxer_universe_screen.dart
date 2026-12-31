// FluxerPlayer: la página de un universo: sus sagas
// (fluxer_universe_sagas_view.dart) o, con «Ver todo», en «Otros» y si no está
// repartido, sus títulos (fluxer_universe_view.dart).

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/detail/item_detail_screen.dart' show playDetailTracks;
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/poster_size_settings_dialog.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_trouble.dart';
import '../sagas/fluxer_saga_list.dart';
import '../sagas/fluxer_saga_watched.dart';
import '../widgets/fluxer_browser_menu_off.dart';

import 'fluxer_universe_art.dart';
import 'fluxer_universe_duels_view.dart';
import 'fluxer_universe_music.dart';
import 'fluxer_universe_sagas_view.dart';
import 'fluxer_universe_view.dart';
import 'fluxer_universes.dart';

/// Qué títulos se enseñan en vez de las sagas: todos, todos abriendo el
/// buscador, o los que no están en ninguna.
enum FluxerUniverseList {
  all,
  search,
  others;

  static FluxerUniverseList? parse(String? name) => values.asNameMap()[name];
}

class FluxerUniverseScreen extends StatefulWidget {
  const FluxerUniverseScreen({super.key, required this.id, this.list});

  final int id;
  final FluxerUniverseList? list;

  static const route = '/fluxer/universes/:universeId';

  static String location(int id, {FluxerUniverseList? list}) => '/fluxer/universes/$id${list == null ? '' : '?list=${list.name}'}';

  /// Tamaño de los carteles (rueda de ajustes de la pantalla).
  static const posterSize = EnumPreference(
    key: 'fluxer_universe_poster_size',
    defaultValue: PosterSize.large,
    values: PosterSize.gridValues,
  );

  @override
  State<FluxerUniverseScreen> createState() => _FluxerUniverseScreenState();
}

class _FluxerUniverseScreenState extends State<FluxerUniverseScreen> {
  final _prefs = GetIt.instance<UserPreferences>();

  bool _loading = true;
  (FluxerUniverse, FluxerUniverseTitles)? _loaded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    (FluxerUniverse, FluxerUniverseTitles)? loaded;
    try {
      loaded = await FluxerUniverses.load(widget.id);
    } catch (_) {
      // Sin conexión: se ofrece reintentar, o se queda lo que había.
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loaded = loaded ?? _loaded;
    });
  }

  void _back() => context.canPop() ? context.pop() : context.go(Destinations.home);

  Future<void> _open(AggregatedItem item) => _push(Destinations.item(item.id, serverId: item.serverId));

  Future<void> _push(String location) async {
    await context.push(location);
    // Al volver, lo que haya visto.
    if (mounted) await _load();
  }

  /// Se ha puesto una película: al volver, lo que haya visto.
  bool _played = false;

  void _play(AggregatedItem item) {
    _played = true;
    playDetailTracks(context, [item], 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.isCurrentOf(context) ?? true) && _played && !_loading) {
      _played = false;
      _load();
    }
  }

  /// Lo de siempre con una película o serie.
  void _menu(AggregatedItem item, VoidCallback changed) {
    _played = true; // desde el menú también se reproduce
    showContextMenu(context, item, onChanged: () {
      if (!mounted) return;
      changed();
      _load();
    });
  }

  Future<void> _openSaga(FluxerUniverse universe, FluxerUniverseTile tile) => _push(switch (tile.saga) {
        final saga? => FluxerSagaList.universeLocation(saga.id, name: saga.name, universe: universe.name, music: saga.music ?? universe.music),
        null => FluxerUniverseScreen.location(universe.id, list: FluxerUniverseList.others),
      });

  Future<void> _sagaMenu(FluxerUniverse universe, FluxerUniverseTile tile) async {
    final marked = await showFluxerSagaMenu(
      context,
      name: tile.saga?.name ?? FluxerStrings.of(context).universeOthers,
      onOpen: () => _openSaga(universe, tile),
      load: () async => tile.items,
    );
    if (marked && mounted) await _load();
  }

  Future<void> _showSettings() async {
    await showFocusRestoringDialog(
      context: context,
      builder: (_) => PosterSizeSettingsDialog(prefs: _prefs, posterSizePreference: FluxerUniverseScreen.posterSize),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final scale = _prefs.get(UserPreferences.desktopUiScale).scaleFactor;
    return FluxerUniverseMusic(
      url: _loaded?.$1.music,
      child: Scaffold(
      backgroundColor: AppColorScheme.background,
      body: FluxerBrowserMenuOff(child: switch (_loaded) {
        (final universe, final titles) when widget.list == null && titles.duels.isNotEmpty => FluxerUniverseDuelsView(
            universe: universe,
            titles: titles,
            posterOf: fluxerUniversePoster,
            backdropOf: fluxerUniverseBackdrop,
            scale: scale,
            onBack: _back,
            onHome: () => context.go(Destinations.home),
            onPlay: _play,
            onOpen: _open,
            onMenu: _menu,
          ),
        (final universe, final titles) when widget.list == null && titles.tiles(universe).isNotEmpty => FluxerUniverseSagasView(
            universe: universe,
            titles: titles,
            backdropOf: fluxerUniverseBackdrop,
            scale: scale,
            onBack: _back,
            onHome: () => context.go(Destinations.home),
            onAll: () => _push(FluxerUniverseScreen.location(universe.id, list: FluxerUniverseList.all)),
            onSearch: () => _push(FluxerUniverseScreen.location(universe.id, list: FluxerUniverseList.search)),
            onOpen: (tile) => _openSaga(universe, tile),
            onMenu: (tile) => _sagaMenu(universe, tile),
          ),
        (final universe, final titles) => FluxerUniverseView(
            universe: universe,
            titles: widget.list == FluxerUniverseList.others ? FluxerUniverseTitles(titles.others(universe)) : titles,
            title: widget.list == FluxerUniverseList.others ? '${universe.name}: ${s.universeOthers.toLowerCase()}' : null,
            searching: widget.list == FluxerUniverseList.search,
            imageOf: fluxerUniversePoster,
            scale: scale,
            posterWidth: scale * _prefs.resolveScreenPosterSize(FluxerUniverseScreen.posterSize).portraitHeight * 2 / 3,
            expansion: _prefs.get(UserPreferences.cardFocusExpansion),
            watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
            onBack: _back,
            onSettings: _showSettings,
            onOpen: _open,
            onMenu: _menu,
          ),
        null => Center(
            child: _loading
                ? const CircularProgressIndicator()
                : FluxerTroubleView(
                    other: s.universeLoadFailed,
                    onRetry: () {
                      setState(() => _loading = true);
                      _load();
                    },
                    onLeave: _back,
                  ),
          ),
      }),
      ),
    );
  }
}
