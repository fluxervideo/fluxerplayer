// FluxerPlayer: lo que se ve en «Temáticas» (fluxer_topics_screen.dart):
// arriba el grupo elegido, debajo los grupos, sus subgrupos, sus años si va
// por años, y los títulos.

import 'dart:async';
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
import 'fluxer_topics.dart';

class FluxerTopicsView extends StatefulWidget {
  const FluxerTopicsView({
    super.key,
    required this.topics,
    required this.loadTitles,
    required this.loadItems,
    required this.imageOf,
    required this.backdropOf,
    required this.onHome,
    required this.onSettings,
    required this.onOpen,
    required this.onMenu,
    this.initialTopic,
    this.posterWidth = 120,
    this.scale = 1,
    this.expansion = true,
    this.watchedBehavior = WatchedIndicatorBehavior.always,
  });

  final List<FluxerTopic> topics;

  /// El id de la que sale elegida; si no está, la primera.
  final int? initialTopic;
  final Future<List<Map<String, dynamic>>?> Function(FluxerSubtopic subtopic) loadTitles;
  final Future<List<AggregatedItem>> Function(List<Map<String, dynamic>> titles) loadItems;
  final String? Function(AggregatedItem item, int maxWidth) imageOf;
  final String? Function(AggregatedItem item) backdropOf;
  final VoidCallback onHome;
  final VoidCallback onSettings;
  final ValueChanged<AggregatedItem> onOpen;
  final void Function(AggregatedItem item, VoidCallback changed) onMenu;
  final double posterWidth;
  final double scale;
  final bool expansion;
  final WatchedIndicatorBehavior watchedBehavior;

  /// Los títulos se piden al servidor de tantos en tantos.
  static const batch = 60;

  /// Pasando con el mando, lo que se espera antes de pedir los títulos.
  static const settle = Duration(milliseconds: 350);

  @override
  State<FluxerTopicsView> createState() => _FluxerTopicsViewState();
}

enum _Zone { topics, subtopics, years, grid }

/// Lo cargado de un subgrupo.
class _Titles {
  _Titles(this.pending);

  /// Los que faltan por pedir al servidor.
  List<Map<String, dynamic>> pending;
  final items = <AggregatedItem>[];
  bool failed = false;
  bool loading = false;
}

class _FluxerTopicsViewState extends State<FluxerTopicsView> {
  final _node = FocusNode(debugLabel: 'fluxerTopics');
  final _homeNode = FocusNode(debugLabel: 'fluxerTopicsHome');
  final _scroll = ScrollController();
  final _longPress = LongPressSelectKeyHandler();

  late int _topic = math.max(0, widget.topics.indexWhere((topic) => topic.id == widget.initialTopic));
  int _subtopic = 0;
  int _year = 0;
  int _cursor = 0;
  _Zone _zone = _Zone.topics;

  /// Del subgrupo elegido; null mientras se lee.
  _Titles? _titles;
  final _cache = <String, _Titles>{};

  /// Lo que dio el Hub de cada subgrupo (con todos sus años).
  final _hub = <String, List<Map<String, dynamic>>>{};
  Timer? _wait;
  int _request = 0;

  // De la última vez que se dibujó, para mover la pantalla con el mando.
  int _columns = 1;
  double _gridTop = 0;
  double _rowExtent = 1;

  FluxerTopic get _current => widget.topics[_topic];
  FluxerSubtopic get _sub => _current.subtopics[_subtopic];
  List<int> get _years => _sub.years;

  /// El año elegido, si el subgrupo va por años.
  int? get _edition => _years.isEmpty ? null : _years[_year.clamp(0, _years.length - 1)];
  String get _key => _edition == null ? _sub.path : '${_sub.path}@$_edition';
  List<AggregatedItem> get _items => _titles?.items ?? const [];
  FluxerStrings get _s => FluxerStrings.of(context);
  Color _ink([double alpha = 1]) => AppColorScheme.onBackground.withValues(alpha: alpha);

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
    _load();
  }

  @override
  void dispose() {
    _wait?.cancel();
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    _longPress.dispose();
    _node.dispose();
    _homeNode.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onHighlightMode(FocusHighlightMode mode) => _changed();

  /// ¿Se enseña dónde está el mando?
  bool _at(_Zone zone) =>
      _zone == zone &&
      !_lit &&
      _node.hasPrimaryFocus &&
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  /// El ratón está en un grupo, subgrupo o año. Se enciende como con el mando,
  /// pero no se elige hasta pulsar: de camino a los pósteres se pasa por otros.
  bool _lit = false;

  Widget _light(Widget Function(bool hovered) builder) => FluxerHoverLight(
        onChange: (hovered) {
          if (mounted) setState(() => _lit = hovered);
        },
        builder: builder,
      );

  /// Con el ratón en un póster, como si se llegara con el mando.
  void _hover(int index) {
    if (!_node.hasPrimaryFocus) _node.requestFocus();
    if (_zone == _Zone.grid && index == _cursor) return;
    setState(() {
      _zone = _Zone.grid;
      _cursor = index;
    });
  }

  // ── Elegir y cargar ─────────────────────────────────────────────────────────

  void _selectTopic(int index, {bool wait = false}) {
    if (index < 0 || index >= widget.topics.length) return;
    _zone = _Zone.topics;
    if (index == _topic) return _changed();
    _topic = index;
    _subtopic = 0;
    _year = 0;
    _pick(wait: wait);
  }

  void _selectSubtopic(int index, {bool wait = false}) {
    if (index < 0 || index >= _current.subtopics.length) return;
    _zone = _Zone.subtopics;
    if (index == _subtopic) return _changed();
    _subtopic = index;
    _year = 0;
    _pick(wait: wait);
  }

  void _selectYear(int index, {bool wait = false}) {
    if (index < 0 || index >= _years.length) return;
    _zone = _Zone.years;
    if (index == _year) return _changed();
    _year = index;
    _pick(wait: wait);
  }

  void _pick({required bool wait}) {
    FluxerMenuSounds.moved();
    _wait?.cancel();
    _request++;
    _cursor = 0;
    setState(() => _titles = _cache[_key]);
    if (_titles != null) return _fillScreen();
    if (wait) {
      _wait = Timer(FluxerTopicsView.settle, _load);
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    final sub = _sub;
    final edition = _edition;
    final key = _key;
    final loaded = _Titles(const []);
    try {
      final titles = _hub[sub.path] ?? await widget.loadTitles(sub);
      if (titles != null) _hub[sub.path] = titles;
      loaded.failed = titles == null;
      loaded.pending = [
        for (final title in titles ?? const <Map<String, dynamic>>[])
          if (edition == null || (title['edition'] as num?)?.toInt() == edition) title,
      ];
      if (request == _request) await _take(loaded);
    } catch (_) {
      loaded.failed = true;
    }
    if (!mounted || request != _request) return;
    if (!loaded.failed) _cache[key] = loaded;
    setState(() => _titles = loaded);
    _fillScreen();
  }

  void _retry() {
    setState(() => _titles = null);
    _load();
  }

  /// Los siguientes que se pueden ver, si queda alguno.
  Future<void> _take(_Titles titles) async {
    while (titles.pending.isNotEmpty) {
      final next = titles.pending.take(FluxerTopicsView.batch).toList();
      final items = await widget.loadItems(next);
      titles.pending = titles.pending.sublist(next.length);
      titles.items.addAll(items);
      if (items.isNotEmpty) return;
    }
  }

  Future<void> _loadMore() async {
    final titles = _titles;
    if (titles == null || titles.pending.isEmpty || titles.loading) return;
    titles.loading = true;
    try {
      await _take(titles);
    } catch (_) {
      // Se vuelve a intentar al seguir bajando.
      return;
    } finally {
      titles.loading = false;
    }
    if (!mounted || titles != _titles) return;
    _changed();
    _fillScreen();
  }

  /// Pide más si lo que hay no llena la pantalla.
  void _fillScreen() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients && _scroll.position.extentAfter < 900) _loadMore();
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
      _Zone.topics => 0.0,
      // En pantallas bajas, que se vean los títulos de debajo.
      _Zone.subtopics || _Zone.years => math.max(0.0, _gridTop - view * 0.7),
      _Zone.grid => _gridTop + (_cursor ~/ _columns) * _rowExtent - (view - _rowExtent) / 2,
    };
    _scroll.animateTo(
      target.clamp(0.0, position.maxScrollExtent),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    _lit = false;
    if (!_node.hasPrimaryFocus) {
      // En los botones de arriba.
      if (event.isActionable && event.logicalKey.isDownKey) {
        _node.requestFocus();
        _goTo(_Zone.topics);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_zone == _Zone.grid && _cursor < _items.length) {
      final item = _items[_cursor];
      final result = _longPress.handleKeyEvent(
        event,
        onTap: () => widget.onOpen(item),
        onLongPress: () => widget.onMenu(item, _changed),
      );
      if (result != KeyEventResult.ignored) return result;
    } else if (isActivateKey(event)) {
      if (_zone == _Zone.topics) {
        _goTo(_Zone.subtopics);
      } else if (_zone == _Zone.subtopics && _years.isNotEmpty) {
        _goTo(_Zone.years);
      } else {
        _enterGrid();
      }
      return KeyEventResult.handled;
    }
    if (!event.isActionable) return KeyEventResult.ignored;
    final page = key.pageDirection;
    if (!key.isDirectional && page == 0) return KeyEventResult.ignored;
    switch (_zone) {
      case _Zone.topics:
        if (key.isLeftKey) _selectTopic(_topic - 1, wait: true);
        if (key.isRightKey) _selectTopic(_topic + 1, wait: true);
        if (key.isUpKey) _homeNode.requestFocus();
        if (key.isDownKey || page > 0) _goTo(_Zone.subtopics);
      case _Zone.subtopics:
        if (key.isLeftKey) _selectSubtopic(_subtopic - 1, wait: true);
        if (key.isRightKey) _selectSubtopic(_subtopic + 1, wait: true);
        if (key.isUpKey || page < 0) _goTo(_Zone.topics);
        if (key.isDownKey || page > 0) _years.isEmpty ? _enterGrid() : _goTo(_Zone.years);
      case _Zone.years:
        if (key.isLeftKey) _selectYear(_year - 1, wait: true);
        if (key.isRightKey) _selectYear(_year + 1, wait: true);
        if (key.isUpKey || page < 0) _goTo(_Zone.subtopics);
        if (key.isDownKey || page > 0) _enterGrid();
      case _Zone.grid:
        _moveInGrid(key, page);
    }
    return KeyEventResult.handled;
  }

  void _enterGrid() {
    if (_items.isNotEmpty) {
      _goTo(_Zone.grid);
    } else if (_titles?.failed ?? false) {
      _retry();
    }
  }

  void _moveInGrid(LogicalKeyboardKey key, int page) {
    final count = _items.length;
    final column = _cursor % _columns;
    var next = _cursor;
    if (key.isLeftKey && column > 0) next--;
    if (key.isRightKey && column < _columns - 1) next++;
    if (key.isUpKey) next -= _columns;
    if (key.isDownKey) next += _columns;
    if (page != 0) next += page * _columns * 2;
    if (next < 0) return _goTo(_years.isEmpty ? _Zone.subtopics : _Zone.years);
    if (next >= count) {
      // A la última fila si está a medias; en ella, quieto.
      if (_cursor ~/ _columns == (count - 1) ~/ _columns) return;
      next = count - 1;
    }
    if (next != _cursor) FluxerMenuSounds.moved();
    _cursor = next;
    _goTo(_Zone.grid);
    if (count - next <= _columns * 3) _loadMore();
  }

  // ── Lo que se ve ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: RequestInitialFocus(
          targetNode: _node,
          child: Focus(
            focusNode: _node,
            onKeyEvent: _onKey,
            child: LayoutBuilder(builder: _page),
          ),
        ),
      );

  Widget _page(BuildContext context, BoxConstraints box) {
    final wide = box.maxWidth >= 700;
    final s = wide ? (math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.72, 1.6) * widget.scale) : 1.0;
    final side = wide ? 52 * s : 16.0;
    final safeTop = MediaQuery.paddingOf(context).top;
    final hero = safeTop + (wide ? 262 * s : math.min(300.0, box.maxWidth * 0.72));
    final cardWidth = wide ? 200 * s : 148.0;
    final topics = cardWidth * 9 / 16 + 24 * s;
    final chip = wide ? 44 * s : 42.0;
    final subtopics = chip + 20 * s;
    final yearChip = chip * 0.8;
    final years = _years.isEmpty ? 0.0 : yearChip + 12 * s;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 900) _loadMore();
        return false;
      },
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: hero, child: _hero(s, side, safeTop, wide: wide))),
          SliverToBoxAdapter(
            child: SizedBox(
              height: topics,
              child: FluxerStrip(
                key: const ValueKey('topics'),
                count: widget.topics.length,
                index: _topic,
                side: side,
                gap: 14 * s,
                vertical: 12 * s,
                builder: (i) => _light(
                  (hovered) => _TopicCard(
                    topic: widget.topics[i],
                    width: cardWidth,
                    selected: i == _topic,
                    focused: hovered && _lit || i == _topic && _at(_Zone.topics),
                    onTap: () => _selectTopic(i),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: subtopics,
              child: FluxerStrip(
                key: ValueKey('subtopics-${_current.id}'),
                count: _current.subtopics.length,
                index: _subtopic,
                side: side,
                gap: 10 * s,
                vertical: 10 * s,
                builder: (i) => _light(
                  (hovered) => _SubtopicChip(
                    icon: _current.subtopics[i].iconData,
                    label: _current.subtopics[i].isFeatured ? _s.featured : _current.subtopics[i].name,
                    height: chip,
                    selected: i == _subtopic,
                    focused: hovered && _lit || i == _subtopic && _at(_Zone.subtopics),
                    onTap: () => _selectSubtopic(i),
                  ),
                ),
              ),
            ),
          ),
          if (_years.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height: years,
                child: FluxerStrip(
                  key: ValueKey('years-${_sub.path}'),
                  count: _years.length,
                  index: _year,
                  side: side,
                  gap: 8 * s,
                  vertical: 2 * s,
                  builder: (i) => _light(
                    (hovered) => _SubtopicChip(
                      label: '${_years[i]}',
                      height: yearChip,
                      selected: i == _year,
                      focused: hovered && _lit || i == _year && _at(_Zone.years),
                      onTap: () => _selectYear(i),
                    ),
                  ),
                ),
              ),
            ),
          _grid(box, side, s, top: hero + topics + subtopics + years, wide: wide),
        ],
      ),
    );
  }

  Widget _hero(double s, double side, double safeTop, {required bool wide}) {
    final topic = _current;
    final first = _items.firstOrNull;
    final url = topic.heroImage ?? (first == null ? null : widget.backdropOf(first));
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        FluxerHeroImage(url: url, wide: wide),
        Positioned(
          left: side - 8,
          top: safeTop + (wide ? 16 * s : 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4 * s,
            children: [
              FocusableToolbarButton(
                icon: Icons.home,
                size: 42 * s,
                iconSize: 24 * s,
                focusNode: _homeNode,
                tooltip: AppLocalizations.of(context).home,
                onTap: widget.onHome,
              ),
              FocusableToolbarButton(
                icon: Icons.settings,
                size: 42 * s,
                iconSize: 24 * s,
                tooltip: AppLocalizations.of(context).displaySettings,
                onTap: widget.onSettings,
              ),
              SizedBox(width: 4 * s),
              Text(
                _s.topics,
                style: TextStyle(fontSize: wide ? 22 * s : 20, fontWeight: FontWeight.w300, color: _ink()),
              ),
            ],
          ),
        ),
        Positioned(
          left: side,
          right: wide ? null : side,
          bottom: 10 * s,
          width: wide ? MediaQuery.sizeOf(context).width * 0.5 : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8 * s,
            children: [
              Text(
                topic.title,
                maxLines: wide ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: wide ? 38 * s : 28,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: _ink(),
                ),
              ),
              if (topic.description.isNotEmpty)
                Text(
                  topic.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: wide ? 17 * s : 14.5, height: 1.35, color: _ink(0.82)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _grid(BoxConstraints box, double side, double s, {required double top, required bool wide}) {
    final titles = _titles;
    if (titles != null && titles.items.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40 * s, horizontal: side),
          child: Column(
            spacing: 12,
            children: [
              Text(
                titles.failed ? _s.topicTitlesFailed : _s.noTopicTitles,
                textAlign: TextAlign.center,
                style: TextStyle(color: _ink(0.75)),
              ),
              if (titles.failed)
                ExcludeFocus(child: FilledButton(onPressed: _retry, child: Text(_s.retry))),
            ],
          ),
        ),
      );
    }
    final grid = FluxerPosterGrid.of(
      context,
      room: box.maxWidth - side * 2,
      posterWidth: widget.posterWidth,
      minSpacing: wide ? 18 * s : 12,
      expansion: widget.expansion,
    );
    _columns = grid.columns;
    _gridTop = top;
    _rowExtent = grid.rowExtent;
    final inGrid = _at(_Zone.grid);
    final items = _items;
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(side, 8 + grid.headroom, side, 40 + MediaQuery.paddingOf(context).bottom),
      sliver: SliverGrid.builder(
        gridDelegate: grid.delegate,
        itemCount: titles == null ? grid.columns * 2 : items.length,
        itemBuilder: (context, i) {
          if (titles == null) return const FluxerTitlePlaceholder();
          final item = items[i];
          return FluxerTitleCard(
            item: item,
            width: grid.cardWidth,
            imageUrl: widget.imageOf(item, grid.imageWidth),
            focused: inGrid && i == _cursor,
            expansion: widget.expansion,
            watchedBehavior: widget.watchedBehavior,
            onMenu: () => widget.onMenu(item, _changed),
            onHover: () => _hover(i),
            onTap: () {
              // Al volver, el mando sigue en él.
              _cursor = i;
              _zone = _Zone.grid;
              widget.onOpen(item);
            },
          );
        },
      ),
    );
  }
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({
    required this.topic,
    required this.width,
    required this.selected,
    required this.focused,
    required this.onTap,
  });

  final FluxerTopic topic;
  final double width;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(width * 0.06);
    final image = topic.cardImage;
    final plain = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.45), AppColorScheme.background),
            Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.12), AppColorScheme.background),
          ],
        ),
      ),
      child: Align(
        alignment: const Alignment(0.85, -0.7),
        child: Icon(
          topic.subtopics.where((sub) => !sub.isFeatured).firstOrNull?.iconData ?? Icons.star_rounded,
          size: width * 0.2,
          color: AppColorScheme.onBackground.withValues(alpha: 0.35),
        ),
      ),
    );
    return FluxerTappable(
      label: topic.name,
      selected: selected,
      focused: focused,
      onTap: onTap,
      child: Container(
        width: width,
        height: width * 9 / 16,
        decoration: BoxDecoration(borderRadius: radius, boxShadow: fluxerGlow(focused)),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: focused
                ? AppColorScheme.onBackground
                : selected
                ? AppColorScheme.accent
                : AppColorScheme.onBackground.withValues(alpha: 0.12),
            width: selected ? 2.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image == null)
              plain
            else
              BoundedNetworkImage(imageUrl: image, minWidth: 200, maxWidth: 500, errorBuilder: (_, _, _) => plain),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xE6000000), Color(0x00000000)],
                  stops: [0, 0.75],
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: EdgeInsets.all(width * 0.06),
                child: Text(
                  topic.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: width * 0.085,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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

class _SubtopicChip extends StatelessWidget {
  const _SubtopicChip({
    this.icon,
    required this.label,
    required this.height,
    required this.selected,
    required this.focused,
    required this.onTap,
  });

  /// Sin icono, los años.
  final IconData? icon;
  final String label;
  final double height;
  final bool selected;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColorScheme.onAccent : AppColorScheme.onButtonNormal;
    final radius = BorderRadius.circular(height);
    return FluxerTappable(
      label: label,
      selected: selected,
      focused: focused,
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height * 0.4),
        decoration: BoxDecoration(
          color: selected ? AppColorScheme.accent : AppColorScheme.buttonNormal.withValues(alpha: 0.8),
          borderRadius: radius,
          border: Border.all(
            color: AppColorScheme.onBackground.withValues(alpha: focused ? 1 : (selected ? 0 : 0.2)),
            width: focused ? 2 : 1,
          ),
          boxShadow: fluxerGlow(focused),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: height * 0.18,
          children: [
            if (icon != null) Icon(icon, size: height * 0.45, color: fg),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(fontSize: height * 0.345, height: 1.2, fontWeight: FontWeight.w600, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}
