// FluxerPlayer: la página de un universo repartido en sagas: su fondo, su logo
// y lo que lleva visto; debajo, un cuadro por saga con su imagen, que abre la
// página de la saga. En el móvil, uno debajo de otro.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/focus/key_event_utils.dart';
import '../fluxer_strings.dart';
import '../sound/fluxer_sounds.dart';
import '../widgets/fluxer_first_screen.dart';
import '../widgets/fluxer_poster_page.dart';
import 'fluxer_universe_art.dart';
import 'fluxer_universes.dart';

class FluxerUniverseSagasView extends StatefulWidget {
  const FluxerUniverseSagasView({
    super.key,
    required this.universe,
    required this.titles,
    required this.backdropOf,
    required this.onBack,
    required this.onHome,
    required this.onAll,
    required this.onSearch,
    required this.onOpen,
    this.onMenu,
    this.scale = 1,
  });

  final FluxerUniverse universe;
  final FluxerUniverseTitles titles;
  final String? Function(Iterable<AggregatedItem> items, int maxWidth) backdropOf;
  final VoidCallback onBack;
  final VoidCallback onHome;

  /// «Ver todo» y la lupa.
  final VoidCallback onAll;
  final VoidCallback onSearch;
  final ValueChanged<FluxerUniverseTile> onOpen;

  /// Botón derecho, tecla de menú o dejar pulsado OK.
  final ValueChanged<FluxerUniverseTile>? onMenu;
  final double scale;

  @override
  State<FluxerUniverseSagasView> createState() => _FluxerUniverseSagasViewState();
}

class _FluxerUniverseSagasViewState extends State<FluxerUniverseSagasView> {
  final _node = FocusNode(debugLabel: 'fluxerUniverseSagas');
  final _tops = List.generate(4, (i) => FocusNode(debugLabel: 'fluxerUniverseTop$i'));
  late var _tiles = widget.titles.tiles(widget.universe);
  final _longPress = LongPressSelectKeyHandler();
  int _cursor = 0;

  // Para que el elegido quede a la vista, también en el móvil con mando.
  late var _keys = _makeKeys();
  List<GlobalKey> _makeKeys() => [for (final _ in _tiles) GlobalKey()];

  FluxerStrings get _s => FluxerStrings.of(context);
  Color get _bg => AppColorScheme.background;
  Color _ink([double alpha = 1]) => AppColorScheme.onBackground.withValues(alpha: alpha);

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  @override
  void didUpdateWidget(FluxerUniverseSagasView old) {
    super.didUpdateWidget(old);
    if (old.titles == widget.titles) return;
    _tiles = widget.titles.tiles(widget.universe);
    if (_keys.length != _tiles.length) _keys = _makeKeys();
    _cursor = _cursor.clamp(0, math.max(0, _tiles.length - 1));
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    _longPress.dispose();
    _node.dispose();
    for (final node in _tops) {
      node.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onHighlightMode(FocusHighlightMode mode) => _changed();

  bool get _byRemote => _node.hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  /// Los botones de arriba que hay ahora: en la primera pantalla no hay flecha.
  List<FocusNode> get _shownTops => [for (final node in _tops) if (node.context != null) node];

  void _select(int index) {
    if (index < 0 || index >= _tiles.length || index == _cursor) return;
    FluxerMenuSounds.moved();
    setState(() => _cursor = index);
    final context = _keys[index].currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic);
  }

  /// Si lo último lo ha elegido el ratón, la fila no se mueve.
  bool _byMouse = false;

  /// Con el ratón encima, como si se llegara con el mando.
  void _hover(int index) {
    if (!_node.hasPrimaryFocus) _node.requestFocus();
    if (index == _cursor) return;
    setState(() {
      _byMouse = true;
      _cursor = index;
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    _byMouse = false;
    final key = event.logicalKey;
    if (!_node.hasPrimaryFocus) {
      if (!event.isActionable || !key.isDirectional) return KeyEventResult.ignored;
      if (key.isDownKey) {
        _node.requestFocus();
      } else if (!key.isUpKey) {
        final tops = _shownTops;
        final at = tops.indexWhere((node) => node.hasFocus) + (key.isLeftKey ? -1 : 1);
        if (at >= 0 && at < tops.length) tops[at].requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (_cursor < _tiles.length) {
      final tile = _tiles[_cursor];
      final result = _longPress.handleKeyEvent(
        event,
        onTap: () => widget.onOpen(tile),
        onLongPress: () => (widget.onMenu ?? widget.onOpen)(tile),
      );
      if (result != KeyEventResult.ignored) return result;
    }
    if (!event.isActionable || !key.isDirectional) return KeyEventResult.ignored;
    if (key.isLeftKey || key.isRightKey) {
      _select(_cursor + (key.isLeftKey ? -1 : 1));
    } else if (_tall && (key.isDownKey || _cursor > 0)) {
      _select(_cursor + (key.isDownKey ? 1 : -1));
    } else if (key.isUpKey) {
      _tops[2].requestFocus();
      final context = _tops[2].context;
      if (_tall && context != null) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 200));
    }
    return KeyEventResult.handled;
  }

  bool _tall = false;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: RequestInitialFocus(
          targetNode: _node,
          child: Focus(
            focusNode: _node,
            onKeyEvent: _onKey,
            child: LayoutBuilder(
              builder: (context, box) {
                _tall = box.maxWidth < 700 || box.maxHeight > box.maxWidth * 1.15;
                return _tall ? _phone(box) : _wide(box);
              },
            ),
          ),
        ),
      );

  Widget _backdrop() => FluxerUniverseImage(
        url: widget.universe.heroImage ?? widget.backdropOf([for (final tile in _tiles) ...tile.items, ...widget.titles.all], 1920),
        maxWidth: 1920,
        alignment: const Alignment(0, -0.6),
      );

  Widget _shade(Alignment from, Alignment to, List<double> alphas, List<double> stops) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: from, end: to, colors: [for (final alpha in alphas) _bg.withValues(alpha: alpha)], stops: stops),
        ),
      );

  // ── Tele y ordenador ────────────────────────────────────────────────────────

  Widget _wide(BoxConstraints box) {
    final k = math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.5, 2.0) * widget.scale;
    final side = 44 * k;
    final safe = MediaQuery.paddingOf(context);
    final height = math.min(276 * k, box.maxHeight * 0.42);
    return Stack(
      fit: StackFit.expand,
      children: [
        _backdrop(),
        _shade(Alignment.bottomCenter, Alignment.topCenter, const [1, 0.6, 0, 0.4], const [0.04, 0.34, 0.6, 1]),
        _shade(Alignment.centerLeft, Alignment.centerRight, const [0.85, 0.5, 0], const [0, 0.34, 0.58]),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: EdgeInsets.fromLTRB(side - 8, safe.top + 16 * k, side, 0), child: _top(k)),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, 14 * k, side, 12 * k),
                child: LayoutBuilder(
                  builder: (context, room) => _header(
                    k,
                    width: box.maxWidth * 0.42,
                    logoHeight: math.min(150 * k, math.max(0, room.maxHeight - 62 * k)),
                    fontSize: 64 * k,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: height + 50 * k,
              child: FluxerStrip(
                count: _tiles.length,
                index: _cursor.clamp(0, math.max(0, _tiles.length - 1)),
                side: side,
                gap: 12 * k,
                follow: !_byMouse,
                top: 10 * k,
                vertical: 40 * k,
                builder: (i) => SizedBox(width: height * 1.05, height: height, child: _tile(i, font: 26 * k)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Móvil ───────────────────────────────────────────────────────────────────

  Widget _phone(BoxConstraints box) {
    final safe = MediaQuery.paddingOf(context);
    final image = math.min(box.maxHeight * 0.52, box.maxWidth * 1.15);
    final side = math.max(16.0, (box.maxWidth - 640) / 2);
    return Stack(
      children: [
        Positioned(left: 0, right: 0, top: 0, height: image, child: _backdrop()),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: image + 1,
          child: _shade(Alignment.bottomCenter, Alignment.topCenter, const [1, 0.55, 0.1, 0.5], const [0, 0.35, 0.65, 1]),
        ),
        Positioned.fill(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, safe.top + 8, side, 24 + safe.bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(offset: const Offset(-8, 0), child: _top(1)),
                SizedBox(height: math.max(20, image * 0.32)),
                _header(1, width: math.min(300, box.maxWidth - side * 2), logoHeight: 105, fontSize: 42),
                const SizedBox(height: 18),
                for (var i = 0; i < _tiles.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(key: _keys[i], width: double.infinity, height: 150, child: _tile(i, font: 24)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Piezas ──────────────────────────────────────────────────────────────────

  Widget _top(double k) {
    final first = fluxerFirstScreen(context);
    final l10n = AppLocalizations.of(context);
    Widget button(int i, IconData icon, String tooltip, VoidCallback onTap) => FocusableToolbarButton(
          icon: icon,
          size: 42 * k,
          iconSize: 24 * k,
          focusNode: _tops[i],
          tooltip: tooltip,
          unfocusedIconAlpha: 255,
          onTap: onTap,
        );
    return Row(
      spacing: 4 * k,
      children: [
        if (!first) button(0, Icons.arrow_back, _s.back, widget.onBack),
        button(1, Icons.home, l10n.home, widget.onHome),
        SizedBox(width: 6 * k),
        Expanded(
          child: Text(
            _s.universe,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 16 * k, fontWeight: FontWeight.w700, color: AppColorScheme.accent),
          ),
        ),
        _AllButton(node: _tops[2], label: _s.universeAll, height: 38 * k, onTap: widget.onAll),
        button(3, Icons.search_rounded, _s.universeSearchHere, widget.onSearch),
      ],
    );
  }

  Widget _header(double k, {required double width, required double logoHeight, required double fontSize}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FluxerUniverseLogo(universe: widget.universe, height: logoHeight, width: width, fontSize: fontSize, color: _ink()),
          SizedBox(height: 14 * k),
          Text(
            _s.universeWatched(widget.titles.watched, widget.titles.all.length),
            style: TextStyle(fontSize: 16 * k, height: 1.3, fontWeight: FontWeight.w600, color: _ink()),
          ),
          SizedBox(height: 8 * k),
          FluxerUniverseBar(titles: widget.titles, width: math.min(width, 340 * k), height: 5 * k),
        ],
      );

  Widget _tile(int i, {required double font}) {
    final (:saga, :items) = _tiles[i];
    final name = saga?.name ?? _s.universeOthers;
    final series = items.where((item) => item.type == 'Series').length;
    final watched = items.where((item) => item.isPlayed).length;
    // De la que aún no hay nada: apagada, y dentro se puede pedir.
    final missing = items.isEmpty;
    final info = missing
        ? _s.universeSagaMissing
        : [_s.universeCounts(items.length - series, series), if (watched > 0) _s.sagaWatched(watched)].join(' · ');
    final focused = _byRemote && i == _cursor;
    final radius = BorderRadius.circular(font * 0.5);
    return FluxerTappable(
      label: '$name. $info',
      selected: false,
      focused: false,
      onHover: () => _hover(i),
      onTap: () {
        // Al volver, el mando sigue en ella.
        _cursor = i;
        widget.onOpen(_tiles[i]);
      },
      onMenu: widget.onMenu == null || missing
          ? null
          : () {
              _cursor = i;
              widget.onMenu!(_tiles[i]);
            },
      child: AnimatedScale(
        scale: focused ? 1.035 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          decoration: BoxDecoration(borderRadius: radius, boxShadow: fluxerGlow(focused)),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: _ink(focused ? 1 : 0.1), width: focused ? 3 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: missing ? 0.4 : 1,
                child: FluxerUniverseImage(url: saga?.image ?? widget.backdropOf(items, 780), maxWidth: 900),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xF5030817), Color(0xA6030817), Color(0x00030817)],
                    stops: [0.06, 0.34, 0.7],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(font * 0.72),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: font * 0.16,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: fluxerUniverseFont,
                        fontSize: font,
                        height: 1.12,
                        fontWeight: FontWeight.w600,
                        color: fluxerUniverseInk,
                      ),
                    ),
                    Text(
                      info,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: font * 0.58, height: 1.3, color: fluxerUniverseInk.withValues(alpha: 0.88)),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomLeft,
                child: FractionallySizedBox(
                  widthFactor: items.isEmpty ? 0 : watched / items.length,
                  child: Container(height: font * 0.22, color: AppColorScheme.accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Ver todo», con su propio foco.
class _AllButton extends StatelessWidget {
  const _AllButton({required this.node, required this.label, required this.height, required this.onTap});

  final FocusNode node;
  final String label;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: node,
        onKeyEvent: (_, event) {
          if (!isActivateKey(event)) return KeyEventResult.ignored;
          onTap();
          return KeyEventResult.handled;
        },
        child: ListenableBuilder(
          listenable: node,
          builder: (context, _) => FluxerPageFilter(
            label: label,
            icon: Icons.apps_rounded,
            height: height,
            active: false,
            focused: node.hasFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional,
            onTap: onTap,
            onHover: () => node.hasFocus ? null : node.requestFocus(),
          ),
        ),
      );
}
