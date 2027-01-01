// FluxerPlayer: el inicio nuevo: una página propia. Arriba,
// un destacado a lo grande que va pasando y la barra con todo; debajo, lo que
// se está viendo, lo recomendado, los botones y las filas del Hub.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/models/home_row.dart';
import '../../data/models/media_bar_state.dart';
import '../../data/viewmodels/media_bar_view_model.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/home_rows.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/home/home_backdrop.dart';
import '../../ui/screens/home/home_row_card_image.dart';
import '../../ui/screens/home/home_row_look.dart';
import '../../ui/screens/home/home_row_source.dart';
import '../../ui/screens/home/home_screen.dart';
import '../../ui/screens/watch_party/silo_watch_party_screen.dart';
import '../../ui/util/home_row_title_localizer.dart';
import '../../ui/widgets/bottom_nav/bottom_navbar.dart';
import '../../ui/widgets/focus/can_claim_initial_focus.dart';
import '../../ui/widgets/focus/context_action.dart';
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../../ui/widgets/home_row_spacing.dart';
import '../../ui/widgets/media_bar.dart';
import '../../ui/widgets/media_card.dart';
import '../../ui/widgets/mediabar/banner_media_bar.dart';
import '../../ui/widgets/merged_copy_picker.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/skeleton/skeleton_shimmer.dart';
import '../../ui/widgets/watch_party/watch_party_home_card.dart';
import '../../util/artwork_request_size.dart';
import '../../util/game_library.dart';
import '../../util/platform_detection.dart';
import '../../watch_party/watch_party_rooms_service.dart';
import '../ads/fluxer_ad.dart';
import '../fluxer_strings.dart';
import '../home/fluxer_detail_style.dart';
import '../hub/fluxer_hub_rows.dart';
import '../hub/fluxer_servers.dart';
import '../media_bar/fluxer_media_bar_widget.dart';
import '../motion/fluxer_cascade.dart';
import '../motion/fluxer_motion.dart';
import '../motion/fluxer_saga_fan.dart';
import '../posters/fluxer_poster_info.dart';
import '../sagas/fluxer_saga_list.dart';
import '../sagas/fluxer_saga_watched.dart';
import '../sagas/fluxer_sagas.dart';
import '../theme/fluxer_decoration.dart';
import '../widgets/fluxer_browser_menu_off.dart';
import 'fluxer_home_arrange.dart';
import 'fluxer_home_arrange_screen.dart';
import 'fluxer_home_gear.dart';
import 'fluxer_home_preview.dart';
import 'fluxer_new_home_bar.dart';
import 'fluxer_new_home_cards.dart';
import 'fluxer_new_home_expand.dart';
import 'fluxer_new_home_hero.dart';
import 'fluxer_new_home_metrics.dart';
import 'fluxer_phone_menu.dart';
import 'fluxer_new_home_rows.dart';
import 'fluxer_new_home_strip.dart';
import 'fluxer_new_home_tiles.dart';

class FluxerNewHomePage extends StatefulWidget {
  const FluxerNewHomePage({
    super.key,
    required this.source,
    required this.bar,
    required this.prefs,
    required this.onItemSelected,
    required this.isScrolledToTop,
    this.backdropUrl,
    this.model,
    this.screen,
    this.scroll,
  });

  final HomeRowSource source;
  final MediaBarViewModel bar;
  final UserPreferences prefs;
  final void Function(AggregatedItem? item) onItemSelected;
  final ValueNotifier<bool> isScrolledToTop;

  /// El fondo del título elegido.
  final ValueListenable<String?>? backdropUrl;

  final FluxerNewHomeModel? model;

  /// En la vista previa de «Ordenar Inicio», el tamaño de la pantalla que
  /// imita: no se puede tocar ni coge el foco.
  final Size? screen;
  final ScrollController? scroll;

  bool get preview => screen != null;

  @override
  State<FluxerNewHomePage> createState() => FluxerNewHomePageState();
}

class FluxerNewHomePageState extends State<FluxerNewHomePage> {
  static const _heroId = 'hero', _barId = 'bar';

  late final _model = widget.model ?? FluxerNewHomeModel(widget.source);
  late final _hero = FluxerHeroController(widget.bar, widget.prefs);
  late final _scroll = widget.scroll ?? ScrollController();
  final _nodes = <String, FocusNode>{};
  final _solid = ValueNotifier(false);
  late FluxerHomeMetrics _m;
  List<FluxerHomeSection> _sections = const [];
  VoidCallback? _oldFocusContent;
  String _last = _barId;

  UserPreferences get _prefs => widget.prefs;
  Color get _focusColor => Color(_prefs.get(UserPreferences.focusColor).colorValue);

  FocusNode _node(String id) => _nodes.putIfAbsent(id, () {
        final node = FocusNode(debugLabel: 'FluxerNewHome $id');
        node.addListener(() {
          if (!node.hasFocus) return;
          _last = id;
          // En los botones no hay título: ni fondo ni música.
          if (!_hasTitles(id)) _select(null);
        });
        return node;
      });

  FluxerHomePreview? _preview;
  ModalRoute<Object?>? _route;

  /// Lo que se ve distinto según Ajustes, para rehacerse al cambiarlo.
  late Object _look;
  Object _readLook() => (
        _prefs.get(UserPreferences.hideHomeMediaDescription),
        _prefs.get(UserPreferences.hideHomeWatchProgress),
        _prefs.get(UserPreferences.hideHomeUnwatchedCount),
        _prefs.get(UserPreferences.homeRowsEnabledRatings),
        _prefs.get(UserPreferences.homeRowsShowRatingLabels),
        _prefs.get(UserPreferences.homeRowsShowRatingBadges),
        _prefs.get(UserPreferences.browsingBackgroundBlurAmount),
        _prefs.resolveHomeBackdropStyle(),
        _prefs.get(UserPreferences.posterSize),
        _prefs.get(UserPreferences.desktopUiScale),
      );

  void _onPrefs() {
    final look = _readLook();
    if (look == _look || !mounted) return;
    setState(() => _look = look);
  }

  bool _hasTitles(String id) => _sections.any(
      (section) => section.id == id && (section.kind == FluxerSectionKind.row || section.kind == FluxerSectionKind.wide));

  bool _selected = false;

  /// Lo elegido pone el fondo y la música.
  void _select(AggregatedItem? item) {
    if (widget.preview || (item == null && !_selected)) return;
    if (item != null && !_selected) setState(() => _selected = true);
    widget.onItemSelected(item);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void initState() {
    super.initState();
    _look = _readLook();
    _prefs.addListener(_onPrefs);
    if (!widget.preview) {
      _preview = FluxerHomePreview(_prefs, isActive: () => mounted && !_arranging && (_route?.isCurrent ?? true));
    }
    _scroll.addListener(_onScroll);
    _hero.addListener(_onHero);
    if (widget.preview) return;
    _oldFocusContent = NavigationLayout.focusContentFromNavbarNotifier.value;
    NavigationLayout.focusContentFromNavbarNotifier.value = _focusContent;
    FluxerHomeArrange.asked.addListener(_onAsked);
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _claimFocus();
      _onAsked();
    });
  }

  // ── Ordenar ────────────────────────────────────────────────────────────────

  void _onAsked() {
    if (!mounted || !FluxerHomeArrange.asked.value) return;
    FluxerHomeArrange.asked.value = false;
    // Con lo que lo ha pedido ya cerrado.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(arrange()));
  }

  bool _arranging = false;

  /// Al pulsar una fila: ordenar Inicio o el tamaño de las tarjetas.
  Future<void> _askArrange(String? key) async {
    if (!mounted || widget.preview || _arranging || !FluxerHomeArrange.available) return;
    final picked = await pickFluxerHomeGear(context, edit: true, settings: false, at: _pointer);
    if (picked == FluxerGearChoice.arrange) await arrange(key);
  }

  /// Abre «Ordenar Inicio», con la fila [key] ya elegida.
  Future<void> arrange([String? key]) async {
    if (!mounted || widget.preview || _arranging || !FluxerHomeArrange.available) return;
    _arranging = true;
    _preview?.finish(release: true);
    _model.tab = FluxerHomeTab.all;
    await openFluxerHomeArrange(context, model: _model, page: widget, touched: key);
    _arranging = false;
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => _claimFocus());
    }
  }

  @override
  void dispose() {
    _prefs.removeListener(_onPrefs);
    _preview?.dispose();
    if (!widget.preview) {
      FluxerHomeArrange.asked.removeListener(_onAsked);
      HardwareKeyboard.instance.removeHandler(_onKey);
    }
    if (NavigationLayout.focusContentFromNavbarNotifier.value == _focusContent) {
      NavigationLayout.focusContentFromNavbarNotifier.value = _oldFocusContent;
    }
    _hero.dispose();
    _cascade.dispose();
    if (widget.model == null) _model.dispose();
    widget.scroll == null ? _scroll.dispose() : _scroll.removeListener(_onScroll);
    _solid.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// Si había destacados, o estaban cargando, la última vez que se dibujó.
  (bool, bool) _hadHero = (false, false);
  (bool, bool) get _heroState => (_hasItems, _hero.items.isNotEmpty);

  void _onHero() {
    // Llegan los destacados: la página cambia de medidas.
    if (_heroState != _hadHero && mounted) {
      setState(() {});
      if (_last == _barId && !_moved && !_touched) WidgetsBinding.instance.addPostFrameCallback((_) => _claimFocus(force: true));
    }
  }

  bool get _hasItems => _hero.items.isNotEmpty || widget.bar.state is MediaBarLoading;

  /// Los destacados a lo grande, arriba del todo.
  bool get _hasHero => _showcaseTop && _hasItems;
  bool _showcaseTop = false;

  /// Los estilos de Destacados a pantalla completa, si son lo primero: empiezan
  /// arriba del todo, por detrás de la barra, y llegan hasta abajo.
  bool get _fullHero =>
      !PlatformDetection.useMobileUi &&
      !_showcaseTop &&
      _sections.firstOrNull?.kind == FluxerSectionKind.hero &&
      const {'fluxer', 'moonfin', 'makd', 'bookshelf', 'gallery'}.contains(FluxerHomeArrange.heroMode);

  static bool _isParties(FluxerHomeSection section) => section.kind == FluxerSectionKind.parties;

  /// Lo que se dibuja debajo de la barra.
  void _readSections() {
    final all = _model.sections(sideBySide: _m.wide);
    final first = all.where((section) => !_isParties(section)).firstOrNull;
    _showcaseTop = first?.kind == FluxerSectionKind.hero && FluxerHomeArrange.heroMode == FluxerHomeArrange.showcase;
    _sections = [
      for (final section in all)
        if (section.kind != FluxerSectionKind.hero || (!_showcaseTop && _hasItems)) section,
    ];
  }

  void _onScroll() {
    final offset = _scroll.offset;
    final top = offset <= 20;
    if (!widget.preview && widget.isScrolledToTop.value != top) widget.isScrolledToTop.value = top;
    _solid.value = offset > _solidAt;
    _hero.pause(this, offset > _m.heroHeight * 0.6);
    _hero.away.value = _hasHero && offset > _m.heroHeight * 0.8;
  }

  double get _solidAt => _fullHero ? 60 : !_hasHero ? 8 : _m.wide ? _m.heroHeight - _barExtent - 4 : 60;
  double get _barExtent => _m.barHeight + _m.safe.top;

  // ── Foco y desplazamiento ──────────────────────────────────────────────────

  bool _moved = false;

  /// Ya se ha tocado algo aquí: el foco no se vuelve a colocar solo.
  bool _touched = false;

  /// Dónde se ha pulsado con el ratón o el dedo; null con el mando.
  Offset? _pointer;

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _pointer = null;
    if (event is KeyDownEvent && !_touched && mounted && (_route?.isCurrent ?? true)) _touch();
    return false;
  }

  void _touch() {
    if (_touched) return;
    // Si aún esperaba en la barra, que se vea dónde está.
    setState(() => _touched = true);
  }

  /// Los destacados van a ser lo primero, pero aún no han llegado.
  bool get _heroComing =>
      _hero.items.isEmpty && widget.bar.state is MediaBarLoading && (_showcaseTop || _sections.firstOrNull?.kind == FluxerSectionKind.hero);

  /// Dónde empieza el foco: los destacados o, sin ellos, la primera línea.
  /// Null: aún no hay nada (o está por llegar).
  String? get _start {
    if (_heroComing) return null;
    final order = _order;
    return order.contains(_heroId) ? _heroId : order.where((id) => id != _barId).firstOrNull;
  }

  /// Hasta que se toque algo, lo que llega más tarde y va antes se queda el foco.
  void _settle() {
    if (!mounted || _touched || _moved || !_nodes.values.any((node) => node.hasFocus) || !canClaimInitialFocus(context)) return;
    final start = _start;
    if (start != null && !_node(start).hasFocus && _node(start).context != null) _node(start).requestFocus();
  }

  List<String> get _order => [
        if (_m.wide && _showcaseTop && _hero.items.isNotEmpty) _heroId,
        _barId,
        if (!_m.wide && _showcaseTop && _hero.items.isNotEmpty) _heroId,
        for (final section in _sections)
          if (_focusable(section)) section.id,
      ];

  bool _focusable(FluxerHomeSection section) => switch (section.kind) {
        FluxerSectionKind.tiles || FluxerSectionKind.cards => _m.wide,
        FluxerSectionKind.hero => _hero.items.isNotEmpty,
        FluxerSectionKind.row || FluxerSectionKind.wide => section.rows.any((row) => row.items.isNotEmpty),
        _ => true,
      };

  bool _move(String from, bool isUp) {
    _moved = true;
    final order = _order;
    final at = order.indexOf(from);
    final next = at + (isUp ? -1 : 1);
    if (at < 0 || next < 0) return true;
    // Al final, que lo de debajo (la música) pueda cogerlo.
    if (next >= order.length) return false;
    _focus(order[next], isUp: isUp);
    return true;
  }

  void _focus(String id, {bool isUp = false, int tries = 0}) {
    final node = _node(id);
    if (node.context == null) {
      // Aún no está hecha: se baja hacia ella hasta que lo esté.
      if (tries > 8 || !_scroll.hasClients) return;
      final position = _scroll.position;
      position.jumpTo((position.pixels + (isUp ? -1 : 1) * position.viewportDimension * 0.5).clamp(0.0, position.maxScrollExtent));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus(id, isUp: isUp, tries: tries + 1);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    node.requestFocus();
    _reveal(id);
  }

  void _reveal(String id) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    var target = 0.0;
    if (id != _heroId && id != _barId) {
      final box = _node(id).context?.findRenderObject();
      if (box is! RenderBox || !box.attached) return;
      final viewport = RenderAbstractViewport.of(box);
      // Con su nombre, que va encima.
      final rect = Rect.fromLTRB(0, -_m.title * 2.4, box.size.width, box.size.height);
      final first = _sections.isNotEmpty && _sections.first.id == id;
      final low = viewport.getOffsetToReveal(box, 1, rect: rect).offset;
      target = first && low <= 0 ? 0 : viewport.getOffsetToReveal(box, 0.5, rect: rect).offset;
    }
    unawaited(position.animateTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    ));
  }

  void _focusContent() => _claimFocus(force: true);

  /// Con el mando, algo tiene que tener el foco. La barra, solo si no hay nada más.
  void _claimFocus({bool force = false}) {
    if (!mounted || widget.preview || PlatformDetection.useMobileUi || !canClaimInitialFocus(context)) return;
    final primary = FocusManager.instance.primaryFocus;
    final held = primary != null && _nodes.values.any((node) => node.hasFocus);
    if (held && !force) return;
    if (!PlatformDetection.isTV && !force) return;
    final order = _order;
    final start = _start;
    final id = _moved && order.contains(_last) && _node(_last).context != null
        ? _last
        : start != null && _node(start).context != null
            ? start
            : _barId;
    if (_node(id).context != null) _node(id).requestFocus();
  }

  /// Arriba del todo.
  void returnToTop() {
    if (!_scroll.hasClients) return;
    final held = _nodes.values.any((node) => node.hasFocus);
    unawaited(_scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic));
    _moved = false;
    if (held) _node(_start ?? _barId).requestFocus();
  }

  /// Se abre otra pantalla encima.
  void onLeave() => _preview?.finish(release: true);

  /// De vuelta de otra pantalla.
  void onReturn() {
    _preview?.register();
    // La fila de la que se salió se queda: a ella vuelve la carátula.
    _cascade.replay(except: _opened);
    _opened = null;
    _model.onReturn();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Lo cerrado se abrió desde el menú: el foco se queda en él.
      final chrome = FocusManager.instance.primaryFocus?.ancestors.any(NavigationLayout.chromeFocusRoots.contains) ?? false;
      if (!chrome) _claimFocus();
    });
  }

  // ── Animaciones ────────────────────────────────────────────────────────────

  final _cascade = FluxerCascadeController();

  /// La fila de lo último que se ha abierto.
  String? _opened;

  // ── Abrir ──────────────────────────────────────────────────────────────────

  static bool _watching(HomeRow row) => row.rowType == HomeRowType.resume || row.rowType == HomeRowType.nextUp;

  void _open(HomeRow row, AggregatedItem item) {
    _opened = _sections.where((section) => section.rows.contains(row)).firstOrNull?.id;
    if (identical(item, _seeAll)) {
      unawaited(HomeRowListState.fluxerSeeAllRoute(row).then((route) {
        if (route != null && mounted) unawaited(context.push(route));
      }));
      return;
    }
    if (_watching(row) && _prefs.get(UserPreferences.continueWatchingDefaultAction) == ContinueWatchingDefaultAction.play) {
      unawaited(context.push(Destinations.item(item.id, serverId: item.serverId, autoPlay: true)));
      return;
    }
    if (isGameHomeRow(row)) {
      unawaited(context.push(Destinations.gameDetailOf(gameItemLibraryId(item), item.id)));
      return;
    }
    if (row.rowType == HomeRowType.libraryTiles || row.rowType == HomeRowType.libraryTilesSmall) {
      unawaited(context.push(libraryRoute(item.id, item.rawData['CollectionType'] as String?, item.name, serverId: item.serverId)));
      return;
    }
    if (row.rowType == HomeRowType.genres && row.id == 'genres') {
      unawaited(context.push(Destinations.genre(item.name, genreId: item.id, serverId: item.serverId)));
      return;
    }
    if (row.rowType == HomeRowType.studios && row.id == 'studios') {
      unawaited(context.push(Destinations.studio(item.name, serverId: item.serverId)));
      return;
    }
    if (item.serverId == 'seerr') {
      HomeRowListState.fluxerOpenSeerr(context, item);
      return;
    }
    final style = FluxerHubRows.detailStyle(homeRowSection(row, _prefs));
    // Una saga abre su página; lo demás, su ficha con el estilo de la fila.
    if (FluxerSagaList.locationOf(item, detailStyle: style) case final saga?) {
      unawaited(context.push(saga));
      return;
    }
    unawaited(openPickedCopy(context, item, (copy) {
      FluxerSagas.noteOpening(item);
      unawaited(context.push(
        FluxerDetailStyle.withStyle(
          Destinations.itemOrPhoto(copy.id, serverId: copy.serverId, type: copy.type, channelId: copy.channelId),
          style,
        ),
        extra: copy,
      ));
    }));
  }

  String? _keyOfRow(HomeRow row) => _sections.where((section) => section.rows.contains(row)).firstOrNull?.unit?.key;

  void _menu(HomeRow row, AggregatedItem item) {
    if (identical(item, _seeAll)) return;
    final extra = [
      if (FluxerHomeArrange.available)
        ItemContextAction(icon: Icons.swap_vert_rounded, label: FluxerStrings.of(context).arrangeHome, onSelect: () => arrange(_keyOfRow(row))),
    ];
    // El de la saga entera, no el de su película de entrada.
    if (isFluxerSaga(item)) {
      unawaited(showFluxerSagaItemMenu(context, item.rawData, onOpen: () => _open(row, item), extra: extra));
      return;
    }
    unawaited(showContextMenu(
      context,
      item,
      onChanged: () {
        if (mounted) setState(() {});
      },
      isContinueWatchingOrNextUp: _watching(row),
      extra: extra,
    ));
  }

  Widget? _built;

  // ── La página ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => ListenableBuilder(
          listenable: _model,
          builder: (context, _) {
            // Mientras se ordena encima, esta espera sin rehacerse.
            if (_arranging && _built != null) return _built!;
            _m = FluxerHomeMetrics.of(context, widget.screen ?? box.biggest, _prefs);
            _readSections();
            _hadHero = _heroState;
            if (!_touched && !widget.preview && !PlatformDetection.useMobileUi) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
            }
            return _built = Listener(
              onPointerDown: (event) {
                _touched = true;
                _pointer = event.position;
              },
              child: FluxerCascadeScope(controller: _cascade, child: _page(context)),
            );
          },
        ),
      );

  Widget _page(BuildContext context) {
    final m = _m;
    final hero = _hasHero;
    final barHeight = _barExtent + m.iconsHeight;
    final bar = SliverPersistentHeader(
      pinned: true,
      delegate: _BarDelegate(
        max: barHeight,
        min: _barExtent,
        builder: (shrink) => ValueListenableBuilder(
          valueListenable: _solid,
          builder: (context, solid, child) => AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            color: AppColorScheme.background.withValues(alpha: solid ? 0.94 : 0),
            padding: EdgeInsets.only(top: m.safe.top),
            child: child,
          ),
          child: FluxerHomeBar(
            model: _model,
            metrics: m,
            focusNode: _node(_barId),
            // Mientras carga espera ahí, sin marcarse.
            focusColor: _touched || PlatformDetection.useMobileUi || _start != null ? _focusColor : Colors.transparent,
            iconsShown: m.iconsHeight == 0 ? 1 : (1 - shrink / m.iconsHeight).clamp(0.0, 1.0),
            onUp: () => _move(_barId, true),
            onDown: () => _move(_barId, false),
          ),
        ),
      ),
    );
    final top = SliverToBoxAdapter(
      child: SizedBox(
        height: m.heroHeight - barHeight,
        child: _hero.items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : FluxerHero(
                hero: _hero,
                metrics: m,
                focusNode: _node(_heroId),
                onUp: () => _move(_heroId, true),
                onDown: () => _move(_heroId, false),
              ),
      ),
    );
    final loading = widget.source.isLoading || widget.source.hasDeferredSections;
    Widget page = CustomScrollView(
      controller: _scroll,
      physics: PlatformDetection.useMobileUi ? const AlwaysScrollableScrollPhysics() : null,
      // Con el mando hay que tener hecha la fila a la que se baja.
      scrollCacheExtent: ScrollCacheExtent.pixels(m.size.height),
      slivers: [
        if (hero && m.wide) top,
        bar,
        if (hero && !m.wide) top,
        SliverToBoxAdapter(child: SizedBox(height: _sections.firstOrNull?.kind == FluxerSectionKind.hero ? 0 : m.pick(16, 10))),
        SliverList.builder(
          itemCount: _sections.length,
          findChildIndexCallback: (key) {
            final id = (key as ValueKey<String>).value;
            final index = _sections.indexWhere((section) => section.id == id);
            return index < 0 ? null : index;
          },
          itemBuilder: (context, index) {
            final section = _sections[index];
            return Padding(
              key: ValueKey(section.id),
              padding: EdgeInsets.only(bottom: m.sectionGap),
              child: _TabEnter(tab: _model.tab, child: _held(section, RepaintBoundary(child: _section(context, section)))),
            );
          },
        ),
        if (!loading && FluxerHomeArrange.data == null && FluxerServers.activeIsFluxer && _sections.every((section) => section.rows.isEmpty))
          SliverToBoxAdapter(child: _retry(context)),
        if (loading && _sections.every((section) => section.rows.isEmpty))
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))),
        SliverToBoxAdapter(child: SizedBox(height: bottomContentInset(context) + m.pick(60, 40))),
      ],
    );
    if (PlatformDetection.useMobileUi && !widget.preview) {
      page = RefreshIndicator(edgeOffset: m.safe.top, onRefresh: _model.refresh, child: page);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: AppColorScheme.background),
        if (hero)
          ListenableBuilder(
            listenable: _scroll,
            builder: (context, child) {
              final offset = _scroll.hasClients ? _scroll.offset : 0.0;
              return Positioned(
                left: 0,
                right: 0,
                top: -math.max(0.0, offset),
                // Al tirar para recargar, crece.
                height: m.heroHeight + 20 + math.max(0.0, -offset),
                child: child!,
              );
            },
            child: RepaintBoundary(child: FluxerHeroBackdrop(hero: _hero, metrics: m)),
          ),
        ?_backdrop(),
        // Detrás de los botones, para que no los tape.
        if (!widget.preview && !_fullHero) _adornments(),
        page,
      ],
    );
  }

  Widget _adornments() => FluxerDecorationLayer.home(atTop: widget.isScrolledToTop, sideMenu: FluxerPhoneMenu.rail);

  /// El fondo del título elegido, detrás de las filas. Con los destacados
  /// arriba, sale cuando se dejan atrás.
  Widget? _backdrop() {
    final url = widget.backdropUrl;
    final style = _prefs.resolveHomeBackdropStyle();
    if (widget.preview || url == null || !_selected || style == UserPreferences.homeBackdropOff) return null;
    final first = _sections.firstOrNull;
    final hero = _hasHero
        ? _m.heroHeight
        : first?.kind == FluxerSectionKind.hero
            ? _barModeHeight(FluxerHomeArrange.heroMode)
            : 0.0;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ListenableBuilder(
          listenable: _scroll,
          builder: (context, child) {
            final offset = _scroll.hasClients ? _scroll.offset : 0.0;
            // Tapa el de Escaparate; los demás llevan el suyo y se espera a que
            // casi no se vean.
            final from = _hasHero ? 0.3 : 0.55;
            final shown = hero == 0 ? 1.0 : ((offset / hero - from) / 0.45).clamp(0.0, 1.0);
            return Opacity(opacity: shown, child: child);
          },
          child: ValueListenableBuilder(
            valueListenable: url,
            builder: (context, value, _) => AnimatedOpacity(
              opacity: value == null ? 0 : 1,
              duration: const Duration(milliseconds: 400),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: AppColorScheme.background),
                  HomeBackdrop(
                    url: value,
                    blurAmount: _prefs.get(UserPreferences.browsingBackgroundBlurAmount).toDouble(),
                    style: PlatformDetection.useMobileUi ? UserPreferences.homeBackdropFullScreen : style,
                  ),
                  const HomeGradientScrim(),
                  ColoredBox(color: AppColorScheme.background.withValues(alpha: 0.35)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  final _sectionKeys = <String, GlobalKey>{};

  /// Dejar pulsado (o el botón derecho) ofrece «Ordenar Inicio» y el tamaño,
  /// salvo en lo que tiene su propio menú. En la vista previa se marca la última tocada.
  Widget _held(FluxerHomeSection section, Widget child) {
    final key = section.unit?.key;
    if (key == null) return child;
    if (widget.preview) {
      return Container(
        key: _sectionKeys.putIfAbsent(key, GlobalKey.new),
        foregroundDecoration: _model.draft?.touched != key
            ? null
            : BoxDecoration(border: Border.all(color: _focusColor, width: 6), borderRadius: BorderRadius.circular(16)),
        child: child,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: PlatformDetection.useMobileUi ? () => unawaited(_askArrange(key)) : null,
      onSecondaryTap: () => unawaited(_askArrange(key)),
      child: child,
    );
  }

  /// En la vista previa, lleva a la fila [key].
  void showSection(String key, {int tries = 0, bool animate = true}) {
    if (!mounted || !_scroll.hasClients) return;
    final index = _sections.indexWhere((section) => section.unit?.key == key);
    final position = _scroll.position;
    if (index < 0) {
      if (_showcaseTop && FluxerHomeArrange.draft?.hero?.key == key) unawaited(position.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
      return;
    }
    final box = _sectionKeys[key]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) {
      if (tries > 12) return;
      // Hacia dónde está: por encima o por debajo de lo ya hecho.
      final built = [
        for (final (i, section) in _sections.indexed)
          if (_sectionKeys[section.unit?.key]?.currentContext != null) i,
      ];
      final up = built.isNotEmpty && index < built.first;
      position.jumpTo((position.pixels + (up ? -1 : 1) * position.viewportDimension * 0.7).clamp(0.0, position.maxScrollExtent));
      WidgetsBinding.instance.addPostFrameCallback((_) => showSection(key, tries: tries + 1));
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    final target = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0.4).offset.clamp(0.0, position.maxScrollExtent);
    unawaited(position.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
  }

  Widget _retry(BuildContext context) => Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          spacing: 16,
          children: [
            Text(FluxerStrings.of(context).newHomeNoHub, textAlign: TextAlign.center, style: TextStyle(color: AppColorScheme.onBackground, fontSize: 17)),
            FilledButton(onPressed: () => unawaited(_model.refresh()), child: Text(AppLocalizations.of(context).retry)),
          ],
        ),
      );

  // ── Destacados ─────────────────────────────────────────────────────────────

  /// Lo que ocupa cada estilo, como en el inicio de siempre.
  double _barModeHeight(String mode) {
    final size = _m.size;
    if (_fullHero) return size.height;
    final mobile = PlatformDetection.useMobileUi;
    final upright = size.width <= size.height;
    final height = switch (mode) {
      'banner' => PlatformDetection.isTV ? 320.0 : mobile ? 200.0 : 240.0,
      'aya' => size.height * 0.65,
      'kayrousel' => !mobile ? size.height * 0.78 : upright ? math.max(size.height * 0.74, 520.0) : math.max(size.height * 0.9, 330.0),
      'fluxer' when mobile && upright => math.max(size.height * 0.72, 460.0),
      'makd' => size.height,
      _ => mobile && upright ? size.height * 0.55 : size.height,
    };
    // Con la barra fija arriba y la primera fila asomando.
    return math.min(height, (size.height - _barExtent - _m.iconsHeight) * 0.92);
  }

  Widget _heroRow(BuildContext context, FluxerHomeSection section) {
    final m = _m;
    final mode = FluxerHomeArrange.heroMode;
    final node = _node(section.id);
    if (mode == FluxerHomeArrange.showcase) {
      if (_hero.items.isEmpty) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
      return SizedBox(
        height: m.heroHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FluxerHeroBackdrop(hero: _hero, metrics: m),
            FluxerHero(
              hero: _hero,
              metrics: m,
              focusNode: node,
              onUp: () => _move(section.id, true),
              onDown: () => _move(section.id, false),
            ),
          ],
        ),
      );
    }
    final height = _barModeHeight(mode);
    Future<void> up() async => _move(section.id, true);
    Future<void> down() async => _move(section.id, false);
    final bar = SizedBox(
      key: ValueKey('hero-$mode'),
      height: height,
      child: ListenableBuilder(
        listenable: node,
        builder: (context, _) {
          final paused = widget.preview || _arranging;
          if (mode == 'banner') {
            return BannerMediaBar(
              viewModel: widget.bar,
              prefs: _prefs,
              height: height,
              externallyPaused: paused,
              focusNode: node,
              onNavigateDown: down,
              onNavigateUp: up,
              onNavigateLeft: FluxerPhoneMenu.enterRail,
              onOpen: (item) => context.push(MediaBar.destinationFor(item)),
              onPlay: (item) => context.push(MediaBar.destinationFor(item, autoPlay: true)),
            );
          }
          if (mode == 'fluxer' || mode == 'kayrousel') {
            return FluxerMediaBar(
              slider: mode == 'kayrousel',
              viewModel: widget.bar,
              prefs: _prefs,
              height: height,
              externallyPaused: paused,
              focusNode: node,
              onNavigateDown: down,
              onNavigateUp: up,
              onNavigateLeft: FluxerPhoneMenu.enterRail,
            );
          }
          return MediaBar(
            viewModel: widget.bar,
            prefs: _prefs,
            height: height,
            externallyPaused: paused,
            trailerPaused: paused || (PlatformDetection.isTV && !node.hasFocus),
            focusNode: node,
            onNavigateDown: down,
            onNavigateUp: up,
              onNavigateLeft: FluxerPhoneMenu.enterRail,
          );
        },
      ),
    );
    if (!_fullHero || section.id != _sections.first.id) return bar;
    // Lo de arriba asoma por detrás de la barra, que se dibuja encima.
    return SizedBox(
      height: height - _barExtent - m.iconsHeight,
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minHeight: height,
        maxHeight: height,
        // Los adornos del tema, sobre la imagen y debajo de los botones.
        child: Stack(fit: StackFit.expand, children: [bar, if (!widget.preview) _adornments()]),
      ),
    );
  }

  Widget _section(BuildContext context, FluxerHomeSection section) => switch (section.kind) {
        FluxerSectionKind.hero => _heroRow(context, section),
        FluxerSectionKind.profile => _profile(context, section),
        FluxerSectionKind.wide => _wideRow(context, section),
        FluxerSectionKind.row => _posterRow(context, section, section.rows.first),
        FluxerSectionKind.ad => _adRow(section, FluxerAd.ofRow(section.rows.first)!),
        FluxerSectionKind.parties => _partiesRow(context, section),
        FluxerSectionKind.cards => _bigCards(context, section),
        FluxerSectionKind.tiles => _tiles(context, section),
        FluxerSectionKind.genres => _tileRow(
            section,
            FluxerTileKind.genre,
            AppLocalizations.of(context).genres,
            FluxerHomeLinks.genreList(context, _model),
            height: math.max(60, _m.pick(116, 62)),
            aspect: 2.1,
          ),
        FluxerSectionKind.topics => _tileRow(
            section,
            FluxerTileKind.topic,
            FluxerStrings.of(context).topics,
            FluxerHomeLinks.topicList(context, _model),
            height: _m.pick(290, 152),
            aspect: 16 / 9,
          ),
      };

  String _titleOf(BuildContext context, HomeRow row) => localizeHomeRowTitle(
        row: row,
        l10n: AppLocalizations.of(context),
        // Corto: «Continuar viendo», aunque lleve también los siguientes.
        mergeContinueWatchingAndNextUp: false,
      );

  static Object _itemKey(AggregatedItem item) => '${item.serverId}|${item.id}';

  Widget _placeholder(BuildContext context, HomeRow row, {required double width, required double height}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _model.near(row);
    });
    final m = _m;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: m.left),
          child: SizedBox(
            height: math.max(m.title * 1.5, PlatformDetection.useDesktopUi ? 40 : 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _titleOf(context, row),
                style: TextStyle(fontSize: m.title, fontWeight: FontWeight.w700, color: AppColorScheme.onBackground),
              ),
            ),
          ),
        ),
        SizedBox(height: m.pick(18, 10)),
        SizedBox(
          height: height,
          child: SkeletonShimmer(child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.only(left: m.left),
            itemCount: 12,
            separatorBuilder: (_, _) => SizedBox(width: m.gap),
            itemBuilder: (_, _) => Container(
              width: width,
              decoration: BoxDecoration(
                color: AppColorScheme.onBackground.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(m.pick(12, 8)),
              ),
            ),
          )),
        ),
      ],
    );
  }

  // ── Seguir viendo y recomendado ────────────────────────────────────────────

  Widget _wideRow(BuildContext context, FluxerHomeSection section) {
    final m = _m;
    final rows = section.rows;
    if (rows.first.isLoading && rows.first.items.isEmpty) {
      return _placeholder(context, rows.first, width: m.wideCard, height: m.wideCardHeight);
    }
    // Dos en la misma línea: cada una lleva su nombre sobre su primera tarjeta.
    final pair = rows.length > 1;
    final head = pair ? m.title * 1.5 + m.pick(18, 10) : 0.0;
    final items = [
      for (final row in rows)
        for (final (i, item) in row.items.indexed) (row: row, item: item, first: i == 0),
    ];
    double lead(int i) => i > 0 && items[i].first ? 22 * m.k : 0;
    return FluxerHomeStrip(
      id: section.id,
      metrics: m,
      title: pair ? null : _titleOf(context, rows.first),
      top: pair ? 0 : m.pick(10, 5),
      items: items,
      itemKey: (entry, _) => '${entry.row.id}|${_itemKey(entry.item)}',
      widthOf: (i) => m.wideCard + lead(i),
      height: m.wideCardHeight + head,
      focusNode: _node(section.id),
      onVertical: (isUp) => _move(section.id, isUp),
      onTap: (entry) => _open(entry.row, entry.item),
      onLongPress: (entry) => _menu(entry.row, entry.item),
      onSelected: (entry) => _select(entry.item),
      onNearEnd: rows.last.hasMore ? () => unawaited(_model.loadMore(rows.last)) : null,
      itemBuilder: (context, entry, i, focused) {
        final card = FluxerWideCard(
          item: entry.item,
          images: widget.source.imageApiForServer(entry.item.serverId),
          width: m.wideCard,
          height: m.wideCardHeight,
          watching: _watching(entry.row),
          focused: focused,
          focusColor: _focusColor,
          onTap: () => _open(entry.row, entry.item),
          onLongPress: () => _menu(entry.row, entry.item),
          prefs: _prefs,
          row: '${section.id}|${entry.row.id}',
          preview: _preview,
          onHover: () => _select(entry.item),
        );
        if (!pair) return card;
        return Padding(
          padding: EdgeInsets.only(left: lead(i)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: m.wideCard,
                height: head,
                child: !entry.first
                    ? null
                    : Text(
                        _titleOf(context, entry.row),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: m.title, height: 1.2, fontWeight: FontWeight.w700, color: AppColorScheme.onBackground),
                      ),
              ),
              card,
            ],
          ),
        );
      },
    );
  }

  // ── Las filas del Hub ──────────────────────────────────────────────────────

  static const _seeAll = AggregatedItem(id: 'see_all', serverId: 'see_all', rawData: {});

  static bool _banded(HomeRow row, AggregatedItem item) =>
      !row.isAudio && FluxerPosterInfo.showsFor(id: item.id, serverId: item.serverId, type: item.type);

  Widget _posterRow(BuildContext context, FluxerHomeSection section, HomeRow row) {
    final m = _m;
    if (row.isLoading && row.items.isEmpty) return _placeholder(context, row, width: m.posterHeight * 2 / 3, height: m.posterHeight);
    final style = HomeRowEntry.fromJson(section.unit?.style);
    final type = row.isAudio ? homeRowImageTypeForRow(row, _prefs) : style.imageType ?? homeRowImageTypeForRow(row, _prefs);
    double aspectOf(AggregatedItem item) => aspectRatioForRowItem(identical(item, _seeAll) ? row.items.first : item, row, type);
    double imageHeight(double aspect) => aspect > 1 ? m.posterHeight * 0.72 : m.posterHeight;
    final items = [...row.items, if (HomeRowListState.fluxerShowsSeeAll(row, _prefs)) _seeAll];
    final tallest = items.map((item) => imageHeight(aspectOf(item))).reduce(math.max);
    final band = row.items.any((item) => _banded(row, item)) ? FluxerPosterBand.heightForImage(tallest) : 0.0;
    final labels = classicCardCaptionHeight * MediaQuery.textScalerOf(context).scale(14) / 14;
    // La nieve y lo demás del tema asoman por arriba.
    final top = FluxerDecoration.active == null ? m.pick(10, 5) : m.pick(30, 16);
    if (style.type case final kind? when kind != HomeRowKind.classic && !row.isAudio) {
      return FluxerExpandRow(
        id: section.id,
        metrics: m,
        title: _titleOf(context, row),
        items: items,
        itemKey: _itemKey,
        expands: (item) => !identical(item, _seeAll) && aspectOf(item) < 1,
        posterWidth: (item) => imageHeight(aspectOf(item)) * aspectOf(item),
        imageHeight: tallest,
        height: tallest + band + labels,
        top: top,
        poster: (item, i, focused, onTap) => _poster(context, row, item, i, focused, type, aspectOf(item), imageHeight(aspectOf(item)), onTap),
        images: (item) => widget.source.imageApiForServer(item.serverId),
        prefs: _prefs,
        preview: _preview,
        panel: kind == HomeRowKind.carousel,
        details: style.details ?? true,
        watching: _watching(row),
        focusColor: _focusColor,
        focusNode: _node(section.id),
        onVertical: (isUp) => _move(section.id, isUp),
        onOpen: (item) => _open(row, item),
        onMenu: (item) => _menu(row, item),
        onSelected: (item) => _select(identical(item, _seeAll) ? null : item),
        onNearEnd: row.hasMore ? () => unawaited(_model.loadMore(row)) : null,
      );
    }
    return FluxerHomeStrip<AggregatedItem>(
      id: section.id,
      metrics: m,
      title: _titleOf(context, row),
      top: top,
      items: items,
      itemKey: (item, _) => _itemKey(item),
      widthOf: (i) => imageHeight(aspectOf(items[i])) * aspectOf(items[i]),
      height: tallest + band + labels,
      focusNode: _node(section.id),
      onVertical: (isUp) => _move(section.id, isUp),
      onTap: (item) => _open(row, item),
      onLongPress: (item) => _menu(row, item),
      onSelected: (item) => _select(identical(item, _seeAll) ? null : item),
      onNearEnd: row.hasMore ? () => unawaited(_model.loadMore(row)) : null,
      itemBuilder: (context, item, i, focused) =>
          _poster(context, row, item, i, focused, type, aspectOf(item), imageHeight(aspectOf(item)), () => _open(row, item)),
    );
  }

  Widget _poster(
    BuildContext context,
    HomeRow row,
    AggregatedItem item,
    int i,
    bool focused,
    ImageType type,
    double aspect,
    double height,
    VoidCallback onTap,
  ) {
    final scale = artworkDevicePixelRatio(MediaQuery.devicePixelRatioOf(context));
    if (identical(item, _seeAll)) {
      return MediaCard(
        title: AppLocalizations.of(context).seeAll,
        showLabel: false,
        width: height * aspect,
        aspectRatio: aspect,
        focusGrowsDown: true,
        focusColor: _focusColor,
        externalIsFocused: focused,
        onTap: onTap,
      );
    }
    final episode = item.type == 'Episode';
    final code = episode ? item.seasonEpisodeLabel(AppLocalizations.of(context)) : null;
    final card = FluxerPreviewArea(
      preview: _preview,
      row: row.id,
      item: item,
      focused: focused,
      builder: (context, video) => MediaCard(
        imageOverlays: [if (video != null) Positioned.fill(child: video)],
        title: episode ? item.seriesName ?? item.name : item.name,
        subtitle: episode ? [?code, item.name].join(' · ') : item.subtitle ?? (item.productionYear == null ? null : '${item.productionYear}'),
        imageUrl: resolveRowImageUrl(
          item,
          widget.source.imageApiForServer(item.serverId),
          height,
          type,
          _prefs.get(UserPreferences.seriesThumbnailsEnabled),
          scale,
          isMyMediaRow: row.rowType == HomeRowType.libraryTiles,
        ),
        width: height * aspect,
        aspectRatio: aspect,
        fluxerPiece: FluxerCardPieces.seed(item.id, i),
        fluxerInfoItemId: _banded(row, item) ? FluxerPosterInfo.bandIdFor(item.id, item.rawData) : null,
        posterBadgeItemId: item.serverId == 'seerr' ? null : item.id,
        classicHomeLabel: true,
        focusGrowsDown: true,
        isFavorite: item.isFavorite,
        isPlayed: item.isPlayed,
        unplayedCount: _prefs.get(UserPreferences.hideHomeUnwatchedCount) ? null : item.unplayedItemCount,
        playedPercentage: _prefs.get(UserPreferences.hideHomeWatchProgress) ? null : item.playedPercentage,
        watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
        itemType: item.type,
        seerrMediaType: item.seerrMediaType,
        seerrStatus: item.seerrStatus,
        focusColor: _focusColor,
        cardFocusExpansion: false,
        externalIsFocused: focused,
        onHoverStart: () => _select(item),
        onTap: onTap,
        onLongPress: () => _menu(row, item),
      ),
    );
    if (!FluxerMotion.on(context)) return isFluxerSaga(item) ? FluxerBrowserMenuOff(child: card) : card;
    return AnimatedScale(
      scale: focused ? 1.07 : 1,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: !FluxerSagaFan.applies(item)
          ? card
          : FluxerBrowserMenuOff(child: FluxerSagaFan(item: item, focused: focused, width: height * aspect, height: height, child: card)),
    );
  }

  Widget _adRow(FluxerHomeSection section, FluxerAd ad) {
    final m = _m;
    final width = m.size.width - m.left - m.right;
    final wide = math.min(width, m.adWidth);
    final height = ad.rowHeight(m.adHeight, m.k, width: wide, padding: 0);
    return FluxerHomeStrip<FluxerAd>(
      id: section.id,
      metrics: m,
      items: [ad],
      widthOf: (_) => width,
      height: height,
      focusNode: _node(section.id),
      onVertical: (isUp) => _move(section.id, isUp),
      onTap: (ad) => unawaited(ad.open()),
      itemBuilder: (context, ad, _, focused) => GestureDetector(
        onTap: ad.hasAction ? () => unawaited(ad.open()) : null,
        child: SizedBox(
          width: width,
          height: height,
          child: Center(child: SizedBox(width: wide, height: height, child: FluxerAdView(ad: ad, focused: focused, focusColor: _focusColor))),
        ),
      ),
    );
  }

  Widget _partiesRow(BuildContext context, FluxerHomeSection section) {
    final m = _m;
    final l10n = AppLocalizations.of(context);
    final service = GetIt.instance<WatchPartyRoomsService>();
    final parties = <({String title, String? line, void Function() open})>[
      for (final room in service.rooms)
        (title: watchPartyRoomTitle(l10n, room), line: watchPartyRoomLine(l10n, room), open: () => unawaited(joinListedRoom(context, room))),
      for (final group in service.groups)
        (
          title: group.groupName ?? l10n.syncPlayGroupFallbackName,
          line: l10n.watchPartyWatchingCount(group.participants.length),
          open: () => unawaited(joinSyncPlayGroup(context, group)),
        ),
    ];
    if (parties.isEmpty) return const SizedBox.shrink();
    final height = math.max(110.0, m.pick(190, 130));
    return FluxerHomeStrip(
      id: section.id,
      metrics: m,
      title: l10n.watchParties,
      items: parties,
      widthOf: (_) => height * 1.6,
      height: height,
      focusNode: _node(section.id),
      onVertical: (isUp) => _move(section.id, isUp),
      onTap: (party) => party.open(),
      itemBuilder: (context, party, _, focused) => WatchPartyHomeCard(
        width: height * 1.6,
        height: height,
        focused: focused,
        focusColor: _focusColor,
        icon: Icons.groups_rounded,
        title: party.title,
        line: party.line,
        onTap: party.open,
      ),
    );
  }

  // ── Los botones ────────────────────────────────────────────────────────────

  Widget _tileRow(
    FluxerHomeSection section,
    FluxerTileKind kind,
    String title,
    List<FluxerHomeTile> tiles, {
    required double height,
    required double aspect,
  }) =>
      FluxerHomeStrip<FluxerHomeTile>(
        id: section.id,
        metrics: _m,
        title: title,
        top: _m.pick(10, 5),
        items: tiles,
        itemKey: (tile, _) => tile.id,
        widthOf: (_) => height * aspect,
        height: height,
        focusNode: _node(section.id),
        onVertical: (isUp) => _move(section.id, isUp),
        onTap: (tile) => tile.open(context),
        onLongPress: (_) => unawaited(_askArrange(section.unit?.key)),
        itemBuilder: (context, tile, _, focused) =>
            FluxerHomeTileView(kind: kind, tile: tile, width: height * aspect, height: height, focused: focused, focusColor: _focusColor),
      );

  /// Todos los de [tiles] en una línea, de lado a lado; la primera, [first]
  /// veces más ancha.
  Widget _filled(FluxerHomeSection section, FluxerTileKind kind, List<FluxerHomeTile> tiles, double height, {double first = 1, double least = 0}) {
    final m = _m;
    final id = section.id;
    final gap = kind == FluxerTileKind.button ? 14 * m.k : m.gap;
    final room = m.size.width - m.left - m.right - gap * (tiles.length - 1);
    final share = room / (tiles.length - 1 + first);
    // Un pelo menos: con el redondeo, el último podría no caber.
    double widthOf(int i) => math.max(least, share * (i == 0 ? first : 1)) - 0.01;
    return FluxerHomeStrip<FluxerHomeTile>(
      id: id,
      metrics: m,
      items: tiles,
      itemKey: (tile, _) => tile.id,
      widthOf: widthOf,
      spacing: gap,
      height: height,
      focusNode: _node(id),
      onVertical: (isUp) => _move(id, isUp),
      onTap: (tile) => tile.open(context),
      onLongPress: (_) => unawaited(_askArrange(section.unit?.key)),
      itemBuilder: (context, tile, i, focused) =>
          FluxerHomeTileView(kind: kind, tile: tile, width: widthOf(i), height: height, focused: focused, focusColor: _focusColor),
    );
  }

  Widget _profile(BuildContext context, FluxerHomeSection section) {
    final m = _m;
    final tiles = FluxerHomeLinks.profile(context, _model);
    final height = math.max(m.wide ? 100.0 : 92.0, m.pick(180, 92));
    return FluxerHomeStrip<FluxerHomeTile>(
      id: section.id,
      metrics: m,
      items: tiles,
      itemKey: (tile, _) => tile.id,
      widthOf: (i) => _profileWidth(i, tiles.length, height),
      height: height,
      focusNode: _node(section.id),
      onVertical: (isUp) => _move(section.id, isUp),
      onTap: (tile) => tile.open(context),
      onLongPress: (_) => unawaited(_askArrange(section.unit?.key)),
      itemBuilder: (context, tile, i, focused) => FluxerHomeTileView(
        kind: i == 0 ? FluxerTileKind.me : FluxerTileKind.card,
        tile: tile,
        width: _profileWidth(i, tiles.length, height),
        height: height,
        focused: focused,
        focusColor: _focusColor,
      ),
    );
  }

  /// Con sitio, llenan la línea; en el móvil se pasan con el dedo.
  double _profileWidth(int i, int count, double height) {
    final m = _m;
    if (!m.wide) return i == 0 ? math.min(m.size.width - m.left - m.right, 330) : 210;
    const first = 1.6;
    final share = (m.size.width - m.left - m.right - m.gap * (count - 1)) / (count - 1 + first);
    return math.max(height * (i == 0 ? 2.4 : 1.6), share * (i == 0 ? first : 1)) - 0.01;
  }

  Widget _bigCards(BuildContext context, FluxerHomeSection section) {
    final tiles = FluxerHomeLinks.cards(context, _model);
    if (tiles.isEmpty) return const SizedBox.shrink();
    final m = _m;
    if (m.wide) return _filled(section, FluxerTileKind.card, tiles, math.max(100, 180 * m.k), first: tiles.length > 1 ? 1.2 : 1);
    // En el móvil, la primera entera y las otras dos debajo.
    final width = m.size.width - m.left - m.right;
    return Padding(
      padding: EdgeInsets.only(left: m.left, right: m.right),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, tile) in tiles.indexed)
            FluxerHomeTileView(
              key: ValueKey(tile.id),
              kind: FluxerTileKind.card,
              tile: tile,
              width: i == 0 || tiles.length == 2 ? width : (width - 10) / 2 - 0.01,
              height: 88,
              focused: false,
              focusColor: _focusColor,
            ),
        ],
      ),
    );
  }

  Widget _tiles(BuildContext context, FluxerHomeSection section) {
    final m = _m;
    final tiles = FluxerHomeLinks.tiles(context, _model);
    if (m.wide) return _filled(section, FluxerTileKind.button, tiles, math.max(68, 116 * m.k), least: math.max(80, 130 * m.k));
    final width = (m.size.width - m.left - m.right - 27) / 4 - 0.01;
    return Padding(
      padding: EdgeInsets.only(left: m.left, right: m.right),
      child: Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final tile in tiles)
            FluxerHomeTileView(
              key: ValueKey(tile.id),
              kind: FluxerTileKind.button,
              tile: tile,
              width: width,
              height: 74,
              focused: false,
              focusColor: _focusColor,
            ),
        ],
      ),
    );
  }
}

/// Al cambiar de pestaña, las filas entran desde el lado de la nueva.
class _TabEnter extends StatefulWidget {
  const _TabEnter({required this.tab, required this.child});

  final FluxerHomeTab tab;
  final Widget child;

  @override
  State<_TabEnter> createState() => _TabEnterState();
}

class _TabEnterState extends State<_TabEnter> with SingleTickerProviderStateMixin {
  /// La de la última fila dibujada y cuándo cambió, para las que nacen con ella.
  static FluxerHomeTab? _last;
  static DateTime _changed = DateTime(0);
  static double _side = 0;

  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  bool _asked = false;

  void _note() {
    final last = _last;
    if (last == widget.tab) return;
    _last = widget.tab;
    if (last == null) return;
    _side = widget.tab.index > last.index ? 1 : -1;
    _changed = DateTime.now();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    _note();
    if (DateTime.now().difference(_changed) < const Duration(milliseconds: 120)) _play();
  }

  @override
  void didUpdateWidget(_TabEnter old) {
    super.didUpdateWidget(old);
    if (old.tab == widget.tab) return;
    _note();
    _play();
  }

  void _play() {
    if (FluxerMotion.on(context)) _enter.forward(from: 0);
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final far = MediaQuery.sizeOf(context).width * 0.16;
    return AnimatedBuilder(
      animation: _enter,
      builder: (_, child) {
        final t = Curves.easeOutCubic.transform(_enter.value);
        return Opacity(opacity: t, child: Transform.translate(offset: Offset(far * _side * (1 - t), 0), child: child));
      },
      child: widget.child,
    );
  }
}

class _BarDelegate extends SliverPersistentHeaderDelegate {
  const _BarDelegate({required this.min, required this.max, required this.builder});

  final double min;
  final double max;
  final Widget Function(double shrink) builder;

  @override
  double get minExtent => min;

  @override
  double get maxExtent => max;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      SizedBox.expand(child: builder(math.min(shrinkOffset, max - min)));

  @override
  bool shouldRebuild(_BarDelegate old) => true;
}
