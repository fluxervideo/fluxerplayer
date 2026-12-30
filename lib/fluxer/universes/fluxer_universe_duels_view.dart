// FluxerPlayer: la página de un universo que enseña cada película al lado de
// la que copia. Arriba, la pareja elegida partida en dos: cada mitad se pulsa
// y empieza esa película. Debajo, las parejas por grupos; al pulsar una, sube.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/focus/key_event_utils.dart';
import '../fluxer_strings.dart';
import '../sound/fluxer_sounds.dart';
import '../widgets/fluxer_first_screen.dart';
import 'fluxer_universe_art.dart';
import 'fluxer_universe_duel_art.dart';
import 'fluxer_universes.dart';

/// Una fila de la página; se puede elegir algo en ella si [count] > 0.
class _Row {
  _Row(this.build, {this.count = 0, this.onTap, this.onMenu});

  final Widget Function() build;
  final int count;
  final void Function(int column)? onTap;
  final void Function(int column)? onMenu;
}

class FluxerUniverseDuelsView extends StatefulWidget {
  const FluxerUniverseDuelsView({
    super.key,
    required this.universe,
    required this.titles,
    required this.posterOf,
    required this.backdropOf,
    required this.onBack,
    required this.onHome,
    required this.onPlay,
    required this.onOpen,
    required this.onMenu,
    this.scale = 1,
  });

  final FluxerUniverse universe;

  /// Con alguna pareja.
  final FluxerUniverseTitles titles;
  final String? Function(AggregatedItem item, int maxWidth) posterOf;
  final String? Function(Iterable<AggregatedItem> items, int maxWidth) backdropOf;
  final VoidCallback onBack;
  final VoidCallback onHome;
  final ValueChanged<AggregatedItem> onPlay;
  final ValueChanged<AggregatedItem> onOpen;
  final void Function(AggregatedItem item, VoidCallback changed) onMenu;
  final double scale;

  @override
  State<FluxerUniverseDuelsView> createState() => _FluxerUniverseDuelsViewState();
}

class _FluxerUniverseDuelsViewState extends State<FluxerUniverseDuelsView> {
  final _node = FocusNode(debugLabel: 'fluxerUniverseDuels');
  final _tops = List.generate(2, (i) => FocusNode(debugLabel: 'fluxerUniverseDuelsTop$i'));
  final _scroll = ScrollController();
  final _longPress = LongPressSelectKeyHandler();
  final _keys = <int, GlobalKey>{};

  late var _groups = widget.titles.duelGroups(widget.universe);
  late var _alone = widget.titles.alone(widget.universe);
  late var _duel = _groups.first.duels.first;

  // Lo elegido con el mando o el ratón.
  int _row = 0;
  int _column = 0;

  List<_Row> _rows = const [];

  FluxerStrings get _s => FluxerStrings.of(context);

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  @override
  void didUpdateWidget(FluxerUniverseDuelsView old) {
    super.didUpdateWidget(old);
    if (old.titles == widget.titles) return;
    _groups = widget.titles.duelGroups(widget.universe);
    _alone = widget.titles.alone(widget.universe);
    // Al volver de verla, la misma pareja con lo que haya visto.
    final all = [for (final group in _groups) ...group.duels];
    _duel = all.where((duel) => duel.copy.id == _duel.copy.id).firstOrNull ?? all.first;
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    _longPress.dispose();
    _node.dispose();
    for (final node in _tops) {
      node.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onHighlightMode(FocusHighlightMode mode) => _changed();

  bool get _byRemote => _node.hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
  bool _lit(int row, int column) => _byRemote && row == _row && column == _column;

  // ── Mando y ratón ───────────────────────────────────────────────────────────

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (!_node.hasPrimaryFocus) {
      if (!event.isActionable || !key.isDirectional) return KeyEventResult.ignored;
      if (key.isDownKey) {
        _node.requestFocus();
        _goTo(0, 0);
      } else if (!key.isUpKey) {
        final next = _tops[key.isLeftKey ? 0 : 1];
        if (next.context != null) next.requestFocus();
      }
      return KeyEventResult.handled;
    }
    final (row, column) = (_rows[_row], _column);
    final result = _longPress.handleKeyEvent(
      event,
      onTap: () => row.onTap!(column),
      onLongPress: () => (row.onMenu ?? row.onTap)!(column),
    );
    if (result != KeyEventResult.ignored) return result;
    if (!event.isActionable || !key.isDirectional) return KeyEventResult.ignored;
    if (key.isLeftKey || key.isRightKey) {
      final next = _column + (key.isLeftKey ? -1 : 1);
      if (next >= 0 && next < row.count) _goTo(_row, next);
      return KeyEventResult.handled;
    }
    final step = key.isUpKey ? -1 : 1;
    var next = _row + step;
    while (next >= 0 && next < _rows.length && _rows[next].count == 0) {
      next += step;
    }
    if (next < 0) {
      _tops.lastWhere((node) => node.context != null, orElse: () => _node).requestFocus();
    } else if (next < _rows.length) {
      // La que queda justo debajo, aunque las filas no tengan las mismas.
      final column = (_column / _columnsOf(_row) * _columnsOf(next)).round();
      _goTo(next, column.clamp(0, _rows[next].count - 1));
    }
    return KeyEventResult.handled;
  }

  /// Los huecos de la fila, aunque no esté llena.
  int _columnsOf(int row) => row == 0 ? 2 : (row >= _aloneFrom ? _aloneColumns : _columns);
  int _columns = 1;
  int _aloneColumns = 1;
  int _aloneFrom = 0;

  void _goTo(int row, int column) {
    if (row != _row || column != _column) FluxerMenuSounds.moved();
    setState(() {
      _row = row;
      _column = column;
    });
    const duration = Duration(milliseconds: 220);
    if (row == 0) {
      if (_scroll.hasClients) _scroll.animateTo(0, duration: duration, curve: Curves.easeOutCubic);
    } else if (_keys[row]?.currentContext case final context?) {
      Scrollable.ensureVisible(context, alignment: 0.5, duration: duration, curve: Curves.easeOutCubic);
    }
  }

  /// Con el ratón encima, como si se llegara con el mando, pero sin mover la página.
  void _hover(int row, int column) {
    if (!_node.hasPrimaryFocus) _node.requestFocus();
    if (row == _row && column == _column) return;
    setState(() {
      _row = row;
      _column = column;
    });
  }

  void _choose(FluxerUniverseDuel duel) {
    setState(() => _duel = duel);
    _goTo(0, 0);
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
    final (w, h) = (box.maxWidth, box.maxHeight);
    final wide = w >= 900;
    final z = wide ? w / 1100 * widget.scale : 1.0;
    final safe = MediaQuery.paddingOf(context);
    final side = wide ? 44 * z : math.max(16.0, w * 0.04);
    final gap = wide ? 14 * z : 18.0;
    final room = w - side * 2;
    _columns = wide ? (5 / widget.scale).round().clamp(3, 7) : math.max(1, (room + gap) ~/ (330 + gap));
    _aloneColumns = wide ? (8 / widget.scale).round().clamp(5, 11) : math.max(2, (room + gap) ~/ (170 + gap));

    final rows = <_Row>[];
    final items = [_duel.original, _duel.copy];
    rows.add(_Row(
      () => _hero(w, (wide ? math.max(h * 0.62, 300 * z) : (h * 0.74).clamp(400.0, 760.0)) + safe.top, z, side, safe.top),
      count: 2,
      onTap: (i) => widget.onPlay(items[i]),
      onMenu: (i) => widget.onMenu(items[i], _changed),
    ));
    rows.add(_Row(() => _bar(z, side, wide: wide)));
    void grid<T>(List<T> list, int columns, Widget Function(T entry, double width, bool lit) cell, void Function(T) onTap, [void Function(T)? onMenu]) {
      final width = (room - gap * (columns - 1)) / columns;
      for (var start = 0; start < list.length; start += columns) {
        final part = list.skip(start).take(columns).toList();
        final row = rows.length;
        rows.add(_Row(
          () => Padding(
            padding: EdgeInsets.fromLTRB(side, 0, side, gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: gap,
              children: [
                for (final (i, entry) in part.indexed)
                  SizedBox(
                    width: width,
                    child: _Tap(
                      onHover: () => _hover(row, i),
                      onTap: () {
                        // Al volver, el mando sigue en ella.
                        _row = row;
                        _column = i;
                        onTap(entry);
                      },
                      onMenu: onMenu == null ? null : () => onMenu(entry),
                      child: cell(entry, width, _lit(row, i)),
                    ),
                  ),
              ],
            ),
          ),
          count: part.length,
          onTap: (i) => onTap(part[i]),
          onMenu: onMenu == null ? null : (i) => onMenu(part[i]),
        ));
      }
    }

    for (final group in _groups) {
      rows.add(_Row(() => _title(group.name ?? _s.universeLatest(group.year!), z, side, wide: wide)));
      grid(group.duels, _columns, (duel, width, lit) => _pair(duel, width, z, lit, wide: wide), _choose);
    }
    _aloneFrom = rows.length;
    if (_alone.isNotEmpty) {
      rows.add(_Row(() => _title(_s.universeAlone, z, side, wide: wide)));
      grid(
        _alone,
        _aloneColumns,
        (item, width, lit) => _single(item, width, z, lit, wide: wide),
        widget.onOpen,
        (item) => widget.onMenu(item, _changed),
      );
    }
    _rows = rows;
    if (_row >= rows.length || rows[_row].count == 0) _row = 0;
    _column = _column.clamp(0, rows[_row].count - 1);

    return ColoredBox(
      color: fluxerDuelBlack,
      child: ListView.builder(
        controller: _scroll,
        // La fila de al lado tiene que estar hecha para poder ir a ella.
        scrollCacheExtent: ScrollCacheExtent.pixels(math.max(800, h)),
        padding: EdgeInsets.only(bottom: 30 * z + safe.bottom),
        itemCount: rows.length,
        itemBuilder: (context, i) => KeyedSubtree(key: _keys.putIfAbsent(i, GlobalKey.new), child: rows[i].build()),
      ),
    );
  }

  Widget _title(String text, double z, double side, {required bool wide}) => Padding(
        padding: EdgeInsets.fromLTRB(side, wide ? 16 * z : 26, side, wide ? 12 * z : 16),
        child: Text(text, style: TextStyle(fontFamily: fluxerDuelFont, fontSize: wide ? 25 * z : 25, height: 1.1, color: Colors.white)),
      );

  Widget _bar(double z, double side, {required bool wide}) {
    final copies = widget.titles.duels.values;
    final watched = copies.where((duel) => duel.copy.isPlayed).length;
    final hint = Text(
      _s.universeSidesHint,
      style: TextStyle(fontSize: 15 * z, height: 1.4, fontWeight: FontWeight.w600, color: fluxerDuelBlack),
    );
    final meter = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 5 * z,
      children: [
        Text(
          _s.universeCopiesWatched(watched, copies.length),
          style: TextStyle(fontSize: 14 * z, height: 1.3, fontWeight: FontWeight.w600, color: fluxerDuelBlack),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(9 * z),
          child: LinearProgressIndicator(
            value: watched / math.max(1, copies.length),
            minHeight: 8 * z,
            color: fluxerDuelBlack,
            backgroundColor: const Color(0x22000000),
          ),
        ),
      ],
    );
    return ColoredBox(
      color: fluxerDuelYellow,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side, vertical: wide ? 11 * z : 16),
        child: wide
            ? Row(spacing: 28 * z, children: [Expanded(child: hint), SizedBox(width: 240 * z, child: meter)])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [hint, meter]),
      ),
    );
  }

  // ── La pareja elegida ───────────────────────────────────────────────────────

  Widget _hero(double w, double h, double z, double side, double top) {
    final small = w <= 700;
    final on = _byRemote && _row == 0 ? (_column == 0 ? 1.0 : -1.0) : 0.0;
    return SizedBox(
      height: h,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: on),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, on, _) {
          // Por dónde parte la raya, arriba y abajo: la elegida se ensancha.
          final cut = small ? const (0.53, 0.47) : (0.56 + 0.07 * on, 0.44 + 0.07 * on);
          final line = (small ? 4.0 : 6 * z) / w;
          return ColoredBox(
            color: fluxerDuelYellow,
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (final left in const [true, false])
                  _half(left ? _duel.original : _duel.copy, w, h, z, side, cut, line, left ? on : -on, top, left: left, small: small),
                Positioned(
                  top: top + (small ? 74 : 26 * z),
                  right: small ? 16 : side,
                  left: small ? 16 : w * 0.5,
                  child: IgnorePointer(
                    child: Align(
                      alignment: small ? Alignment.topCenter : Alignment.topRight,
                      child: FittedBox(fit: BoxFit.scaleDown, child: _brand(small ? 29 : 48 * z)),
                    ),
                  ),
                ),
                if (_duel.days case final days?)
                  // En medio de la raya.
                  Positioned(
                    left: w * (cut.$1 + cut.$2) / 2 - (small ? 48 : 64 * z),
                    top: h * (small ? 0.64 : 0.5) - (small ? 48 : 64 * z),
                    child: IgnorePointer(child: FluxerDuelDays(days: days, size: small ? 96 : 128 * z)),
                  ),
                Positioned(top: top + 14 * z, left: side, child: _buttons(z)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _brand(double size) => Transform.rotate(
        angle: 2.5 * math.pi / 180,
        child: Container(
          padding: EdgeInsets.fromLTRB(size * 0.36, size * 0.22, size * 0.36, size * 0.2),
          decoration: BoxDecoration(
            color: fluxerDuelYellow,
            boxShadow: [BoxShadow(color: const Color(0x66000000), offset: Offset(0, size * 0.14))],
          ),
          child: Text(
            widget.universe.name,
            style: TextStyle(fontFamily: fluxerDuelFont, fontSize: size, height: 1.1, color: fluxerDuelBlack),
          ),
        ),
      );

  Widget _buttons(double z) {
    Widget button(int i, IconData icon, String tooltip, VoidCallback onTap) => DecoratedBox(
          decoration: const BoxDecoration(color: Color(0xBB000000), shape: BoxShape.circle),
          child: FocusableToolbarButton(
            icon: icon,
            size: 44 * z,
            iconSize: 24 * z,
            focusNode: _tops[i],
            tooltip: tooltip,
            unfocusedIconAlpha: 255,
            onTap: onTap,
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10 * z,
      children: [
        if (!fluxerFirstScreen(context)) button(0, Icons.arrow_back, _s.back, widget.onBack),
        button(1, Icons.home, AppLocalizations.of(context).home, widget.onHome),
      ],
    );
  }

  /// [on]: cuánto está elegida (1) o lo está la otra (-1).
  Widget _half(AggregatedItem item, double w, double h, double z, double side, (double, double) cut, double line, double on, double top,
      {required bool left, required bool small}) {
    final index = left ? 0 : 1;
    final chosen = on.clamp(0.0, 1.0);
    final away = small ? 0.46 : 0.37;
    final rating = item.communityRating;
    final about = [
      if (item.productionYear case final year?) '$year',
      if (rating != null && rating > 0) _s.universeRating(rating.toStringAsFixed(1).replaceFirst('.', _s.t(',', '.'))),
      if (item.isPlayed) _s.universeSeen,
    ].join(' · ');
    final mark = left ? _s.universeOriginalMark : _s.universeCopyMark;
    final middle = left ? (cut.$1 - 0.06) / 2 : (1 + cut.$2 + 0.04) / 2;
    return ClipPath(
      clipper: _HalfClipper(cut, line, 0, left: left),
      child: _Tap(
        label: '$mark: ${item.name}',
        onHover: () => _hover(0, index),
        onTap: () {
          _row = 0;
          _column = index;
          widget.onPlay(item);
        },
        onMenu: () => widget.onMenu(item, _changed),
        child: ColoredBox(
          color: Colors.white,
          child: ClipPath(
            clipper: _HalfClipper(cut, line, 8 * z * chosen, left: left),
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: left ? 0 : w * away,
                    right: left ? w * away : 0,
                    child: FluxerUniverseImage(url: widget.backdropOf([item], 1280) ?? widget.posterOf(item, 800), alignment: Alignment.center),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x77000000), Color(0x00000000), Color(0x00000000), Color(0xDD000000)],
                        stops: [0, 0.34, 0.45, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    top: top + (left ? 64 : 104) * z,
                    bottom: small ? 22 : 30 * z,
                    left: left ? 0 : w * (2 * middle - 1),
                    width: w * 2 * (left ? middle : 1 - middle),
                    child: Column(
                      crossAxisAlignment: left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: 8 * z,
                      children: [
                        // Lo que hace pulsar aquí: en el hueco que deja el título.
                        if (!small)
                          Expanded(
                            child: Center(
                              child: FittedBox(fit: BoxFit.scaleDown, child: Opacity(opacity: chosen, child: _playPill(mark, z, left ? Colors.white : fluxerDuelYellow))),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.only(left: left ? side : 0, right: left ? 0 : side),
                          child: SizedBox(
                            width: w * (small ? 0.41 : 0.36),
                            child: Text(
                              item.name,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              textAlign: left ? TextAlign.left : TextAlign.right,
                              style: left
                                  ? TextStyle(fontFamily: fluxerDuelNarrow, fontWeight: FontWeight.w700, fontSize: small ? 23 : 40 * z, height: 1.05, color: Colors.white)
                                  : TextStyle(fontFamily: fluxerDuelFont, fontSize: small ? 18 : 30 * z, height: 1.08, color: fluxerDuelYellow),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.only(left: left ? side : 0, right: left ? 0 : side),
                          child: Text(
                            about,
                            textAlign: left ? TextAlign.left : TextAlign.right,
                            style: TextStyle(fontSize: small ? 14 : 17 * z, height: 1.3, fontWeight: FontWeight.w600, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (small)
                    Positioned(
                      top: h * 0.4 - 27,
                      left: w * middle - 27,
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: _playShape(left ? Colors.white : fluxerDuelYellow, BorderRadius.circular(27)),
                        child: const Icon(Icons.play_arrow_rounded, size: 37, color: Colors.black),
                      ),
                    ),
                  // La que no está elegida, apagada.
                  IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: 0.45 * (-on).clamp(0.0, 1.0)))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _playShape(Color color, BorderRadius radius) => BoxDecoration(
        color: color,
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 22, offset: Offset(0, 6))],
      );

  /// El texto va dentro del botón: sobre la imagen no se lee si es clara.
  Widget _playPill(String mark, double z, Color color) => Container(
        margin: EdgeInsets.symmetric(vertical: 4 * z),
        padding: EdgeInsets.fromLTRB(16 * z, 8 * z, 26 * z, 8 * z),
        decoration: _playShape(color, BorderRadius.circular(40 * z)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6 * z,
          children: [
            Icon(Icons.play_arrow_rounded, size: 44 * z, color: Colors.black),
            Text(mark, style: TextStyle(fontSize: 21 * z, height: 1.2, fontWeight: FontWeight.w700, color: Colors.black)),
          ],
        ),
      );

  // ── Las de abajo ────────────────────────────────────────────────────────────

  /// Lo que está elegido, con su marco blanco.
  Widget _framed(bool lit, double radius, double z, Widget child) => AnimatedScale(
        scale: lit ? 1.025 : 1,
        duration: const Duration(milliseconds: 160),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: lit ? const [BoxShadow(color: Color(0xCCFFFFFF), blurRadius: 14)] : null,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: lit ? Border.all(color: Colors.white, width: math.max(3, 4 * z)) : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );

  /// Dos líneas, para que todas midan lo mismo.
  Widget _name(BuildContext context, String text, TextStyle style) => SizedBox(
        height: MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height! * 2 + 1,
        child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
      );

  String _year(AggregatedItem item) => [if (item.productionYear case final year?) '$year', if (item.isPlayed) _s.universeSeen].join(' · ');

  Widget _pair(FluxerUniverseDuel duel, double width, double z, bool lit, {required bool wide}) {
    final pad = wide ? 6 * z : 11.0;
    final poster = (width / 2 - pad * 2) * 1.5;
    final badge = wide ? 54 * z : 82.0;
    Widget side(AggregatedItem item, {required bool copy}) {
      final ink = copy ? fluxerDuelBlack : Colors.white;
      final image = ClipRRect(borderRadius: BorderRadius.circular(4), child: FluxerDuelPoster(url: widget.posterOf(item, 400)));
      return Expanded(
        child: ColoredBox(
          color: copy ? fluxerDuelYellow : const Color(0xFF242120),
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, pad, pad, wide ? 8 * z : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: poster, child: copy ? Transform.rotate(angle: 2.2 * math.pi / 180, child: image) : image),
                SizedBox(height: wide ? 8 * z : 12),
                Builder(
                  builder: (context) => _name(
                    context,
                    item.name,
                    TextStyle(
                      fontFamily: fluxerDuelNarrow,
                      fontWeight: FontWeight.w700,
                      fontSize: wide ? 14.5 * z : 18,
                      height: 1.08,
                      color: ink,
                    ),
                  ),
                ),
                SizedBox(height: wide ? 2 * z : 3),
                Text(
                  _year(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: wide ? 12.5 * z : 14.5, height: 1.4, fontWeight: FontWeight.w500, color: ink.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: '${duel.original.name}, ${duel.copy.name}',
      child: _framed(
        lit,
        10,
        z,
        Stack(
          children: [
            Row(children: [side(duel.original, copy: false), side(duel.copy, copy: true)]),
            if (duel.days case final days?)
              Positioned(left: (width - badge) / 2, top: pad + poster * 0.42, child: FluxerDuelDays(days: days, size: badge)),
          ],
        ),
      ),
    );
  }

  Widget _single(AggregatedItem item, double width, double z, bool lit, {required bool wide}) {
    final pad = wide ? 6 * z : 11.0;
    return _framed(
      lit,
      8,
      z,
      ColoredBox(
        color: fluxerDuelYellow,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, wide ? 8 * z : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: (width - pad * 2) * 1.5,
                child: ClipRRect(borderRadius: BorderRadius.circular(4), child: FluxerDuelPoster(url: widget.posterOf(item, 400))),
              ),
              SizedBox(height: wide ? 8 * z : 12),
              Builder(
                builder: (context) => _name(
                  context,
                  item.name,
                  TextStyle(fontFamily: fluxerDuelNarrow, fontWeight: FontWeight.w700, fontSize: wide ? 14.5 * z : 18, height: 1.08, color: fluxerDuelBlack),
                ),
              ),
              SizedBox(height: wide ? 2 * z : 3),
              Text(
                _year(item),
                maxLines: 1,
                style: TextStyle(fontSize: wide ? 12.5 * z : 14.5, height: 1.4, fontWeight: FontWeight.w500, color: fluxerDuelBlack),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una mitad de la imagen de arriba, partida en diagonal, metida [inset] hacia
/// dentro (el marco de la elegida).
class _HalfClipper extends CustomClipper<Path> {
  const _HalfClipper(this.cut, this.line, this.inset, {required this.left});

  final (double, double) cut;
  final double line;
  final double inset;
  final bool left;

  @override
  Path getClip(Size size) {
    final Size(width: w, height: h) = size;
    final side = left ? -1 : 1;
    final top = w * (cut.$1 + side * line) + side * inset * 1.1;
    final bottom = w * (cut.$2 + side * line) + side * inset * 1.1;
    final edge = left ? inset : w - inset;
    return Path()
      ..moveTo(edge, inset)
      ..lineTo(top, inset)
      ..lineTo(bottom, h - inset)
      ..lineTo(edge, h - inset)
      ..close();
  }

  @override
  bool shouldReclip(_HalfClipper old) => old.cut != cut || old.line != line || old.inset != inset || old.left != left;
}

class _Tap extends StatelessWidget {
  const _Tap({this.label, required this.onHover, required this.onTap, this.onMenu, required this.child});

  final String? label;
  final VoidCallback onHover;
  final VoidCallback onTap;
  final VoidCallback? onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: label != null,
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          // onHover y no onEnter: solo si se mueve el ratón.
          onHover: (_) => onHover(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onLongPress: onMenu,
            onSecondaryTap: onMenu,
            child: child,
          ),
        ),
      );
}
