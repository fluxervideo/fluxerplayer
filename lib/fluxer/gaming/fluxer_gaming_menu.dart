// FluxerPlayer: la barra lateral del modo Gaming. «Bibliotecas», «Mis logros» y
// «Mi cuenta» se deslizan a su propio menú. Cerrada, la barra enseña los iconos del menú
// en el que se está; en el móvil, al cerrarla se vuelve al principal, salvo si se cerró
// por abrir algo del submenú.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_library.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/marquee_text.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/focus/input_mode_tracker.dart';
import '../../util/game_library.dart';
import '../../util/platform_detection.dart';
import '../fluxer_build_info.dart';
import '../fluxer_strings.dart';
import '../group/fluxer_group.dart';
import '../group/fluxer_group_screen.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';
import '../platforms/fluxer_platforms_screen.dart';
import '../topics/fluxer_topics.dart';
import '../topics/fluxer_topics_screen.dart';
import '../universes/fluxer_universes.dart';
import '../universes/fluxer_universes_screen.dart';
import '../widgets/fluxer_version_label.dart';
import 'fluxer_avatars_screen.dart';
import '../libraries/fluxer_libraries_screen.dart';
import '../sagas/fluxer_sagas_screen.dart';
import 'fluxer_collection_screen.dart';
import 'fluxer_menu_lists.dart';
import 'fluxer_rewards_screen.dart';
import 'fluxer_rewards_summary_screen.dart';
import 'quiz/fluxer_quiz.dart';
import 'quiz/fluxer_quiz_screen.dart';

enum _Page { main, platforms, libraries, sagas, universes, genres, achievements, account }

/// Los submenús que son listas de contenido: al cerrar lo abierto se vuelve a él, no a la barra.
const _contentLists = {_Page.platforms, _Page.libraries, _Page.sagas, _Page.universes, _Page.genres};

const _gold = Color(0xFFFFC83C);
const _purple = Color(0xFFB777FF);

/// En qué submenú está la barra, y si hay que volver a él al cerrar lo que se abrió.
class FluxerMenuPlace {
  FluxerMenuPlace();

  static final _web = FluxerMenuPlace();
  static FluxerMenuPlace? _last;

  /// Al volver, el foco es del menú y no de las filas de Inicio.
  static bool get returning => _last?._returns ?? false;

  /// En la web, Inicio se hace de nuevo al volver: ahí se comparte.
  static FluxerMenuPlace create() {
    if (!PlatformDetection.isWeb) return FluxerMenuPlace();
    if (_web._owner != FluxerHubClient.activeOwner) _web._reset();
    return _web;
  }

  _Page _page = _Page.main;

  /// La opción que se abrió desde el submenú.
  String? _row;

  /// Se cerró por abrir algo: la próxima vez sale el submenú.
  bool _kept = false;
  bool _returns = false;
  String? _owner;
  _FluxerGamingMenuState? _menu;

  bool get inSubmenu => _menu?._shown != null && _menu!._shown != _Page.main;

  /// Al cerrar lo abierto, la barra tiene que volver a salir.
  bool get returns => _returns;

  /// Lo mismo, y deja de estar pendiente. Con otro usuario no se vuelve.
  bool takeReturn() {
    if (!_returns) return false;
    _returns = false;
    if (_owner == FluxerHubClient.activeOwner) return true;
    _reset();
    return false;
  }

  void back() => _menu?._go(_Page.main);

  /// Si la barra seguía abierta; si no, lo hace ella al abrirse.
  void restore() {
    if (_menu case final menu? when menu.widget.showLabels) menu._restore();
  }

  void _leave(String row) {
    _row = row;
    _kept = true;
    // De una biblioteca, una saga o un género se vuelve al contenido.
    _returns = !_contentLists.contains(_page);
    _owner = FluxerHubClient.activeOwner;
    _last = this;
  }

  void _reset() {
    _page = _Page.main;
    _row = null;
    _kept = false;
    _returns = false;
  }
}

/// El icono de cada submenú: en el menú y, con la barra cerrada, arriba de él.
/// «Bibliotecas» lleva el suyo ([_clapperboard]).
const _pageIcons = {
  _Page.platforms: Icons.layers_outlined,
  _Page.sagas: Icons.movie_filter_outlined,
  _Page.universes: Icons.public_rounded,
  _Page.genres: Icons.theater_comedy_outlined,
  _Page.achievements: Icons.emoji_events_outlined,
  _Page.account: Icons.person_outline_rounded,
};

Widget _clapperboard(double size, Color color) =>
    Image.asset('assets/icons/clapperboard.png', width: size, height: size, color: color, fit: BoxFit.contain);

bool get _desktop => !PlatformDetection.isTV && !PlatformDetection.useMobileUi;

class FluxerGamingMenu extends StatefulWidget {
  const FluxerGamingMenu({
    super.key,
    required this.place,
    required this.showLabels,
    required this.homeFocus,
    required this.settingsFocus,
    this.settingsOpen = false,
    required this.isActive,
    required this.onHome,
    required this.onOpen,
    required this.onLibrary,
    required this.onSettings,
    required this.onSubscription,
    required this.onProfiles,
    required this.onSpeedTest,
    this.onPerformanceTest,
    this.libraries = const [],
    this.onSurprise,
    this.genres = true,
    this.favorites = true,
    this.moreContent = const [],
    this.moreAccount = const [],
  });

  /// Para las pruebas: las carátulas sin red.
  @visibleForTesting
  static ImageProvider Function(String url)? debugThumb;

  /// El color de los iconos, el mismo para todos salvo logros y quiz.
  static Color get iconColor => Color.lerp(Colors.white, AppColorScheme.accent, 0.3)!;

  /// Con la barra cerrada, los iconos normales: blancos, y más claro el de la pantalla abierta.
  static Color closedColor(bool active) => Colors.white.withValues(alpha: active ? 1 : 0.7);

  final FluxerMenuPlace place;

  /// Con la barra cerrada solo salen los iconos, en el mismo sitio.
  final bool showLabels;

  /// El primero de cada menú: «Inicio», o la flecha para volver.
  final FocusNode homeFocus;
  final FocusNode settingsFocus;

  /// Con su menú abierto al lado, «Ajustes» se queda marcado.
  final bool settingsOpen;
  final bool Function(String route) isActive;
  final VoidCallback onHome;
  final ValueChanged<String> onOpen;
  final ValueChanged<AggregatedLibrary> onLibrary;
  final VoidCallback onSettings;
  final VoidCallback onSubscription;
  final VoidCallback onProfiles;
  final VoidCallback onSpeedTest;

  /// Null: no se ofrece.
  final VoidCallback? onPerformanceTest;

  /// Sin ninguna, no sale «Bibliotecas».
  final List<AggregatedLibrary> libraries;

  /// Null: no sale «Sorpréndeme».
  final VoidCallback? onSurprise;

  final bool genres;
  final bool favorites;

  /// Lo demás que tenga encendido (TV en directo, calendario…).
  final List<Widget> moreContent;
  final List<Widget> moreAccount;

  @override
  State<FluxerGamingMenu> createState() => _FluxerGamingMenuState();
}

class _FluxerGamingMenuState extends State<FluxerGamingMenu> {
  FluxerMenuPlace get _place => widget.place;

  /// El mismo con la barra abierta y cerrada.
  _Page get _shown => _place._page == _Page.libraries && widget.libraries.isEmpty ? _Page.main : _place._page;

  /// Aún no se ha movido nada: sin deslizar al abrir la barra.
  bool _moved = false;

  final _search = FocusNode(debugLabel: 'FluxerMenuSearch');
  final _favorites = FocusNode(debugLabel: 'FluxerMenuFavorites');
  final _platforms = FocusNode(debugLabel: 'FluxerMenuPlatforms');
  final _libraries = FocusNode(debugLabel: 'FluxerMenuLibraries');
  final _sagas = FocusNode(debugLabel: 'FluxerMenuSagas');
  final _universes = FocusNode(debugLabel: 'FluxerMenuUniverses');
  final _genres = FocusNode(debugLabel: 'FluxerMenuGenres');
  final _achievements = FocusNode(debugLabel: 'FluxerMenuAchievements');
  final _account = FocusNode(debugLabel: 'FluxerMenuAccount');

  /// El primero de un submenú, y los dos de debajo de «Mis logros».
  final _first = FocusNode(debugLabel: 'FluxerMenuFirst');
  final _summary = FocusNode(debugLabel: 'FluxerMenuSummary');
  final _rewards = FocusNode(debugLabel: 'FluxerMenuRewards');

  /// Los de las opciones de los submenús, para volver a la que se abrió.
  final _rowNodes = <String, FocusNode>{};
  final _ownNodes = <String, FocusNode>{};

  FocusNode _nodeFor(String id, FocusNode? node) =>
      _rowNodes[id] = node ?? _ownNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'FluxerMenuRow $id'));

  @override
  void initState() {
    super.initState();
    _place._menu = this;
  }

  bool get _hasFocus =>
      FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<_FluxerGamingMenuState>() == this;

  @override
  void didUpdateWidget(FluxerGamingMenu old) {
    super.didUpdateWidget(old);
    if (old.showLabels && !widget.showLabels) {
      // En el móvil la barra cerrada no se ve: al abrirla se empieza por el principal.
      if (!_place._kept && PlatformDetection.useMobileUi) _place._reset();
      _moved = false;
    } else if (!old.showLabels && widget.showLabels && _shown != _Page.main) {
      _restore();
    }
  }

  /// De vuelta en el submenú, con el foco en la opción que se abrió.
  void _restore() {
    _place._kept = false;
    // Como en [_go]: sin foco, la barra se cerraría.
    if (!_hasFocus) return;
    widget.homeFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _shown == _Page.main) return;
      final node = _rowNodes[_place._row];
      if (node?.context != null) node!.requestFocus();
    });
  }

  /// Abre algo; desde un submenú, apuntando a cuál se vuelve.
  void _open(String id, VoidCallback action) {
    if (_shown != _Page.main) _place._leave(id);
    action();
  }

  @override
  void dispose() {
    if (_place._menu == this) _place._menu = null;
    if (FluxerMenuPlace._last == _place) FluxerMenuPlace._last = null;
    for (final node in [_search, _favorites, _platforms, _libraries, _sagas, _universes, _genres, _achievements, _account, _first, _summary, _rewards, ..._ownNodes.values]) {
      node.dispose();
    }
    super.dispose();
  }

  void _go(_Page page) {
    final from = _shown;
    final focused = _hasFocus;
    // Mientras cambia, en el que está en los dos: si se quedara sin foco, la barra se cerraría.
    if (focused) widget.homeFocus.requestFocus();
    setState(() {
      for (final list in [_sagaList, _universeList, _genreList, _platformList]) {
        list.failed = false;
      }
      _place._reset();
      _place._page = page;
      _place._owner = FluxerHubClient.activeOwner;
      _moved = true;
    });
    if (!focused) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _shown != page) return;
      final node = page != _Page.main
          ? _first
          : switch (from) {
              _Page.platforms => _platforms,
              _Page.libraries => _libraries,
              _Page.sagas => _sagas,
              _Page.universes => _universes,
              _Page.genres => _genres,
              _Page.achievements => _achievements,
              _ => _account,
            };
      if (node.context != null) node.requestFocus();
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (!widget.showLabels || _shown == _Page.main || !event.isActionable) return KeyEventResult.ignored;
    if (!event.logicalKey.isBackKey && !event.logicalKey.isLeftKey) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _go(_Page.main);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final items = switch (_shown) {
      _Page.main => _main(s),
      _Page.platforms => _platformsPage(s),
      _Page.libraries => _librariesPage(s),
      _Page.sagas => _sagasPage(s),
      _Page.universes => _universesPage(s),
      _Page.genres => _genresPage(s),
      _Page.achievements => _achievementsPage(s),
      _Page.account => _accountPage(s),
    };
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: ClipRect(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(_shown),
          tween: Tween(begin: _moved ? (_shown == _Page.main ? -1 : 1) : 0, end: 0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          builder: (_, dx, child) => FractionalTranslation(translation: Offset(dx, 0), child: child),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items),
        ),
      ),
    );
  }

  Widget _row(
    String id,
    IconData? icon,
    String label,
    VoidCallback onPressed, {
    Color? color,
    Widget Function(double size, Color color)? iconBuilder,
    FocusNode? focusNode,
    bool submenu = false,
    bool active = false,
    String? route,
    VoidCallback? onUp,
    Widget? trailing,
  }) => _MenuRow(
    key: ValueKey('fluxer-menu-$id'),
    icon: icon,
    iconBuilder: iconBuilder,
    iconColor: color,
    label: label,
    showLabel: widget.showLabels,
    focusNode: _shown == _Page.main ? focusNode : _nodeFor(id, focusNode),
    active: active || (route != null && widget.isActive(route)),
    onPressed: () => _open(id, onPressed),
    onUp: onUp,
    trailing: trailing ?? (submenu ? Icon(Icons.chevron_right_rounded, size: 22, color: FluxerGamingMenu.iconColor) : null),
  );

  Widget _link(String id, IconData icon, String label, String route, {Color? color, FocusNode? focusNode, VoidCallback? onUp, Widget? trailing}) =>
      _row(id, icon, label, () => widget.onOpen(route), route: route, color: color, focusNode: focusNode, onUp: onUp, trailing: trailing);

  List<Widget> _main(FluxerStrings s) {
    final l10n = AppLocalizations.of(context);
    final labels = widget.showLabels;
    return [
      _MenuButton(
        key: const ValueKey('sidebar-home'),
        icon: Icons.home_outlined,
        label: l10n.home,
        showLabel: labels,
        primary: true,
        active: widget.isActive(Destinations.home),
        focusNode: widget.homeFocus,
        onPressed: widget.onHome,
        onDown: _search.requestFocus,
      ),
      Row(
        children: [
          Expanded(
            child: _MenuButton(
              key: const ValueKey('sidebar-search'),
              icon: Icons.search_rounded,
              label: l10n.search,
              showLabel: labels,
              active: widget.isActive(Destinations.search),
              focusNode: _search,
              onPressed: () => widget.onOpen(Destinations.search),
              onUp: widget.homeFocus.requestFocus,
              onRight: labels && widget.favorites ? _favorites.requestFocus : null,
              endMargin: labels && widget.favorites ? 4 : null,
            ),
          ),
          if (labels && widget.favorites)
            Expanded(
              child: _MenuButton(
                key: const ValueKey('sidebar-favorites'),
                icon: Icons.favorite_border_rounded,
                label: l10n.favorites,
                showLabel: labels,
                active: widget.isActive(Destinations.allFavorites),
                focusNode: _favorites,
                onPressed: () => widget.onOpen(Destinations.allFavorites),
                onUp: widget.homeFocus.requestFocus,
                onLeft: _search.requestFocus,
                startMargin: 4,
              ),
            ),
        ],
      ),
      _Section(s.menuContent, showLabel: labels),
      if (FluxerServers.activeIsFluxer)
        _row('platforms', _pageIcons[_Page.platforms], s.platforms, () => _go(_Page.platforms), focusNode: _platforms, submenu: true),
      if (FluxerServers.activeIsFluxer)
        _row('sagas', _pageIcons[_Page.sagas], s.sagasRow, () => _go(_Page.sagas), focusNode: _sagas, submenu: true),
      if (FluxerUniverses.available)
        _row('universes', _pageIcons[_Page.universes], s.universes, () => _go(_Page.universes), focusNode: _universes, submenu: true),
      if (widget.libraries.isNotEmpty)
        _row(
          'libraries',
          null,
          l10n.libraries,
          () => _go(_Page.libraries),
          iconBuilder: _clapperboard,
          focusNode: _libraries,
          submenu: true,
        ),
      if (widget.genres)
        _row('genres', _pageIcons[_Page.genres], l10n.genres, () => _go(_Page.genres), focusNode: _genres, submenu: true),
      if (FluxerTopics.available) _link('topics', Icons.grid_view_outlined, s.menuTopics, FluxerTopicsScreen.route),
      if (widget.onSurprise case final surprise?) _row('surprise', Symbols.deployed_code_rounded, l10n.shufflePickSurprise, surprise),
      ...widget.moreContent,
      _Section(s.menuGames, showLabel: labels),
      _row(
        'achievements',
        _pageIcons[_Page.achievements],
        s.myAchievements,
        () => _go(_Page.achievements),
        color: _gold,
        focusNode: _achievements,
        submenu: true,
      ),
      if (FluxerQuiz.offered)
        _link('quiz', Icons.sports_esports_outlined, s.quiz, FluxerQuizScreen.route, color: _purple, trailing: const _QuizTail()),
      if (FluxerGroup.offered) _link('group', Icons.groups_outlined, s.group, FluxerGroupScreen.route),
      _Section(null, showLabel: labels),
      _row('account', _pageIcons[_Page.account], s.myAccount, () => _go(_Page.account), focusNode: _account, submenu: true),
      ...widget.moreAccount,
      _Section(null, showLabel: labels),
      _row('settings', Icons.settings_outlined, l10n.settings, widget.onSettings, focusNode: widget.settingsFocus, active: widget.settingsOpen, trailing: const _Version()),
    ];
  }

  Widget _back(String title) => _BackRow(
    title: title,
    icon: _pageIcons[_shown],
    showLabel: widget.showLabels,
    focusNode: widget.homeFocus,
    onPressed: () => _go(_Page.main),
    onDown: _first.requestFocus,
  );

  List<Widget> _librariesPage(FluxerStrings s) => [
    _back(AppLocalizations.of(context).libraries),
    ..._seeAll(s.allLibrariesButton, FluxerLibrariesScreen.route),
    for (final (i, lib) in widget.libraries.indexed)
      _MenuRow(
        // Dos servidores pueden repetir el id.
        key: ObjectKey(lib),
        icon: libraryIcon(lib),
        image: FluxerMenuLists.libraryImage(lib),
        label: lib.name,
        showLabel: widget.showLabels,
        scrolls: true,
        focusNode: _nodeFor('library-$i', null),
        onPressed: () => _open('library-$i', () => widget.onLibrary(lib)),
      ),
  ];

  late final _sagaList = _MenuList(FluxerMenuLists.cachedSagas, FluxerMenuLists.sagas);
  late final _universeList = _MenuList(FluxerMenuLists.cachedUniverses, FluxerMenuLists.universes);
  late final _genreList = _MenuList(FluxerMenuLists.cachedGenres, FluxerMenuLists.genres);
  late final _platformList = _MenuList(FluxerMenuLists.cachedPlatforms, FluxerMenuLists.platforms);

  /// El botón de arriba de un submenú («Ver todas…»), que abre la pantalla entera.
  List<Widget> _seeAll(String label, String route) => [
    _MenuRow(
      key: ValueKey('fluxer-menu-all-$route'),
      icon: Icons.grid_view_rounded,
      label: label,
      showLabel: widget.showLabels,
      scrolls: true,
      focusNode: _nodeFor('all-$route', _first),
      onUp: widget.homeFocus.requestFocus,
      onPressed: () => _open('all-$route', () => widget.onOpen(route)),
    ),
    _Section(null, showLabel: widget.showLabels),
  ];

  /// Las opciones de una lista, o el aviso de que carga, está vacía o ha fallado.
  List<Widget> _entries(String prefix, _MenuList source, {required String empty, required FluxerStrings s, bool wide = false}) {
    source.load(this);
    final list = source.items;
    if (list == null || list.isEmpty) {
      if (!widget.showLabels) return const [];
      return [_Note(list == null ? (source.failed ? s.menuListFailed : s.menuLoading) : empty)];
    }
    return [
      for (final entry in list)
        _MenuRow(
          key: ValueKey('fluxer-menu-$prefix-${entry.key}'),
          image: entry.image,
          // Sin imagen, abierta solo lleva el nombre; cerrada no puede quedarse vacía.
          icon: widget.showLabels ? null : _pageIcons[_shown],
          wide: wide,
          label: entry.name,
          showLabel: widget.showLabels,
          scrolls: true,
          focusNode: _nodeFor('$prefix-${entry.key}', null),
          onPressed: () => _open('$prefix-${entry.key}', () => widget.onOpen(entry.route())),
        ),
    ];
  }

  List<Widget> _sagasPage(FluxerStrings s) => [
    _back(s.sagasRow),
    ..._seeAll(s.allSagasButton, FluxerSagasScreen.route),
    ..._entries('saga', _sagaList, empty: s.noSagas, s: s),
  ];

  List<Widget> _universesPage(FluxerStrings s) => [
    _back(s.universes),
    ..._seeAll(s.allUniversesButton, FluxerUniversesScreen.route),
    ..._entries('universe', _universeList, empty: s.noUniverses, s: s, wide: true),
  ];

  List<Widget> _genresPage(FluxerStrings s) => [
    _back(AppLocalizations.of(context).genres),
    ..._seeAll(s.allGenresButton, Destinations.allGenres),
    ..._entries('genre', _genreList, empty: s.noGenres, s: s),
  ];

  List<Widget> _platformsPage(FluxerStrings s) => [
    _back(s.platforms),
    ..._seeAll(s.allPlatformsButton, FluxerPlatformsScreen.route),
    ..._entries('platform', _platformList, empty: s.noPlatforms, s: s),
  ];

  List<Widget> _achievementsPage(FluxerStrings s) => [
    _back(s.achievements),
    // Cerrada no caben la imagen ni las dos casillas: sus iconos, uno debajo de otro.
    if (!widget.showLabels) ...[
      _row('rewards', Icons.military_tech_outlined, s.myAchievements, () => widget.onOpen(FluxerRewardsScreen.route), focusNode: _first),
      _row('summary', Icons.donut_large_rounded, s.rewardsSummary, () => widget.onOpen(FluxerRewardsSummaryScreen.route), focusNode: _summary),
      _row('collection', Icons.redeem_rounded, s.rewardsMenu, () => widget.onOpen(FluxerCollectionScreen.route), focusNode: _rewards),
    ] else ...[
      _AchievementsCard(
        label: s.myAchievements,
        focusNode: _nodeFor('rewards', _first),
        onPressed: () => _open('rewards', () => widget.onOpen(FluxerRewardsScreen.route)),
        onUp: widget.homeFocus.requestFocus,
        onDown: _summary.requestFocus,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: _Tile(
                icon: Icons.donut_large_rounded,
                color: AppColorScheme.accent,
                label: s.rewardsSummary,
                focusNode: _nodeFor('summary', _summary),
                onPressed: () => _open('summary', () => widget.onOpen(FluxerRewardsSummaryScreen.route)),
                onUp: _first.requestFocus,
                onRight: _rewards.requestFocus,
              ),
            ),
            Expanded(
              child: _Tile(
                icon: Icons.redeem_rounded,
                color: _purple,
                label: s.rewardsMenu,
                focusNode: _nodeFor('collection', _rewards),
                onPressed: () => _open('collection', () => widget.onOpen(FluxerCollectionScreen.route)),
                onUp: _first.requestFocus,
                onLeft: _summary.requestFocus,
              ),
            ),
          ],
        ),
      ),
    ],
    _Section(null, showLabel: widget.showLabels),
    _row(
      'my-avatars',
      Icons.face_rounded,
      s.myAvatars,
      () => widget.onOpen(FluxerAvatarsScreen.route),
      onUp: _summary.requestFocus,
      submenu: true,
    ),
    if (FluxerQuiz.offered)
      _row('ranking', Icons.leaderboard_outlined, s.quizRanking, () => widget.onOpen(FluxerQuizRankingScreen.route), submenu: true),
  ];

  List<Widget> _accountPage(FluxerStrings s) => [
    _back(s.myAccount),
    _row('subscription', Icons.card_membership_rounded, s.mySubscription, widget.onSubscription, focusNode: _first, onUp: widget.homeFocus.requestFocus),
    _row('profiles', Icons.switch_account_outlined, s.switchProfile, widget.onProfiles),
    _link('avatars', Icons.face_rounded, s.myAvatars, FluxerAvatarsScreen.route),
    _row('speed', Icons.speed_rounded, s.speedTest, widget.onSpeedTest),
    if (widget.onPerformanceTest case final open?) _row('performance', Icons.bolt_rounded, s.performanceTest, open),
  ];
}

/// Lo que se puede pulsar o enfocar. Las flechas sin destino siguen su camino.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.label,
    required this.builder,
    required this.onPressed,
    this.focusNode,
    this.onUp,
    this.onDown,
    this.onLeft,
    this.onRight,
  });

  final String label;

  /// [focused], con el mando o el teclado; [lit], también con el ratón encima.
  final Widget Function(BuildContext context, bool focused, bool lit) builder;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  // Puede hacerse de nuevo con el foco ya puesto (al volver de Ajustes).
  late bool _focused = widget.focusNode?.hasFocus ?? false;
  bool _hovered = false;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (isActivateKey(event)) {
      widget.onPressed();
      return KeyEventResult.handled;
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final move = key.isUpKey
        ? widget.onUp
        : key.isDownKey
        ? widget.onDown
        : key.isLeftKey
        ? widget.onLeft
        : key.isRightKey
        ? widget.onRight
        : null;
    if (move == null) return KeyEventResult.ignored;
    move();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final focused = InputModeTracker.showFocusVisuals(context, _focused);
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: Focus(
        focusNode: widget.focusNode,
        onKeyEvent: _onKey,
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (f) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: widget.builder(context, focused, focused || (_desktop && _hovered)),
          ),
        ),
      ),
    );
  }
}

double get _iconSize => _desktop ? 26 : 24;
double get _fontSize => _desktop ? 15 : 14;

/// El icono en el mismo sitio con la barra abierta y cerrada.
const _iconLeft = 18.0;
const _iconSlot = 32.0;

Widget _label(String text, Color color, {FontWeight weight = FontWeight.w500, double? size}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: Text(
    text,
    maxLines: 1,
    style: TextStyle(color: color, fontSize: size ?? _fontSize, fontWeight: weight),
  ),
);

/// Las filas con carátula (sagas, plataformas).
const _imageRowHeight = 58.0;

/// El texto de una fila de lista: a tamaño normal; sin seleccionar acaba en
/// «…», y seleccionado se desplaza si no cabe.
Widget _scrollingLabel(String text, Color color, bool lit) {
  final style = TextStyle(color: color, fontSize: _fontSize, fontWeight: FontWeight.w500);
  if (!lit) return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: style);
  // Con la fuente del tema: sin ella mide otra anchura y cree que no cabe.
  return Builder(
    builder: (context) =>
        MarqueeText(text: text, style: DefaultTextStyle.of(context).style.merge(style), showDotSeparator: false, gap: 40),
  );
}

/// La carátula pequeña de una fila.
class _Thumb extends StatelessWidget {
  const _Thumb(this.url, {this.wide = false, this.narrow = false});

  final String url;

  /// Apaisada (universos).
  final bool wide;

  /// Con la barra cerrada la apaisada no cabe: recortada al ancho de las demás.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final test = FluxerGamingMenu.debugThumb?.call(url);
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        width: wide && !narrow ? 72 : 34,
        height: wide ? 44 : 50,
        child: ColoredBox(
          color: Colors.white.withValues(alpha: 0.08),
          child: test != null
              ? Image(image: test, fit: BoxFit.cover)
              : BoundedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  maxWidth: wide ? 300 : 120,
                  sourceAspectRatio: wide ? 16 / 9 : 2 / 3,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    super.key,
    required this.label,
    required this.showLabel,
    required this.onPressed,
    this.icon,
    this.iconBuilder,
    this.iconColor,
    this.focusNode,
    this.active = false,
    this.onUp,
    this.trailing,
    this.image,
    this.wide = false,
    this.scrolls = false,
  });

  final String label;
  final bool showLabel;

  /// Una carátula en lugar del icono (la fila es más alta).
  final String? image;
  final bool wide;

  /// En las listas: el texto entero a tamaño normal, y el que no cabe se
  /// desplaza solo al seleccionarlo (sin seleccionar acaba en «…»).
  final bool scrolls;
  final VoidCallback onPressed;
  final IconData? icon;
  final Widget Function(double size, Color color)? iconBuilder;
  final Color? iconColor;
  final FocusNode? focusNode;

  /// Es la pantalla abierta.
  final bool active;
  final VoidCallback? onUp;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => _Pressable(
    label: label,
    focusNode: focusNode,
    onPressed: onPressed,
    onUp: onUp,
    builder: (context, focused, lit) {
      final white = focused && PlatformDetection.isTV;
      final color = white
          ? Colors.black
          : showLabel
          ? iconColor ?? FluxerGamingMenu.iconColor
          : FluxerGamingMenu.closedColor(active);
      final textColor = white ? Colors.black : Colors.white;
      final image = this.image;
      return Container(
        height: image != null ? _imageRowHeight : (_desktop ? 42 : 40),
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        padding: EdgeInsets.only(left: image != null ? 8 : _iconLeft - 6, right: 8),
        decoration: BoxDecoration(
          color: white
              ? Colors.white
              : !showLabel
              ? Colors.white.withValues(alpha: lit ? 0.1 : 0)
              : lit
              ? AppColorScheme.accent.withValues(alpha: 0.22)
              : active
              ? AppColorScheme.accent.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: AppRadius.circular(12),
        ),
        child: Row(
          children: [
            if (image != null)
              _Thumb(image, wide: wide, narrow: !showLabel)
            else if (icon != null || iconBuilder != null)
              SizedBox(
                width: _iconSlot,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: iconBuilder?.call(_iconSize, color) ?? Icon(icon, size: _iconSize, color: color),
                ),
              ),
            if (showLabel) ...[
              SizedBox(width: image != null ? 12 : (icon != null || iconBuilder != null ? 8 : 6)),
              if (scrolls)
                Expanded(child: _scrollingLabel(label, textColor, lit))
              else
              // Con cola, el texto ocupa lo suyo; sin ella, todo.
              if (trailing is _QuizTail) ...[
                _label(label, white ? Colors.black : Colors.white),
                Expanded(child: white ? const SizedBox.shrink() : trailing!),
              ] else ...[
                Expanded(child: _label(label, white ? Colors.black : Colors.white)),
                if (trailing != null) white ? IconTheme(data: const IconThemeData(color: Colors.black), child: trailing!) : trailing!,
              ],
            ],
          ],
        ),
      );
    },
  );
}

/// «Inicio», «Buscar» y «Favoritos».
class _MenuButton extends StatelessWidget {
  const _MenuButton({
    super.key,
    required this.icon,
    required this.label,
    required this.showLabel,
    required this.active,
    required this.focusNode,
    required this.onPressed,
    this.primary = false,
    this.onUp,
    this.onDown,
    this.onLeft,
    this.onRight,
    this.startMargin,
    this.endMargin,
  });

  final IconData icon;
  final String label;
  final bool showLabel;
  final bool active;
  final bool primary;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;
  final double? startMargin;
  final double? endMargin;

  @override
  Widget build(BuildContext context) => _Pressable(
    label: label,
    focusNode: focusNode,
    onPressed: onPressed,
    onUp: onUp,
    onDown: onDown,
    onLeft: onLeft,
    onRight: onRight,
    builder: (context, focused, lit) {
      final accent = AppColorScheme.accent;
      final white = focused && PlatformDetection.isTV;
      // En otra pantalla, «Inicio» se queda más apagado.
      final strong = primary && active;
      final fg = white
          ? Colors.black
          : !showLabel
          ? FluxerGamingMenu.closedColor(active)
          : strong
          ? AppColorScheme.onAccent
          : Colors.white;
      return Container(
        height: primary ? 42 : 38,
        margin: EdgeInsets.fromLTRB(startMargin ?? 10, 4, endMargin ?? 10, 4),
        padding: const EdgeInsets.only(left: _iconLeft - 10, right: 8),
        decoration: BoxDecoration(
          color: white
              ? Colors.white
              : showLabel
              ? null
              : Colors.white.withValues(alpha: lit ? 0.1 : 0),
          gradient: white || !showLabel
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: strong
                      ? [Color.lerp(accent, Colors.white, lit ? 0.3 : 0.15)!, Color.lerp(accent, Colors.black, 0.15)!]
                      : [
                          accent.withValues(alpha: (primary ? 0.45 : 0.2) + (lit ? 0.2 : 0)),
                          accent.withValues(alpha: (primary ? 0.3 : 0.1) + (lit ? 0.2 : 0)),
                        ],
                ),
          borderRadius: AppRadius.circular(14),
          border: Border.all(
            color: white
                ? Colors.white
                : !showLabel
                ? Colors.transparent
                : active || lit
                ? Color.lerp(accent, Colors.white, 0.45)!
                : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Row(
          children: [
            if (showLabel)
              Icon(icon, size: primary ? 24 : 21, color: fg)
            else
              // Cerrada no cabe más que el icono.
              Expanded(child: Align(alignment: Alignment.centerLeft, child: Icon(icon, size: _iconSize, color: fg))),
            if (showLabel) ...[SizedBox(width: primary ? 12 : 8), Expanded(child: _label(label, fg, weight: FontWeight.w600))],
          ],
        ),
      );
    },
  );
}

/// El nombre de una parte del menú con su línea; sin nombre, solo la línea.
class _Section extends StatelessWidget {
  const _Section(this.title, {required this.showLabel});

  final String? title;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final color = showLabel ? FluxerGamingMenu.iconColor : Colors.white.withValues(alpha: 0.6);
    final title = this.title;
    return Container(
      height: title == null ? 17 : 30,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          if (title != null && showLabel) ...[
            Text(
              title.toUpperCase(),
              style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w600, letterSpacing: 1.4),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Container(height: 1, color: color.withValues(alpha: 0.4))),
        ],
      ),
    );
  }
}

/// Una lista de un submenú: lo guardado, si se está pidiendo y si falló.
class _MenuList {
  _MenuList(this._cached, this._fetch);

  final List<FluxerMenuEntry>? Function() _cached;
  final Future<List<FluxerMenuEntry>> Function() _fetch;

  List<FluxerMenuEntry>? items;
  bool loading = false;

  /// Tras un error no se vuelve a pedir hasta volver a entrar ([_FluxerGamingMenuState._go]).
  bool failed = false;

  /// Al pintar el submenú; con lo guardado de hace poco, sin esperar.
  void load(State state) {
    items ??= _cached();
    if (items != null || loading || failed) return;
    loading = true;
    _fetch().then(
      (list) {
        loading = false;
        // ignore: invalid_use_of_protected_member
        if (state.mounted) state.setState(() => items = list);
      },
      onError: (Object _) {
        loading = false;
        // ignore: invalid_use_of_protected_member
        if (state.mounted) state.setState(() => failed = true);
      },
    );
  }
}

/// Una línea de texto en una lista que aún no está (cargando, vacía o con error).
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Text(text, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
  );
}

/// La flecha para volver, con el nombre del submenú; con la barra cerrada, su icono.
class _BackRow extends StatelessWidget {
  const _BackRow({
    required this.title,
    required this.icon,
    required this.showLabel,
    required this.focusNode,
    required this.onPressed,
    required this.onDown,
  });

  final String title;

  /// Null: la claqueta de «Bibliotecas».
  final IconData? icon;
  final bool showLabel;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) => _Pressable(
    label: AppLocalizations.of(context).back,
    focusNode: focusNode,
    onPressed: onPressed,
    onDown: onDown,
    builder: (context, focused, lit) {
      final white = focused && PlatformDetection.isTV;
      final color = white ? Colors.black : Color.lerp(AppColorScheme.accent, Colors.white, 0.35)!;
      return Container(
        key: const ValueKey('fluxer-menu-back'),
        height: 42,
        margin: const EdgeInsets.fromLTRB(6, 4, 6, 4),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: white
              ? Colors.white
              : !showLabel
              ? Colors.white.withValues(alpha: lit ? 0.1 : 0)
              : lit
              ? AppColorScheme.accent.withValues(alpha: 0.22)
              : Colors.transparent,
          borderRadius: AppRadius.circular(12),
        ),
        child: Row(
          spacing: 12,
          children: [
            if (!showLabel)
              icon == null ? _clapperboard(_iconSize, color) : Icon(icon, size: _iconSize, color: color)
            else ...[
              Icon(Icons.arrow_back_rounded, size: 22, color: color),
              Text(
                title.toUpperCase(),
                style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 2),
              ),
              Expanded(child: Container(height: 1, color: color.withValues(alpha: 0.6))),
            ],
          ],
        ),
      );
    },
  );
}

/// «Mis logros», con su imagen.
class _AchievementsCard extends StatelessWidget {
  const _AchievementsCard({required this.label, required this.focusNode, required this.onPressed, required this.onUp, required this.onDown});

  final String label;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback onUp;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: _Pressable(
      label: label,
      focusNode: focusNode,
      onPressed: onPressed,
      onUp: onUp,
      onDown: onDown,
      builder: (context, focused, lit) => Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: AppRadius.circular(14),
          border: Border.all(color: lit ? Colors.white : AppColorScheme.accent, width: lit ? 2.5 : 1.5),
        ),
        child: ClipRRect(
          borderRadius: AppRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 900 / 471,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset('assets/fluxer/gaming/mis_logros.webp', fit: BoxFit.cover),
                Align(
                  alignment: const Alignment(-0.77, -0.08),
                  child: FractionallySizedBox(
                    widthFactor: 0.47,
                    child: _label(label, Colors.white, weight: FontWeight.w700, size: 22),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.color,
    required this.label,
    required this.focusNode,
    required this.onPressed,
    this.onUp,
    this.onLeft,
    this.onRight,
  });

  final IconData icon;
  final Color color;
  final String label;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback? onUp;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;

  @override
  Widget build(BuildContext context) => _Pressable(
    label: label,
    focusNode: focusNode,
    onPressed: onPressed,
    onUp: onUp,
    onLeft: onLeft,
    onRight: onRight,
    builder: (context, focused, lit) {
      final white = focused && PlatformDetection.isTV;
      return Container(
        height: 78,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: white ? Colors.white : AppColorScheme.accent.withValues(alpha: lit ? 0.28 : 0.1),
          borderRadius: AppRadius.circular(12),
          border: Border.all(color: lit ? Colors.white : Colors.white.withValues(alpha: 0.16)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            Icon(icon, size: 32, color: white ? Colors.black : color),
            _label(label, white ? Colors.black : Colors.white, weight: FontWeight.w600),
          ],
        ),
      );
    },
  );
}

/// El brillo del final de «Fluxer Quiz».
class _QuizTail extends StatelessWidget {
  const _QuizTail();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          height: 1.5,
          decoration: BoxDecoration(gradient: LinearGradient(colors: [_purple.withValues(alpha: 0), _purple])),
        ),
      ),
      const SizedBox(width: 4),
      const Icon(Icons.auto_awesome, size: 13, color: _purple),
      const Text(
        '?',
        style: TextStyle(color: _purple, fontSize: 19, fontWeight: FontWeight.w700),
      ),
      const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text(
          '?',
          style: TextStyle(color: _purple, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

class _Version extends StatelessWidget {
  const _Version();

  @override
  Widget build(BuildContext context) {
    return FluxerVersionLabel(
      version: fluxerVersion,
      color: IconTheme.of(context).color == Colors.black ? Colors.black : Colors.white.withValues(alpha: 0.75),
      fontSize: 11,
    );
  }
}
