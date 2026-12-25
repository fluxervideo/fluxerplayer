// FluxerPlayer: lo que se ve en la pantalla de una plataforma
// (fluxer_platform_screen.dart): arriba su logo, debajo las pestañas con los
// filtros, dos filas en «Todo» y todos los títulos.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/focus/key_event_utils.dart';
import '../fluxer_strings.dart';
import '../sound/fluxer_sounds.dart';
import '../widgets/fluxer_poster_page.dart';
import 'fluxer_platform.dart';
import 'fluxer_platform_dialogs.dart';

class FluxerPlatformView extends StatefulWidget {
  const FluxerPlatformView({
    super.key,
    required this.name,
    required this.load,
    required this.imageOf,
    required this.onBack,
    required this.onHome,
    required this.onSettings,
    required this.onOpen,
    required this.onMenu,
    required this.onFavorite,
    this.favorite = false,
    this.logo,
    this.heroImage,
    this.posterWidth = 120,
    this.scale = 1,
    this.expansion = true,
    this.watchedBehavior = WatchedIndicatorBehavior.always,
  });

  final String name;
  final String? logo;
  final String? heroImage;
  final bool favorite;
  final Future<List<AggregatedItem>> Function() load;
  final String? Function(AggregatedItem item, int maxWidth) imageOf;
  final VoidCallback onBack;
  final VoidCallback onHome;
  final VoidCallback onSettings;
  final VoidCallback onFavorite;
  final ValueChanged<AggregatedItem> onOpen;
  final void Function(AggregatedItem item, VoidCallback changed) onMenu;
  final double posterWidth;
  final double scale;
  final bool expansion;
  final WatchedIndicatorBehavior watchedBehavior;

  @override
  State<FluxerPlatformView> createState() => _FluxerPlatformViewState();
}

enum _Zone { favorite, bar, rows, grid }

class _FluxerPlatformViewState extends State<FluxerPlatformView> {
  final _node = FocusNode(debugLabel: 'fluxerPlatform');
  final _backNode = FocusNode(debugLabel: 'fluxerPlatformBack');
  final _scroll = ScrollController();
  final _longPress = LongPressSelectKeyHandler();

  FluxerPlatformTitles? _titles;
  bool _failed = false;

  FluxerPlatformTab _tab = FluxerPlatformTab.all;
  FluxerPlatformSort _sort = FluxerPlatformSort.added;
  String? _genre;
  String _query = '';
  List<AggregatedItem> _items = const [];

  _Zone _zone = _Zone.bar;
  int _bar = 0;
  int _row = 0;
  final _rowCursor = [0, 0];
  int _cursor = 0;

  // De la última vez que se dibujó, para mover la pantalla con el mando.
  int _columns = 1;
  double _rowsTop = 0;
  double _rowHeight = 1;
  double _gridTop = 0;
  double _rowExtent = 1;

  FluxerStrings get _s => FluxerStrings.of(context);
  Color _ink([double alpha = 1]) => AppColorScheme.onBackground.withValues(alpha: alpha);

  List<FluxerPlatformTab> get _tabs => _titles?.tabs ?? FluxerPlatformTab.values;

  /// Las filas de «Todo»: sin filtrar ni ordenar.
  List<List<AggregatedItem>> get _rows =>
      _tab == FluxerPlatformTab.all && _genre == null && _query.isEmpty && _sort == FluxerPlatformSort.added
          ? _titles?.rows ?? const []
          : const [];

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
    _load();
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

  bool _at(_Zone zone) =>
      _zone == zone && _node.hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      _titles = FluxerPlatformTitles(await widget.load());
      _filter();
    } catch (_) {
      _failed = true;
    }
    _changed();
  }

  void _filter() {
    _cursor = 0;
    _items = _titles?.list(tab: _tab, genre: _genre, query: _query, sort: _sort) ?? const [];
  }

  void _setTab(FluxerPlatformTab tab) {
    _zone = _Zone.bar;
    _bar = _tabs.indexOf(tab);
    if (tab != _tab) {
      _tab = tab;
      if (_genre != null && !(_titles?.genres(tab).any((g) => g.$1 == _genre) ?? true)) _genre = null;
      _filter();
    }
    _changed();
  }

  // ── Filtros ─────────────────────────────────────────────────────────────────

  List<VoidCallback> get _actions => [_pickGenre, _pickSort, _pickQuery];

  Future<void> _pick(int index, Future<void> Function() ask) async {
    _zone = _Zone.bar;
    _bar = _tabs.length + index;
    _changed();
    if (_titles == null) return;
    await ask();
    if (!mounted) return;
    setState(_filter);
  }

  Future<void> _pickGenre() => _pick(0, () async {
        final l10n = AppLocalizations.of(context);
        final picked = await showFluxerOptions<String>(
          context,
          title: l10n.genres,
          selected: _genre ?? '',
          options: [
            ('', l10n.allGenres, null),
            for (final (genre, count) in _titles!.genres(_tab)) (genre, genre, count),
          ],
        );
        if (picked != null) _genre = picked.isEmpty ? null : picked;
      });

  Future<void> _pickSort() => _pick(1, () async {
        final picked = await showFluxerOptions<FluxerPlatformSort>(
          context,
          title: AppLocalizations.of(context).sortBy,
          selected: _sort,
          options: [for (final sort in FluxerPlatformSort.values) (sort, _s.platformSort(sort), null)],
        );
        _sort = picked ?? _sort;
      });

  Future<void> _pickQuery() => _pick(2, () async {
        _query = await showFluxerTextSearch(context, title: _s.searchIn(widget.name), text: _query) ?? _query;
      });

  // ── Mando ───────────────────────────────────────────────────────────────────

  void _goTo(_Zone zone) {
    if (zone != _zone) FluxerMenuSounds.moved();
    setState(() => _zone = zone);
    _reveal();
  }

  void _reveal() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final view = position.viewportDimension;
    final target = switch (_zone) {
      _Zone.favorite || _Zone.bar => 0.0,
      _Zone.rows => _rowsTop + _row * _rowHeight - (view - _rowHeight) / 2,
      _Zone.grid => _gridTop + (_cursor ~/ _columns) * _rowExtent - (view - _rowExtent) / 2,
    };
    _scroll.animateTo(
      target.clamp(0.0, position.maxScrollExtent),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  AggregatedItem? get _focusedItem => switch (_zone) {
        _Zone.rows when _row < _rows.length => _rows[_row][_rowCursor[_row]],
        _Zone.grid when _cursor < _items.length => _items[_cursor],
        _ => null,
      };

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_node.hasPrimaryFocus) {
      // En los botones de arriba.
      if (event.isActionable && event.logicalKey.isDownKey) {
        _node.requestFocus();
        _goTo(_Zone.favorite);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final item = _focusedItem;
    if (item != null) {
      final result = _longPress.handleKeyEvent(
        event,
        onTap: () => widget.onOpen(item),
        onLongPress: () => widget.onMenu(item, _changed),
      );
      if (result != KeyEventResult.ignored) return result;
    } else if (isActivateKey(event)) {
      if (_zone == _Zone.favorite) {
        widget.onFavorite();
      } else if (_bar >= _tabs.length) {
        _actions[_bar - _tabs.length]();
      } else if (_tabs[_bar] != _tab) {
        _setTab(_tabs[_bar]);
      } else {
        _enterContent();
      }
      return KeyEventResult.handled;
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    final page = key.pageDirection;
    if (!key.isDirectional && page == 0) return KeyEventResult.ignored;
    final up = key.isUpKey || page < 0;
    final down = key.isDownKey || page > 0;
    final step = key.isLeftKey ? -1 : (key.isRightKey ? 1 : 0);
    switch (_zone) {
      case _Zone.favorite:
        if (up) _backNode.requestFocus();
        if (down) _goTo(_Zone.bar);
      case _Zone.bar:
        // La pestaña se elige con OK: si cambiara al pasar, no se podría llegar
        // a los filtros desde «Todo».
        final bar = (_bar + step).clamp(0, _tabs.length + _actions.length - 1);
        if (bar != _bar) FluxerMenuSounds.moved();
        setState(() => _bar = bar);
        if (up) _goTo(_Zone.favorite);
        if (down) _enterContent();
      case _Zone.rows:
        if (step != 0) {
          final next = (_rowCursor[_row] + step).clamp(0, _rows[_row].length - 1);
          if (next != _rowCursor[_row]) FluxerMenuSounds.moved();
          setState(() => _rowCursor[_row] = next);
        } else if (up) {
          if (_row == 0) {
            _goTo(_Zone.bar);
          } else {
            _row--;
            FluxerMenuSounds.moved();
            _goTo(_Zone.rows);
          }
        } else if (down) {
          if (_row < _rows.length - 1) {
            _row++;
            FluxerMenuSounds.moved();
            _goTo(_Zone.rows);
          } else if (_items.isNotEmpty) {
            _goTo(_Zone.grid);
          }
        }
      case _Zone.grid:
        _moveInGrid(key, page);
    }
    return KeyEventResult.handled;
  }

  void _enterContent() {
    if (_rows.isNotEmpty) {
      _row = 0;
      _goTo(_Zone.rows);
    } else if (_items.isNotEmpty) {
      _goTo(_Zone.grid);
    } else if (_failed) {
      _load();
    }
  }

  void _moveInGrid(LogicalKeyboardKey key, int page) {
    final column = _cursor % _columns;
    var next = _cursor;
    if (key.isLeftKey && column > 0) next--;
    if (key.isRightKey && column < _columns - 1) next++;
    if (key.isUpKey) next -= _columns;
    if (key.isDownKey) next += _columns;
    if (page != 0) next += page * _columns * 2;
    if (next < 0) {
      _row = math.max(0, _rows.length - 1);
      return _goTo(_rows.isEmpty ? _Zone.bar : _Zone.rows);
    }
    if (next >= _items.length) {
      // A la última fila si está a medias; en ella, quieto.
      if (_cursor ~/ _columns == (_items.length - 1) ~/ _columns) return;
      next = _items.length - 1;
    }
    if (next != _cursor) FluxerMenuSounds.moved();
    _cursor = next;
    _goTo(_Zone.grid);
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
    // Sin imagen no hace falta tanto sitio arriba.
    final hero = safeTop +
        (wide ? 250 * s : (widget.heroImage == null ? 178.0 : math.min(270.0, box.maxWidth * 0.66)));
    final bar = wide ? 64 * s : 104.0;
    final heading = wide ? 52 * s : 44.0;
    final grid = FluxerPosterGrid.of(
      context,
      room: box.maxWidth - side * 2,
      posterWidth: widget.posterWidth,
      minSpacing: wide ? 18 * s : 12,
      expansion: widget.expansion,
    );
    final rows = _rows;
    final titles = _titles;
    final strip = grid.headroom + grid.cardHeight + 8;
    _columns = grid.columns;
    _rowsTop = hero + bar;
    _rowHeight = heading + strip;
    _gridTop = _rowsTop + rows.length * _rowHeight + heading;
    _rowExtent = grid.rowExtent;
    final empty = _failed || (titles != null && _items.isEmpty);
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: hero, child: _hero(s, side, safeTop, wide: wide))),
        SliverToBoxAdapter(child: SizedBox(height: bar, child: _barOf(s, side, wide: wide))),
        for (final (r, items) in rows.indexed) ...[
          _heading(r == 0 ? _s.topRatedIn(widget.name) : _s.recentlyAdded, heading, side, s, wide: wide),
          SliverToBoxAdapter(
            child: SizedBox(
              height: strip,
              child: FluxerStrip(
                key: ValueKey('row-$r'),
                count: items.length,
                index: _rowCursor[r],
                side: side,
                gap: grid.spacing,
                top: grid.headroom,
                builder: (i) => SizedBox(
                  width: grid.cardWidth,
                  height: grid.cardHeight,
                  child: _card(
                    items[i],
                    grid,
                    focused: _at(_Zone.rows) && _row == r && _rowCursor[r] == i,
                    onPicked: () {
                      _zone = _Zone.rows;
                      _row = r;
                      _rowCursor[r] = i;
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
        if (titles == null && !_failed)
          const SliverToBoxAdapter(child: SizedBox.shrink())
        else if (!empty)
          _heading(rows.isEmpty ? _s.titlesCount(_items.length) : _s.allTitles, heading, side, s, wide: wide),
        if (empty)
          _message(s, side)
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, grid.headroom, side, 40 + MediaQuery.paddingOf(context).bottom),
            sliver: SliverGrid.builder(
              gridDelegate: grid.delegate,
              itemCount: titles == null ? grid.columns * 2 : _items.length,
              itemBuilder: (context, i) => titles == null
                  ? const FluxerTitlePlaceholder()
                  : _card(
                      _items[i],
                      grid,
                      focused: _at(_Zone.grid) && i == _cursor,
                      onPicked: () {
                        _zone = _Zone.grid;
                        _cursor = i;
                      },
                    ),
            ),
          ),
      ],
    );
  }

  Widget _card(AggregatedItem item, FluxerPosterGrid grid, {required bool focused, required VoidCallback onPicked}) =>
      FluxerTitleCard(
        item: item,
        width: grid.cardWidth,
        imageUrl: widget.imageOf(item, grid.imageWidth),
        focused: focused,
        expansion: widget.expansion,
        watchedBehavior: widget.watchedBehavior,
        onMenu: () => widget.onMenu(item, _changed),
        onTap: () {
          // Al volver, el mando sigue en él.
          onPicked();
          widget.onOpen(item);
        },
      );

  Widget _heading(String text, double height, double side, double s, {required bool wide}) => SliverToBoxAdapter(
        child: Container(
          height: height,
          // Sitio debajo para lo que crece el póster enfocado.
          padding: EdgeInsets.fromLTRB(side, 0, side, wide ? 12 * s : 4),
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: wide ? 20 * s : 17, fontWeight: FontWeight.w700, color: _ink()),
          ),
        ),
      );

  Widget _message(double s, double side) => SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40 * s, horizontal: side),
          child: Column(
            spacing: 12,
            children: [
              Text(
                _failed ? _s.topicTitlesFailed : (_titles!.all.isEmpty ? _s.noTopicTitles : _s.nothingWithFilters),
                textAlign: TextAlign.center,
                style: TextStyle(color: _ink(0.75)),
              ),
              if (_failed) ExcludeFocus(child: FilledButton(onPressed: _load, child: Text(_s.retry))),
            ],
          ),
        ),
      );

  Widget _hero(double s, double side, double safeTop, {required bool wide}) {
    final l10n = AppLocalizations.of(context);
    final logo = widget.logo;
    final count = _titles?.all.length;
    final name = Text(
      widget.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: wide ? 46 * s : 34, height: 1.1, fontWeight: FontWeight.w800, color: _ink()),
    );
    final onFavorite = _at(_Zone.favorite);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (widget.heroImage != null) FluxerHeroImage(url: widget.heroImage, wide: wide),
        Positioned(
          left: side - 8,
          right: side,
          top: safeTop + (wide ? 16 * s : 8),
          child: Row(
            spacing: 4 * s,
            children: [
              for (final (icon, tooltip, onTap, node) in [
                (Icons.arrow_back, _s.back, widget.onBack, _backNode),
                (Icons.home, l10n.home, widget.onHome, null),
                (Icons.settings, l10n.displaySettings, widget.onSettings, null),
              ])
                FocusableToolbarButton(
                  icon: icon,
                  size: 42 * s,
                  iconSize: 24 * s,
                  focusNode: node,
                  tooltip: tooltip,
                  onTap: onTap,
                ),
              SizedBox(width: 4 * s),
              Flexible(
                child: Text(
                  _s.platforms,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: wide ? 22 * s : 20, fontWeight: FontWeight.w300, color: _ink()),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: side,
          right: side,
          bottom: 12 * s,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10 * s,
            children: [
              if (logo == null)
                name
              else
                SizedBox(
                  height: wide ? 84 * s : 58,
                  width: wide ? 340 * s : 220,
                  child: BoundedNetworkImage(
                    imageUrl: logo,
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomLeft,
                    errorBuilder: (_, _, _) => Align(alignment: Alignment.bottomLeft, child: name),
                  ),
                ),
              Row(
                spacing: 12 * s,
                children: [
                  if (count != null)
                    Text(
                      _s.titlesCount(count),
                      style: TextStyle(fontSize: wide ? 17 * s : 14.5, color: _ink(0.82)),
                    ),
                  FluxerTappable(
                    label: l10n.favorite,
                    selected: widget.favorite,
                    focused: onFavorite,
                    onTap: widget.onFavorite,
                    child: Container(
                      padding: EdgeInsets.all(7 * s),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: onFavorite ? _ink() : Colors.transparent, width: 2),
                        boxShadow: fluxerGlow(onFavorite),
                      ),
                      child: Icon(
                        widget.favorite ? Icons.favorite : Icons.favorite_border,
                        size: wide ? 24 * s : 22,
                        color: widget.favorite ? AppColorScheme.accent : _ink(0.85),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _barOf(double s, double side, {required bool wide}) {
    final l10n = AppLocalizations.of(context);
    final height = wide ? 42 * s : 40.0;
    final focused = _at(_Zone.bar);
    final tabs = [
      for (final (i, tab) in _tabs.indexed)
        _Tab(
          label: _s.platformTab(tab),
          height: height,
          selected: tab == _tab,
          focused: focused && i == _bar,
          onTap: () => _setTab(tab),
        ),
    ];
    final first = _tabs.length;
    final actions = [
      _Filter(
        label: _genre ?? l10n.genres,
        icon: Icons.keyboard_arrow_down_rounded,
        height: height,
        active: _genre != null,
        focused: focused && _bar == first,
        onTap: _pickGenre,
      ),
      _Filter(
        label: _sort == FluxerPlatformSort.added ? _s.sort : _s.platformSort(_sort),
        icon: Icons.keyboard_arrow_down_rounded,
        height: height,
        active: _sort != FluxerPlatformSort.added,
        focused: focused && _bar == first + 1,
        onTap: _pickSort,
      ),
      _Filter(
        label: _query.isEmpty ? null : '«$_query»',
        semantics: l10n.search,
        icon: Icons.search_rounded,
        height: height,
        active: _query.isNotEmpty,
        focused: focused && _bar == first + 2,
        onTap: _pickQuery,
      ),
    ];
    if (!wide) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          for (final (row, offset, gap) in [(tabs, 0, 22.0), (actions, first, 8.0)])
            SizedBox(
              height: height,
              child: FluxerStrip(
                count: row.length,
                index: (_bar - offset).clamp(0, row.length - 1),
                side: side,
                gap: gap,
                builder: (i) => row[i],
              ),
            ),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: Row(
        spacing: 10 * s,
        children: [
          Expanded(child: Row(spacing: 30 * s, children: tabs)),
          ...actions,
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.height, required this.selected, required this.focused, required this.onTap});

  final String label;
  final double height;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FluxerTappable(
        label: label,
        selected: selected,
        focused: focused,
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 3,
                color: focused
                    ? AppColorScheme.onBackground
                    : selected
                    ? AppColorScheme.accent
                    : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: height * 0.42,
              height: 1.2,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: AppColorScheme.onBackground.withValues(alpha: selected || focused ? 1 : 0.7),
            ),
          ),
        ),
      );
}

class _Filter extends StatelessWidget {
  const _Filter({
    required this.label,
    required this.icon,
    required this.height,
    required this.active,
    required this.focused,
    required this.onTap,
    this.semantics,
  });

  final String? label;
  final String? semantics;
  final IconData icon;
  final double height;
  final bool active;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColorScheme.onAccent : AppColorScheme.onButtonNormal;
    return FluxerTappable(
      label: semantics ?? label ?? '',
      selected: active,
      focused: focused,
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height * 0.3),
        decoration: BoxDecoration(
          color: active ? AppColorScheme.accent : AppColorScheme.buttonNormal.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(height * 0.28),
          border: Border.all(
            color: AppColorScheme.onBackground.withValues(alpha: focused ? 1 : (active ? 0 : 0.2)),
            width: focused ? 2 : 1,
          ),
          boxShadow: fluxerGlow(focused),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: height * 0.1,
          children: [
            if (label != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: height * 4),
                child: Text(
                  label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: height * 0.36, height: 1.2, fontWeight: FontWeight.w600, color: fg),
                ),
              ),
            Icon(icon, size: height * 0.52, color: fg),
          ],
        ),
      ),
    );
  }
}
