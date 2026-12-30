// FluxerPlayer: lo que se ve en la página de un universo: arriba su imagen,
// qué es y cuánto lleva visto; debajo, los apartados, los filtros y buscar, y
// los títulos repartidos por apartados con su nombre.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/focus/key_event_utils.dart';
import '../fluxer_strings.dart';
import '../platforms/fluxer_platform_dialogs.dart';
import '../sound/fluxer_sounds.dart';
import '../widgets/fluxer_poster_page.dart';
import 'fluxer_universes.dart';

class FluxerUniverseView extends StatefulWidget {
  const FluxerUniverseView({
    super.key,
    required this.universe,
    required this.titles,
    required this.imageOf,
    required this.onBack,
    required this.onSettings,
    required this.onOpen,
    required this.onMenu,
    this.title,
    this.searching = false,
    this.posterWidth = 120,
    this.scale = 1,
    this.expansion = true,
    this.watchedBehavior = WatchedIndicatorBehavior.always,
  });

  final FluxerUniverse universe;
  final FluxerUniverseTitles titles;
  final String? Function(AggregatedItem item, int maxWidth) imageOf;
  final VoidCallback onBack;
  final VoidCallback onSettings;
  final ValueChanged<AggregatedItem> onOpen;
  final void Function(AggregatedItem item, VoidCallback changed) onMenu;
  /// Otro nombre que el del universo.
  final String? title;

  /// Se entra con el buscador abierto.
  final bool searching;
  final double posterWidth;
  final double scale;
  final bool expansion;
  final WatchedIndicatorBehavior watchedBehavior;

  @override
  State<FluxerUniverseView> createState() => _FluxerUniverseViewState();
}

/// Una fila de la cuadrícula: su apartado, el primero, cuántos y a qué altura.
typedef _Row = ({int section, int start, int count, double top});

class _FluxerUniverseViewState extends State<FluxerUniverseView> {
  final _node = FocusNode(debugLabel: 'fluxerUniverse');
  final _backNode = FocusNode(debugLabel: 'fluxerUniverseBack');
  final _scroll = ScrollController();
  final _longPress = LongPressSelectKeyHandler();

  FluxerUniverseKind? _kind;
  FluxerUniverseStatus _status = FluxerUniverseStatus.all;
  FluxerUniverseSort _sort = FluxerUniverseSort.release;
  String _query = '';
  late List<(FluxerUniverseKind, List<AggregatedItem>)> _sections;

  /// ¿El mando está en los títulos, o en la barra?
  bool _inGrid = false;
  int _bar = 0;
  int _section = 0;
  int _cursor = 0;

  // De la última vez que se dibujó, para mover la pantalla con el mando.
  List<_Row> _rows = const [];
  int _columns = 1;
  double _rowExtent = 1;

  FluxerStrings get _s => FluxerStrings.of(context);
  Color _ink([double alpha = 1]) => AppColorScheme.onBackground.withValues(alpha: alpha);

  /// «Todo» y los apartados que tienen algo; con uno solo sobran.
  List<FluxerUniverseKind?> get _tabs => widget.titles.kinds.length < 2 ? const [] : [null, ...widget.titles.kinds];
  List<VoidCallback> get _actions => [_pickStatus, _pickSort, _pickQuery];

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
    _filter();
    if (widget.searching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickQuery();
      });
    }
  }

  @override
  void didUpdateWidget(FluxerUniverseView old) {
    super.didUpdateWidget(old);
    if (old.titles == widget.titles) return;
    // Al volver de una ficha, el mando sigue donde estaba.
    final (section, cursor) = (_section, _cursor);
    if (_kind != null && !widget.titles.kinds.contains(_kind)) _kind = null;
    _bar = _bar.clamp(0, _tabs.length + _actions.length - 1);
    _filter();
    if (section < _sections.length) {
      _section = section;
      _cursor = cursor.clamp(0, _sections[section].$2.length - 1);
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    _longPress.dispose();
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

  void _filter() {
    _sections = widget.titles.sections(kind: _kind, status: _status, sort: _sort, query: _query);
    _section = 0;
    _cursor = 0;
    if (_sections.isEmpty) _inGrid = false;
  }

  // ── Filtros ─────────────────────────────────────────────────────────────────

  void _setKind(FluxerUniverseKind? kind) {
    _inGrid = false;
    _bar = _tabs.indexOf(kind);
    if (kind != _kind) {
      _kind = kind;
      _filter();
    }
    _changed();
  }

  Future<void> _pick(int index, Future<void> Function() ask) async {
    _inGrid = false;
    _bar = _tabs.length + index;
    _changed();
    await ask();
    if (mounted) setState(_filter);
  }

  Future<void> _pickStatus() => _pick(0, () async {
        final picked = await showFluxerOptions<FluxerUniverseStatus>(
          context,
          title: AppLocalizations.of(context).filters,
          selected: _status,
          options: [
            for (final status in FluxerUniverseStatus.values)
              (
                status,
                _s.universeStatus(status),
                widget.titles.sections(kind: _kind, status: status).fold<int>(0, (n, section) => n + section.$2.length),
              ),
          ],
        );
        _status = picked ?? _status;
      });

  Future<void> _pickSort() => _pick(1, () async {
        final picked = await showFluxerOptions<FluxerUniverseSort>(
          context,
          title: AppLocalizations.of(context).sortBy,
          selected: _sort,
          options: [for (final sort in FluxerUniverseSort.values) (sort, _s.universeSort(sort), null)],
        );
        _sort = picked ?? _sort;
      });

  Future<void> _pickQuery() => _pick(2, () async {
        _query = await showFluxerTextSearch(context, title: _s.searchIn(widget.universe.name), text: _query) ?? _query;
      });

  void _clear() => setState(() {
        _kind = null;
        _status = FluxerUniverseStatus.all;
        _query = '';
        _bar = 0;
        _filter();
      });

  // ── Mando ───────────────────────────────────────────────────────────────────

  int get _row => _rows.indexWhere((r) => r.section == _section && _cursor >= r.start && _cursor < r.start + r.count);

  /// Si lo último lo ha elegido el ratón, nada se desplaza.
  bool _byMouse = false;

  /// Con el ratón encima, como si se llegara con el mando.
  void _hover({int? bar, int section = 0, int cursor = 0}) {
    if (!_node.hasPrimaryFocus) _node.requestFocus();
    final grid = bar == null;
    if (grid ? _inGrid && section == _section && cursor == _cursor : !_inGrid && bar == _bar) return;
    setState(() {
      _byMouse = true;
      _inGrid = grid;
      if (grid) {
        _section = section;
        _cursor = cursor;
      } else {
        _bar = bar;
      }
    });
  }

  void _goTo({required bool grid}) {
    if (grid != _inGrid) FluxerMenuSounds.moved();
    setState(() => _inGrid = grid);
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final row = _row;
    final target = !grid || row < 0 ? 0.0 : _rows[row].top - (position.viewportDimension - _rowExtent) / 2;
    _scroll.animateTo(
      target.clamp(0.0, position.maxScrollExtent),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    _byMouse = false;
    if (!_node.hasPrimaryFocus) {
      // En los botones de arriba.
      if (event.isActionable && event.logicalKey.isDownKey) {
        _node.requestFocus();
        _goTo(grid: false);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_inGrid) {
      final item = _sections[_section].$2[_cursor];
      final result = _longPress.handleKeyEvent(
        event,
        onTap: () => widget.onOpen(item),
        onLongPress: () => widget.onMenu(item, _changed),
      );
      if (result != KeyEventResult.ignored) return result;
    } else if (isActivateKey(event)) {
      if (_bar >= _tabs.length) {
        _actions[_bar - _tabs.length]();
      } else if (_tabs[_bar] != _kind) {
        _setKind(_tabs[_bar]);
      } else {
        _enterGrid();
      }
      return KeyEventResult.handled;
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    final page = key.pageDirection;
    if (!key.isDirectional && page == 0) return KeyEventResult.ignored;
    final step = key.isLeftKey ? -1 : (key.isRightKey ? 1 : 0);
    if (_inGrid) {
      _moveInGrid(step, page != 0 ? page * 2 : (key.isUpKey ? -1 : (key.isDownKey ? 1 : 0)));
      return KeyEventResult.handled;
    }
    final bar = (_bar + step).clamp(0, _tabs.length + _actions.length - 1);
    if (bar != _bar) FluxerMenuSounds.moved();
    setState(() => _bar = bar);
    if (key.isUpKey || page < 0) _backNode.requestFocus();
    if (key.isDownKey || page > 0) _enterGrid();
    return KeyEventResult.handled;
  }

  void _enterGrid() {
    if (_sections.isNotEmpty) {
      _goTo(grid: true);
    } else {
      _clear();
    }
  }

  void _moveInGrid(int step, int rows) {
    final row = _row;
    if (row < 0) return;
    final now = _rows[row];
    final column = _cursor - now.start;
    if (step != 0) {
      final next = (column + step).clamp(0, now.count - 1);
      if (next == column) return;
      _cursor = now.start + next;
    } else {
      if (row + rows < 0) return _goTo(grid: false);
      final target = _rows[(row + rows).clamp(0, _rows.length - 1)];
      if (target == now) return;
      _section = target.section;
      _cursor = target.start + math.min(column, target.count - 1);
    }
    FluxerMenuSounds.moved();
    _goTo(grid: true);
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
    final s = wide ? (math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.72, 1.6) * widget.scale) : 1.0;
    final side = wide ? 52 * s : 16.0;
    final safeTop = MediaQuery.paddingOf(context).top;
    final hero = safeTop + (wide ? 290 * s : math.max(290.0, math.min(320.0, box.maxWidth * 0.8)));
    final bar = _tabs.isEmpty ? (wide ? 64 * s : 56.0) : (wide ? 118 * s : 104.0);
    final heading = wide ? 62 * s : 48.0;
    final grid = FluxerPosterGrid.of(
      context,
      room: box.maxWidth - side * 2,
      posterWidth: widget.posterWidth,
      minSpacing: wide ? 18 * s : 12,
      expansion: widget.expansion,
    );
    _columns = grid.columns;
    _rowExtent = grid.rowExtent;
    final rows = <_Row>[];
    var top = hero + bar;
    for (final (i, (_, items)) in _sections.indexed) {
      top += heading + grid.headroom;
      for (var start = 0; start < items.length; start += _columns) {
        rows.add((section: i, start: start, count: math.min(_columns, items.length - start), top: top));
        top += _rowExtent;
      }
    }
    _rows = rows;
    final focused = _inGrid && _byRemote;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: hero, child: _hero(s, side, safeTop, wide: wide))),
        SliverToBoxAdapter(child: SizedBox(height: bar, child: _barOf(s, side, wide: wide))),
        if (_sections.isEmpty) _empty(s, side),
        for (final (i, (kind, items)) in _sections.indexed) ...[
          _heading(_s.universeKind(kind), items.length, heading, side, s, wide: wide),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, grid.headroom, side, grid.spacing),
            sliver: SliverGrid.builder(
              gridDelegate: grid.delegate,
              itemCount: items.length,
              itemBuilder: (context, j) => FluxerTitleCard(
                item: items[j],
                width: grid.cardWidth,
                imageUrl: widget.imageOf(items[j], grid.imageWidth),
                focused: focused && _section == i && _cursor == j,
                expansion: widget.expansion,
                watchedBehavior: widget.watchedBehavior,
                onMenu: () => widget.onMenu(items[j], _changed),
                onHover: () => _hover(section: i, cursor: j),
                onTap: () {
                  // Al volver, el mando sigue en él.
                  _inGrid = true;
                  _section = i;
                  _cursor = j;
                  widget.onOpen(items[j]);
                },
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(child: SizedBox(height: 40 + MediaQuery.paddingOf(context).bottom)),
      ],
    );
  }

  Widget _heading(String text, int count, double height, double side, double s, {required bool wide}) => SliverToBoxAdapter(
        child: Container(
          height: height,
          // Sitio debajo para lo que crece el póster enfocado.
          padding: EdgeInsets.fromLTRB(side, 0, side, wide ? 18 * s : 6),
          alignment: Alignment.bottomLeft,
          child: Text.rich(
            TextSpan(
              text: text,
              children: [
                TextSpan(text: '  $count', style: TextStyle(fontWeight: FontWeight.w500, color: _ink(0.6))),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: wide ? 22 * s : 18, fontWeight: FontWeight.w700, color: _ink()),
          ),
        ),
      );

  Widget _empty(double s, double side) => SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40 * s, horizontal: side),
          child: Column(
            spacing: 12,
            children: [
              Text(
                widget.titles.all.isEmpty ? _s.noTopicTitles : _s.nothingWithFilters,
                textAlign: TextAlign.center,
                style: TextStyle(color: _ink(0.75)),
              ),
              if (widget.titles.all.isNotEmpty)
                ExcludeFocus(child: FilledButton(onPressed: _clear, child: Text(AppLocalizations.of(context).clear))),
            ],
          ),
        ),
      );

  Widget _hero(double s, double side, double safeTop, {required bool wide}) {
    final universe = widget.universe;
    final total = widget.titles.all.length;
    final watched = widget.titles.watched;
    final small = TextStyle(fontSize: wide ? 16 * s : 14, height: 1.35, color: _ink(0.85));
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        FluxerHeroImage(url: universe.heroImage, wide: wide),
        Positioned(
          left: side - 8,
          right: side,
          top: safeTop + (wide ? 16 * s : 8),
          child: Row(
            spacing: 4 * s,
            children: [
              for (final (icon, tooltip, onTap, node) in [
                (Icons.arrow_back, _s.back, widget.onBack, _backNode),
                (Icons.settings, AppLocalizations.of(context).displaySettings, widget.onSettings, null),
              ])
                FocusableToolbarButton(
                  icon: icon,
                  size: 42 * s,
                  iconSize: 24 * s,
                  focusNode: node,
                  tooltip: tooltip,
                  onTap: onTap,
                ),
            ],
          ),
        ),
        Positioned(
          left: side,
          right: wide ? null : side,
          width: wide ? MediaQuery.sizeOf(context).width * 0.5 : null,
          bottom: 10 * s,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6 * s,
            children: [
              Text(
                widget.title ?? universe.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: wide ? 42 * s : 30, height: 1.12, fontWeight: FontWeight.w800, color: _ink()),
              ),
              if (universe.description.isNotEmpty)
                Text(universe.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: small),
              if (total > 0) ...[
                Text(
                  _s.universeWatched(watched, total),
                  style: small.copyWith(fontWeight: FontWeight.w700, color: _ink()),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 300 * s),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: watched / total,
                      minHeight: 6 * s,
                      color: AppColorScheme.accent,
                      backgroundColor: _ink(0.18),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _barOf(double s, double side, {required bool wide}) {
    final height = wide ? 42 * s : 40.0;
    final focused = !_inGrid && _byRemote;
    final first = _tabs.length;
    final tabs = [
      for (final (i, kind) in _tabs.indexed)
        FluxerPageTab(
          label: '${_s.universeKind(kind)} (${widget.titles.count(kind)})',
          height: height,
          selected: kind == _kind,
          focused: focused && i == _bar,
          onTap: () => _setKind(kind),
          onHover: () => _hover(bar: i),
        ),
    ];
    final actions = [
      FluxerPageFilter(
        label: _status == FluxerUniverseStatus.all ? AppLocalizations.of(context).filters : _s.universeStatus(_status),
        icon: Icons.keyboard_arrow_down_rounded,
        height: height,
        active: _status != FluxerUniverseStatus.all,
        focused: focused && _bar == first,
        onTap: _pickStatus,
        onHover: () => _hover(bar: first),
      ),
      FluxerPageFilter(
        label: _sort == FluxerUniverseSort.release ? _s.sort : _s.universeSort(_sort),
        icon: Icons.keyboard_arrow_down_rounded,
        height: height,
        active: _sort != FluxerUniverseSort.release,
        focused: focused && _bar == first + 1,
        onTap: _pickSort,
        onHover: () => _hover(bar: first + 1),
      ),
      FluxerPageFilter(
        label: _query.isEmpty ? AppLocalizations.of(context).search : '«$_query»',
        icon: Icons.search_rounded,
        height: height,
        active: _query.isNotEmpty,
        focused: focused && _bar == first + 2,
        onTap: _pickQuery,
        onHover: () => _hover(bar: first + 2),
      ),
    ];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8 * s,
      children: [
        for (final (row, offset, gap) in [if (tabs.isNotEmpty) (tabs, 0, wide ? 30 * s : 22.0), (actions, first, 10 * s)])
          SizedBox(
            height: height,
            child: FluxerStrip(
              count: row.length,
              index: (_bar - offset).clamp(0, row.length - 1),
              side: side,
              gap: gap,
              follow: !_byMouse,
              builder: (i) => row[i],
            ),
          ),
      ],
    );
  }
}
