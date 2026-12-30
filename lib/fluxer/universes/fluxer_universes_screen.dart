// FluxerPlayer: pantalla «Universos» del menú: cada uno, un escaparate con su
// imagen ancha, su logo, lo que lleva visto y tres carteles de lo que le toca
// ver. Se busca, se filtra y se ordena.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../util/accent_folding.dart';
import '../../util/focus/dpad_keys.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_trouble.dart';
import '../platforms/fluxer_platform_dialogs.dart';
import '../sound/fluxer_sounds.dart';
import '../widgets/fluxer_first_screen.dart';
import '../widgets/fluxer_poster_page.dart';
import 'fluxer_universe_art.dart';
import 'fluxer_universe_duel_art.dart';
import 'fluxer_universe_screen.dart';
import 'fluxer_universes.dart';

class FluxerUniversesScreen extends StatefulWidget {
  const FluxerUniversesScreen({super.key});

  static const route = '/fluxer/universes';

  @override
  State<FluxerUniversesScreen> createState() => _FluxerUniversesScreenState();
}

class _FluxerUniversesScreenState extends State<FluxerUniversesScreen> {
  bool _loading = true;
  List<FluxerUniverse>? _universes;
  final _titles = <int, FluxerUniverseTitles>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<FluxerUniverse>? universes;
    try {
      universes = await FluxerUniverses.all();
    } catch (_) {
      // Sin conexión: se ofrece reintentar.
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _universes = universes;
    });
    // De uno en uno, para no pedirlo todo a la vez: la tarjeta se completa al llegar.
    for (final universe in universes ?? const <FluxerUniverse>[]) {
      await _loadTitles(universe);
      if (!mounted) return;
    }
  }

  Future<void> _loadTitles(FluxerUniverse universe) async {
    try {
      final titles = await FluxerUniverses.titlesOf(universe);
      if (mounted) setState(() => _titles[universe.id] = titles);
    } catch (_) {
      // Sin ellos sale igual, sin carteles ni lo visto.
    }
  }

  Future<void> _open(FluxerUniverse universe) async {
    await context.push(FluxerUniverseScreen.location(universe.id));
    // Al volver, lo que haya visto.
    if (mounted) await _loadTitles(universe);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColorScheme.background,
        body: FluxerUniversesView(
          universes: _universes,
          titles: _titles,
          loading: _loading,
          posterOf: fluxerUniversePoster,
          backdropOf: fluxerUniverseBackdrop,
          scale: GetIt.instance<UserPreferences>().get(UserPreferences.desktopUiScale).scaleFactor,
          onBack: () => context.canPop() ? context.pop() : context.go(Destinations.home),
          onRetry: () {
            setState(() => _loading = true);
            _load();
          },
          onOpen: _open,
        ),
      );
}

class FluxerUniversesView extends StatefulWidget {
  const FluxerUniversesView({
    super.key,
    required this.universes,
    required this.loading,
    required this.onBack,
    required this.onRetry,
    required this.onOpen,
    required this.posterOf,
    required this.backdropOf,
    this.titles = const {},
    this.scale = 1,
  });

  /// Null si no se han podido leer.
  final List<FluxerUniverse>? universes;

  /// Los de cada universo, según llegan.
  final Map<int, FluxerUniverseTitles> titles;
  final bool loading;
  final double scale;
  final String? Function(AggregatedItem item, int maxWidth) posterOf;
  final String? Function(Iterable<AggregatedItem> items, int maxWidth) backdropOf;
  final VoidCallback onBack;
  final VoidCallback onRetry;
  final ValueChanged<FluxerUniverse> onOpen;

  @override
  State<FluxerUniversesView> createState() => _FluxerUniversesViewState();
}

class _FluxerUniversesViewState extends State<FluxerUniversesView> {
  final _node = FocusNode(debugLabel: 'fluxerUniverses');
  final _backNode = FocusNode(debugLabel: 'fluxerUniversesBack');
  final _scroll = ScrollController();

  String _query = '';
  FluxerUniversesFilter _filter = FluxerUniversesFilter.all;
  FluxerUniversesSort _sort = FluxerUniversesSort.featured;

  /// ¿El mando está en los universos, o en los botones de arriba?
  bool _inGrid = true;
  int _bar = 0;
  int _cursor = 0;

  // De la última vez que se dibujó, para mover la pantalla con el mando.
  List<FluxerUniverse> _shown = const [];
  int _columns = 1;
  double _rowExtent = 1;
  double _bannerExtent = 1;

  // Cuántos van en columnas; los demás, uno por fila a todo lo ancho.
  int get _inColumns => _shown.where((universe) => !universe.sideBySide).length;
  int get _columnRows => (_inColumns / _columns).ceil();
  int get _rows => _columnRows + _shown.length - _inColumns;
  int _rowOf(int index) => index < _inColumns ? index ~/ _columns : _columnRows + index - _inColumns;

  FluxerStrings get _s => FluxerStrings.of(context);
  Color _ink([double alpha = 1]) => AppColorScheme.onBackground.withValues(alpha: alpha);
  List<VoidCallback> get _actions => [_pickQuery, _pickFilter, _pickSort];

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    _node.dispose();
    _backNode.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onHighlightMode(FocusHighlightMode mode) => _changed();

  bool get _byRemote => _node.hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  // ── Buscar, filtrar y ordenar ───────────────────────────────────────────────

  List<FluxerUniverse> _list({FluxerUniversesFilter? filter}) {
    final words = foldForSearch(_query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final list = [
      for (final universe in widget.universes ?? const <FluxerUniverse>[])
        if (words.every(foldForSearch(universe.name).contains) &&
            switch (filter ?? _filter) {
              FluxerUniversesFilter.all => true,
              FluxerUniversesFilter.started => widget.titles[universe.id]?.started ?? false,
              FluxerUniversesFilter.fresh => widget.titles[universe.id]?.started == false,
              FluxerUniversesFilter.series => universe.series > 0,
            })
          universe,
    ];
    switch (_sort) {
      case FluxerUniversesSort.featured:
        break;
      case FluxerUniversesSort.name:
        list.sort((a, b) => foldForSearch(a.name).compareTo(foldForSearch(b.name)));
      case FluxerUniversesSort.biggest:
        list.sort((a, b) => (b.movies + b.series).compareTo(a.movies + a.series));
    }
    // Los de cada película al lado de la que copia, a todo lo ancho y al final.
    return [...list.where((universe) => !universe.sideBySide), ...list.where((universe) => universe.sideBySide)];
  }

  Future<void> _pick(int index, Future<void> Function() ask) async {
    setState(() {
      _inGrid = false;
      _bar = index;
    });
    await ask();
    if (mounted) setState(() => _cursor = 0);
  }

  Future<void> _pickQuery() => _pick(0, () async {
        _query = await showFluxerTextSearch(context, title: _s.universesSearch, text: _query) ?? _query;
      });

  Future<void> _pickFilter() => _pick(1, () async {
        _filter = await showFluxerOptions<FluxerUniversesFilter>(
              context,
              title: AppLocalizations.of(context).filters,
              selected: _filter,
              options: [
                for (final filter in FluxerUniversesFilter.values) (filter, _s.universesFilter(filter), _list(filter: filter).length),
              ],
            ) ??
            _filter;
      });

  Future<void> _pickSort() => _pick(2, () async {
        _sort = await showFluxerOptions<FluxerUniversesSort>(
              context,
              title: AppLocalizations.of(context).sortBy,
              selected: _sort,
              options: [for (final sort in FluxerUniversesSort.values) (sort, _s.universesSort(sort), null)],
            ) ??
            _sort;
      });

  void _clear() => setState(() {
        _query = '';
        _filter = FluxerUniversesFilter.all;
        _cursor = 0;
      });

  // ── Mando ───────────────────────────────────────────────────────────────────

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_node.hasPrimaryFocus) {
      // En la casita o la flecha.
      if (!event.isActionable) return KeyEventResult.ignored;
      final right = event.logicalKey.isRightKey;
      if (!right && !event.logicalKey.isDownKey) return KeyEventResult.ignored;
      _node.requestFocus();
      _goTo(grid: !right && _shown.isNotEmpty, bar: 0);
      return KeyEventResult.handled;
    }
    if (isActivateKey(event)) {
      if (!_inGrid) {
        _actions[_bar]();
      } else if (_shown.isNotEmpty) {
        widget.onOpen(_shown[_cursor]);
      } else {
        _clear();
      }
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    final page = key.pageDirection;
    if (!event.isActionable || (!key.isDirectional && page == 0)) return KeyEventResult.ignored;
    final step = key.isLeftKey ? -1 : (key.isRightKey ? 1 : 0);
    if (_inGrid && _shown.isNotEmpty) {
      final rows = page != 0 ? page * 2 : (key.isUpKey ? -1 : (key.isDownKey ? 1 : 0));
      final row = _rowOf(_cursor);
      if (row + rows < 0) {
        _goTo(grid: false);
      } else if (step != 0) {
        final next = _cursor + step;
        if (next >= 0 && next < _shown.length && _rowOf(next) == row) _goTo(grid: true, cursor: next);
      } else {
        final target = (row + rows).clamp(0, _rows - 1);
        final next = target >= _columnRows
            ? _inColumns + target - _columnRows
            : math.min(target * _columns + (row >= _columnRows ? 0 : _cursor % _columns), _inColumns - 1);
        if (next != _cursor) _goTo(grid: true, cursor: next);
      }
      return KeyEventResult.handled;
    }
    if (step < 0 && _bar == 0 || key.isUpKey || page < 0) {
      _backNode.requestFocus();
    } else if (step != 0) {
      _goTo(grid: false, bar: (_bar + step).clamp(0, _actions.length - 1));
    } else if (_shown.isNotEmpty) {
      _goTo(grid: true);
    } else {
      _clear();
    }
    return KeyEventResult.handled;
  }

  /// Con el ratón encima, como si se llegara con el mando, pero sin mover la lista.
  void _hover({required bool grid, int? cursor, int? bar}) {
    if (!_node.hasPrimaryFocus) _node.requestFocus();
    if (grid == _inGrid && (cursor ?? _cursor) == _cursor && (bar ?? _bar) == _bar) return;
    setState(() {
      _inGrid = grid;
      _cursor = cursor ?? _cursor;
      _bar = bar ?? _bar;
    });
  }

  void _goTo({required bool grid, int? cursor, int? bar}) {
    if (grid != _inGrid || (cursor ?? _cursor) != _cursor || (bar ?? _bar) != _bar) FluxerMenuSounds.moved();
    setState(() {
      _inGrid = grid;
      _cursor = cursor ?? _cursor;
      _bar = bar ?? _bar;
    });
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final row = _rowOf(_cursor);
      final banner = row >= _columnRows;
      final top = math.min(row, _columnRows) * _rowExtent + (banner ? (row - _columnRows) * _bannerExtent : 0);
      final target = grid ? top - (position.viewportDimension - (banner ? _bannerExtent : _rowExtent)) / 2 : 0.0;
      _scroll.animateTo(
        target.clamp(0.0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    });
  }

  // ── Lo que se ve ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: RequestInitialFocus(
          targetNode: _node,
          child: Focus(focusNode: _node, onKeyEvent: _onKey, child: LayoutBuilder(builder: _page)),
        ),
      );

  Widget _page(BuildContext context, BoxConstraints box) {
    final wide = box.maxWidth >= 700;
    final k = wide ? math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.62, 1.8) * widget.scale : 1.0;
    final side = wide ? 44 * k : 16.0;
    final gap = wide ? 20 * k : 14.0;
    _columns = wide ? math.max(2, ((box.maxWidth - side * 2 + gap) / (760 * k)).round()) : 1;
    final cardWidth = (box.maxWidth - side * 2 - gap * (_columns - 1)) / _columns;
    final cardHeight = wide ? cardWidth / 2.5 : math.max(180.0, cardWidth / 2);
    _rowExtent = cardHeight + gap;
    final bannerHeight = FluxerDuelBanner.heightFor(box.maxWidth - side * 2);
    _bannerExtent = bannerHeight + gap;
    _shown = _list();
    _cursor = _cursor.clamp(0, math.max(0, _shown.length - 1));
    final safe = MediaQuery.paddingOf(context);
    final ready = !widget.loading && (widget.universes?.isNotEmpty ?? false);
    return Padding(
      padding: EdgeInsets.only(top: safe.top + (wide ? 16 * k : 8)),
      child: Column(
        children: [
          _top(k, side, wide: wide, tools: ready),
          Expanded(
            child: !ready && !widget.loading && widget.universes == null
                // Con el mando se pulsa desde la pantalla, que lleva el foco.
                ? ExcludeFocus(child: FluxerTroubleView(other: _s.universesLoadFailed, onRetry: widget.onRetry))
                : !ready
                ? _message(_s.noUniverses, _s.retry, widget.onRetry, loading: widget.loading)
                : _shown.isEmpty
                ? _message(_s.universesNoMatch, AppLocalizations.of(context).clear, _clear)
                : CustomScrollView(
                    controller: _scroll,
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(side, wide ? 16 * k : 10, side, 0),
                        sliver: SliverGrid.builder(
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: _columns,
                            crossAxisSpacing: gap,
                            mainAxisSpacing: gap,
                            mainAxisExtent: cardHeight,
                          ),
                          itemCount: _inColumns,
                          itemBuilder: (context, i) => _UniverseCard(
                            key: ValueKey(_shown[i].id),
                            universe: _shown[i],
                            titles: widget.titles[_shown[i].id],
                            posterOf: widget.posterOf,
                            backdropOf: widget.backdropOf,
                            focused: _inGrid && _byRemote && i == _cursor,
                            onHover: () => _hover(grid: true, cursor: i),
                            onTap: () => _open(i),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(side, 0, side, 30 * k + safe.bottom),
                        sliver: SliverList.builder(
                          itemCount: _shown.length - _inColumns,
                          itemBuilder: (context, at) {
                            final i = _inColumns + at;
                            return Padding(
                              padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                              child: SizedBox(
                                height: bannerHeight,
                                child: FluxerDuelBanner(
                                  key: ValueKey(_shown[i].id),
                                  universe: _shown[i],
                                  titles: widget.titles[_shown[i].id],
                                  posterOf: widget.posterOf,
                                  focused: _inGrid && _byRemote && i == _cursor,
                                  onHover: () => _hover(grid: true, cursor: i),
                                  onTap: () => _open(i),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _open(int index) {
    // Al volver, el mando sigue en él.
    _inGrid = true;
    _cursor = index;
    widget.onOpen(_shown[index]);
  }

  Widget _message(String text, String action, VoidCallback onTap, {bool loading = false}) => Center(
        child: loading
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    Text(text, textAlign: TextAlign.center, style: TextStyle(color: _ink())),
                    // Con el mando se pulsa desde la pantalla, que lleva el foco.
                    ExcludeFocus(child: FilledButton(onPressed: onTap, child: Text(action))),
                  ],
                ),
              ),
      );

  Widget _top(double k, double side, {required bool wide, required bool tools}) {
    final height = wide ? 40 * k : 42.0;
    final lit = !_inGrid && _byRemote;
    final l10n = AppLocalizations.of(context);
    final title = Row(
      spacing: 10 * k,
      children: [
        FocusableToolbarButton(
          icon: fluxerBackIcon(context),
          size: 42 * k,
          iconSize: 24 * k,
          focusNode: _backNode,
          tooltip: fluxerFirstScreen(context) ? l10n.home : _s.back,
          onTap: widget.onBack,
        ),
        Expanded(
          child: Text(
            _s.universes,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: wide ? 28 * k : 24, fontWeight: FontWeight.w800, color: _ink()),
          ),
        ),
      ],
    );
    final buttons = !tools
        ? const <Widget>[]
        : [
            for (final (i, (label, icon, active)) in [
              (_query.isEmpty ? l10n.search : '«$_query»', Icons.search_rounded, _query.isNotEmpty),
              (
                _filter == FluxerUniversesFilter.all ? l10n.filters : _s.universesFilter(_filter),
                Icons.keyboard_arrow_down_rounded,
                _filter != FluxerUniversesFilter.all,
              ),
              (
                _sort == FluxerUniversesSort.featured ? _s.sort : _s.universesSort(_sort),
                Icons.keyboard_arrow_down_rounded,
                _sort != FluxerUniversesSort.featured,
              ),
            ].indexed)
              FluxerPageFilter(
                label: label,
                icon: icon,
                height: height,
                active: active,
                focused: lit && _bar == i,
                onTap: _actions[i],
                onHover: () => _hover(grid: false, bar: i),
              ),
          ];
    return Padding(
      padding: EdgeInsets.fromLTRB(side - 8, 0, side, 0),
      child: wide
          ? Row(spacing: 10 * k, children: [Expanded(child: title), ...buttons])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                title,
                if (buttons.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(left: 8), child: Wrap(spacing: 8, runSpacing: 8, children: buttons)),
              ],
            ),
    );
  }
}

class _UniverseCard extends StatelessWidget {
  const _UniverseCard({
    super.key,
    required this.universe,
    required this.titles,
    required this.posterOf,
    required this.backdropOf,
    required this.focused,
    required this.onHover,
    required this.onTap,
  });

  final FluxerUniverse universe;

  /// Null mientras llegan.
  final FluxerUniverseTitles? titles;
  final String? Function(AggregatedItem item, int maxWidth) posterOf;
  final String? Function(Iterable<AggregatedItem> items, int maxWidth) backdropOf;
  final bool focused;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final counts = FluxerStrings.of(context).universeCounts(universe.movies, universe.series);
    final radius = BorderRadius.circular(16);
    final titles = this.titles;
    final image = universe.cardImage ??
        (titles == null ? null : backdropOf([for (final tile in titles.tiles(universe)) ...tile.items, ...titles.all], 1280));
    final posters = titles == null ? const <String>[] : [for (final item in titles.next(universe, 3)) ?posterOf(item, 400)];
    return FluxerTappable(
      label: '${universe.name}. $counts',
      selected: false,
      focused: false,
      onTap: onTap,
      onHover: onHover,
      child: AnimatedScale(
        scale: focused ? 1.025 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          decoration: BoxDecoration(borderRadius: radius, boxShadow: fluxerGlow(focused)),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: AppColorScheme.onBackground.withValues(alpha: focused ? 1 : 0.1), width: focused ? 3 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, box) {
              final (w, h) = (box.maxWidth, box.maxHeight);
              final text = h * 0.068;
              return Stack(
                fit: StackFit.expand,
                children: [
                  FluxerUniverseImage(url: image),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0xE8030817), Color(0x73030817), Color(0x26030817)], stops: [0, 0.55, 1]),
                    ),
                  ),
                  Positioned(
                    left: h * 0.09,
                    bottom: h * 0.09,
                    width: w * 0.5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FluxerUniverseLogo(universe: universe, height: h * 0.44, width: w * 0.44, fontSize: h * 0.13),
                        SizedBox(height: h * 0.055),
                        Text(
                          counts,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: math.max(text, 13),
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: fluxerUniverseInk.withValues(alpha: 0.92),
                          ),
                        ),
                        SizedBox(height: h * 0.035),
                        // Con su hueco: al llegar, nada se mueve.
                        SizedBox(
                          height: 5,
                          child: titles == null || titles.all.isEmpty ? null : FluxerUniverseBar(titles: titles, width: w * 0.3, height: 5),
                        ),
                      ],
                    ),
                  ),
                  if (posters.isNotEmpty) Positioned(right: h * 0.13, top: h * 0.12, child: _Fan(posters: posters, height: h * 0.74, open: focused)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Tres carteles en abanico; con el mando o el ratón encima, se abre un poco.
class _Fan extends StatelessWidget {
  const _Fan({required this.posters, required this.height, required this.open});

  final List<String> posters;
  final double height;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final width = height * 2 / 3;
    // Del de detrás al de delante: cuánto a la izquierda y cuánto girado.
    final places = open ? const [(0.78, -15.0), (0.31, -3.0), (-0.03, 10.0)] : const [(0.62, -11.0), (0.31, -3.0), (0.0, 6.0)];
    final from = places.length - posters.length;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            // Lo primero que le toca ver, delante.
            for (final (i, poster) in posters.reversed.indexed)
              AnimatedSlide(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                offset: Offset(-places[from + i].$1, 0),
                child: AnimatedRotation(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  turns: places[from + i].$2 / 360,
                  alignment: const Alignment(0, 1.4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [BoxShadow(color: Color(0xB3000000), blurRadius: 14, offset: Offset(0, 5))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: BoundedNetworkImage(
                        imageUrl: poster,
                        minWidth: 160,
                        maxWidth: 400,
                        errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF1B2540)),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
