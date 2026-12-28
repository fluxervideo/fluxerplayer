// FluxerPlayer: la lista para ordenar las filas de Inicio. Se arrastran con el
// ratón o el dedo; con el mando, OK coge la fila, arriba y abajo la mueven y
// OK la suelta. Las ocultas se quedan en su sitio, para volver a mostrarlas.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/home_rows.dart';
import '../../preference/media_bar_style.dart';
import '../../preference/preference_constants.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../sound/fluxer_sounds.dart';
import 'fluxer_home_arrange.dart';

const _red = Color(0xFFD9263D);

class FluxerHomeOrderList extends StatefulWidget {
  const FluxerHomeOrderList({super.key, required this.draft, required this.focusNode, this.autofocus = false, this.onUp, this.onDown, this.onRight, this.onStyling});

  final FluxerHomeDraft draft;
  final FocusNode focusNode;
  final bool autofocus;

  /// Salir por arriba y por abajo con el mando.
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  /// A la derecha del último botón de una fila.
  final VoidCallback? onRight;

  /// Se está eligiendo el estilo de una fila, o ya no.
  final ValueChanged<bool>? onStyling;

  @override
  State<FluxerHomeOrderList> createState() => FluxerHomeOrderListState();
}

class FluxerHomeOrderListState extends State<FluxerHomeOrderList> {
  final _scroll = ScrollController();
  final _content = GlobalKey();

  double get _rowHeight => PlatformDetection.isTV ? 46 : 54;

  FluxerHomeDraft get _draft => widget.draft;

  /// Con el mando: la fila, y el botón de la fila (0, la fila misma).
  String? _at;
  int _button = 0;
  bool _held = false;

  /// Con el ratón o el dedo: la que se arrastra y por dónde va.
  String? _dragged;
  double _dragTop = 0;
  double _grab = 0;
  Offset _pointer = Offset.zero;
  Timer? _edge;

  /// La fila a la que se le está eligiendo el estilo, en el sitio de la lista;
  /// el que tiene puesto y la opción en la que se está.
  String? _styling;
  Map<String, dynamic> _style = const {};
  int _option = 0;
  final _optionKeys = <int, GlobalKey>{};
  Timer? _tryTimer;

  @override
  void initState() {
    super.initState();
    _at = _draft.touched ?? _draft.rows.firstOrNull?.key;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showRow(animate: false));
  }

  @override
  void dispose() {
    _edge?.cancel();
    _tryTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  int get _index => _draft.rows.indexWhere((unit) => unit.key == _at);

  /// Lo que se puede hacer con una fila, de izquierda a derecha.
  List<VoidCallback> _buttonsOf(FluxerHomeUnit unit) => [
        if (unit.canStyle) () => _openStyle(unit),
        if (!unit.lockRemove) () => _toggle(unit),
      ];

  void _toggle(FluxerHomeUnit unit) => _draft.isHidden(unit.key) ? _draft.show(unit.key) : _draft.hide(unit.key);

  void _showRow({bool animate = true}) {
    final index = _index;
    if (!mounted || index < 0 || !_scroll.hasClients) return;
    final position = _scroll.position;
    final top = index * _rowHeight;
    final target = (top - (position.viewportDimension - _rowHeight) / 2).clamp(0.0, position.maxScrollExtent);
    if (animate) {
      unawaited(_scroll.animateTo(target, duration: const Duration(milliseconds: 180), curve: Curves.easeOut));
    } else {
      _scroll.jumpTo(target);
    }
  }

  /// Atrás sale del estilo, o suelta la que se lleva en la mano donde estaba.
  bool back() {
    if (_styling != null) {
      _closeStyle();
      return true;
    }
    if (!_held) return false;
    setState(() => _held = false);
    _draft.endMove(cancel: true);
    _showRow();
    return true;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key.isBackKey && (_held || _styling != null)) {
      if (event is KeyDownEvent) back();
      return KeyEventResult.handled;
    }
    if (_styling != null) return _onStyleKey(event);
    final ours = key.isDirectional || key.isSelectKey;
    if (!ours) return KeyEventResult.ignored;
    if (!event.isActionable) return KeyEventResult.handled;
    final index = _index;
    if (index < 0) return KeyEventResult.ignored;
    final unit = _draft.rows[index];
    final buttons = _buttonsOf(unit);
    if (key.isSelectKey) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (_button > 0 && _button <= buttons.length) {
        buttons[_button - 1]();
      } else if (_held) {
        setState(() => _held = false);
        _draft.endMove();
      } else if (!unit.lockMove) {
        setState(() => _held = true);
        _draft.beginMove();
      }
      return KeyEventResult.handled;
    }
    if (key.isLeftKey || key.isRightKey) {
      final next = (_button + (key.isRightKey ? 1 : -1)).clamp(0, buttons.length);
      if (!_held && next != _button) {
        setState(() => _button = next);
        FluxerMenuSounds.moved();
      } else if (!_held && key.isRightKey && event is KeyDownEvent) {
        widget.onRight?.call();
      }
      return KeyEventResult.handled;
    }
    final delta = key.isUpKey ? -1 : 1;
    if (_held) {
      _draft.move(unit.key, index + delta);
      _showRow();
      return KeyEventResult.handled;
    }
    final next = index + delta;
    if (next < 0 || next >= _draft.rows.length) {
      (delta < 0 ? widget.onUp : widget.onDown)?.call();
      return KeyEventResult.handled;
    }
    setState(() {
      _at = _draft.rows[next].key;
      _button = _button.clamp(0, _buttonsOf(_draft.rows[next]).length);
    });
    _draft.point(_at!);
    _showRow();
    FluxerMenuSounds.moved();
    return KeyEventResult.handled;
  }

  // ── El estilo de una fila ──────────────────────────────────────────────────

  void _openStyle(FluxerHomeUnit unit) {
    setState(() {
      _at = _styling = unit.key;
      _style = unit.style;
      _optionKeys.clear();
      _option = _styleOptions(context, unit.withStyle(_style)).indexWhere((o) => o.selected).clamp(0, 99);
    });
    _draft
      ..point(unit.key)
      // Lo que se prueba no cuenta como cambio hasta elegirlo.
      ..beginMove();
    widget.onStyling?.call(true);
    widget.focusNode.requestFocus();
    _showOption();
  }

  void _closeStyle() {
    _tryTimer?.cancel();
    _draft.endMove(cancel: true);
    setState(() => _styling = null);
    widget.onStyling?.call(false);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showRow(animate: false));
  }

  List<_StyleOption> _optionsNow() {
    final unit = _styling == null ? null : _draft.unit(_styling!);
    return unit == null ? const [] : _styleOptions(context, unit.withStyle(_style));
  }

  void _showOption() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _optionKeys[_option]?.currentContext;
        if (mounted && target != null) unawaited(Scrollable.ensureVisible(target, alignment: 0.5, duration: const Duration(milliseconds: 150)));
      });

  /// Verlo puesto, sin elegirlo.
  void _tryOption(int index) {
    if (_option != index) setState(() => _option = index);
    _tryTimer?.cancel();
    _tryTimer = Timer(const Duration(milliseconds: 160), () {
      final options = _optionsNow();
      if (mounted && index < options.length) _draft.setStyle(_styling!, options[index].style);
    });
  }

  void _pickOption(int index) {
    _tryTimer?.cancel();
    final options = _optionsNow();
    if (index >= options.length) return;
    _draft
      ..setStyle(_styling!, options[index].style)
      ..endMove()
      ..beginMove();
    setState(() {
      _style = options[index].style;
      // Con otra forma puede haber otras opciones debajo, no encima.
      _option = index;
    });
  }

  KeyEventResult _onStyleKey(KeyEvent event) {
    final key = event.logicalKey;
    if (!key.isDirectional && !key.isSelectKey) return KeyEventResult.ignored;
    if (!event.isActionable) return KeyEventResult.handled;
    if (key.isSelectKey) {
      if (event is KeyDownEvent) _pickOption(_option);
    } else if (key.isLeftKey) {
      if (event is KeyDownEvent) _closeStyle();
    } else if (!key.isRightKey) {
      final next = _option + (key.isUpKey ? -1 : 1);
      if (next < 0 || next >= _optionsNow().length) return KeyEventResult.handled;
      _tryOption(next);
      _showOption();
      FluxerMenuSounds.moved();
    }
    return KeyEventResult.handled;
  }

  Widget _styleList(BuildContext context) {
    final ink = AppColorScheme.onBackground;
    final unit = _draft.unit(_styling!)!;
    final s = FluxerStrings.of(context);
    final focused = widget.focusNode.hasFocus;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(12),
            onTap: _closeStyle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                spacing: 8,
                children: [
                  Icon(Icons.arrow_back_rounded, color: ink, size: 22, semanticLabel: MaterialLocalizations.of(context).backButtonTooltip),
                  Expanded(
                    child: Text(
                      '${unit.isHero ? s.arrangeFeatured : unit.name} · ${s.arrangeStyle}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, height: 1.2, fontWeight: FontWeight.w800, color: ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final (i, option) in _optionsNow().indexed) ...[
            if (option.heading case final heading?)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                child: Text(heading, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: ink.withValues(alpha: 0.75))),
              ),
            MouseRegion(
              key: _optionKeys[i] ??= GlobalKey(),
              cursor: SystemMouseCursors.click,
              onHover: (_) => _option == i ? null : _tryOption(i),
              child: Semantics(
                button: true,
                selected: option.selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pickOption(i),
                  child: Container(
                    height: _rowHeight - 4,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: Color.alphaBlend(ink.withValues(alpha: focused && _option == i ? 0.16 : 0.07), AppColorScheme.background),
                      border: Border.all(color: focused && _option == i ? ink : Colors.transparent, width: 2),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink),
                          ),
                        ),
                        Icon(option.selected ? Icons.check_circle : Icons.circle_outlined, color: option.selected ? _red : ink.withValues(alpha: 0.6), size: 22),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Arrastrar ──────────────────────────────────────────────────────────────

  void _dragStart(FluxerHomeUnit unit, Offset global) {
    if (unit.lockMove || _dragged != null) return;
    final box = _content.currentContext!.findRenderObject()! as RenderBox;
    final y = box.globalToLocal(global).dy;
    final top = _draft.rows.indexWhere((u) => u.key == unit.key) * _rowHeight;
    unawaited(HapticFeedback.mediumImpact());
    _draft.beginMove();
    setState(() {
      _dragged = _at = unit.key;
      _button = 0;
      _grab = y - top;
      _dragTop = top;
      _pointer = global;
    });
    _edge = Timer.periodic(const Duration(milliseconds: 16), (_) => _atEdge());
  }

  void _dragUpdate(Offset global) {
    if (_dragged == null) return;
    _pointer = global;
    _place();
  }

  void _place() {
    final box = _content.currentContext!.findRenderObject()! as RenderBox;
    final last = (_draft.rows.length - 1) * _rowHeight;
    setState(() => _dragTop = (box.globalToLocal(_pointer).dy - _grab).clamp(0.0, last));
    _draft.move(_dragged!, (_dragTop / _rowHeight).round());
  }

  /// Cerca de los bordes, la lista corre sola.
  void _atEdge() {
    if (_dragged == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    final view = position.context.storageContext.findRenderObject()! as RenderBox;
    final y = view.globalToLocal(_pointer).dy;
    const zone = 56.0;
    final push = y < zone ? y - zone : y > view.size.height - zone ? y - view.size.height + zone : 0.0;
    final to = (position.pixels + push.clamp(-zone, zone) / 6).clamp(0.0, position.maxScrollExtent);
    if (to == position.pixels) return;
    _scroll.jumpTo(to);
    _place();
  }

  void _dragEnd({bool cancel = false}) {
    if (_dragged == null) return;
    _edge?.cancel();
    setState(() => _dragged = null);
    _draft.endMove(cancel: cancel);
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: Listenable.merge([_draft, widget.focusNode]),
          builder: (context, _) {
            if (_styling != null) return _styleList(context);
            final rows = _draft.rows;
            // Por su clave, para que cada fila siga siendo la misma al moverse;
            // la que se arrastra, encima.
            final order = [for (final unit in rows) if (unit.key != _dragged) unit, for (final unit in rows) if (unit.key == _dragged) unit];
            return SingleChildScrollView(
              controller: _scroll,
              child: SizedBox(
                key: _content,
                height: rows.length * _rowHeight,
                child: Stack(
                  children: [
                    for (final unit in order)
                      AnimatedPositioned(
                        key: ValueKey(unit.key),
                        duration: unit.key == _dragged ? Duration.zero : const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        left: 0,
                        right: 0,
                        height: _rowHeight,
                        top: unit.key == _dragged ? _dragTop : rows.indexOf(unit) * _rowHeight,
                        child: _row(context, unit),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );

  Widget _row(BuildContext context, FluxerHomeUnit unit) {
    final s = FluxerStrings.of(context);
    final off = _draft.isHidden(unit.key);
    final focused = widget.focusNode.hasFocus && unit.key == _at && _dragged == null;
    final held = unit.key == _dragged || (focused && _held);
    final buttons = _buttonsOf(unit);
    final ink = AppColorScheme.onBackground;
    var n = 0;
    Widget button(IconData icon, String label, {Color? color}) {
      final at = n++;
      final on = focused && _button == at + 1;
      return Tooltip(
        message: label,
        child: InkResponse(
          canRequestFocus: false,
          radius: 22,
          onTap: buttons[at],
          child: Container(
            width: PlatformDetection.useMobileUi ? 36 : 42,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? ink : Colors.transparent, width: 2),
              color: on ? ink.withValues(alpha: 0.18) : null,
            ),
            child: Icon(icon, size: 22, color: color ?? ink.withValues(alpha: 0.8), semanticLabel: label),
          ),
        ),
      );
    }

    final handle = Icon(
      unit.lockMove ? Icons.lock_outline_rounded : Icons.drag_handle_rounded,
      size: unit.lockMove ? 18 : 24,
      color: ink.withValues(alpha: unit.lockMove ? 0.4 : 0.7),
      semanticLabel: unit.lockMove ? s.arrangeFixed : s.arrangeMove,
    );
    final style = unit.canStyle ? fluxerRowStyleName(context, unit) : null;
    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.only(right: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: held ? _red : Color.alphaBlend(ink.withValues(alpha: focused ? 0.16 : 0.07), AppColorScheme.background),
        border: Border.all(color: focused && _button == 0 ? ink : Colors.transparent, width: 2),
        boxShadow: held ? const [BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 5))] : null,
      ),
      child: Row(
        children: [
          // El asa se arrastra enseguida; el resto de la fila, dejando pulsado.
          _handle(unit, SizedBox(width: PlatformDetection.useMobileUi ? 40 : 44, height: double.infinity, child: Center(child: handle))),
          Expanded(
            child: Opacity(
              opacity: off ? 0.5 : 1,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    unit.isHero ? s.arrangeFeatured : unit.name,
                    maxLines: PlatformDetection.useMobileUi && !off && style == null ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: PlatformDetection.useMobileUi ? 13.5 : 15,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: ink,
                      decoration: off ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (off || style != null)
                    Text(
                      off ? s.arrangeHiddenRow : style!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, height: 1.2, color: ink.withValues(alpha: 0.7)),
                    ),
                ],
              ),
            ),
          ),
          if (unit.canStyle) button(Icons.palette_outlined, s.arrangeStyle),
          if (!unit.lockRemove)
            button(
              off ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              off ? s.arrangeShow : s.arrangeHide,
              color: off ? _red : null,
            ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _at = unit.key);
        _draft.point(unit.key);
      },
      onLongPressStart: (d) => _dragStart(unit, d.globalPosition),
      onLongPressMoveUpdate: (d) => _dragUpdate(d.globalPosition),
      onLongPressEnd: (_) => _dragEnd(),
      onLongPressCancel: () => _dragEnd(cancel: true),
      child: GestureDetector(
        supportedDevices: const {PointerDeviceKind.mouse},
        onVerticalDragStart: (d) => _dragStart(unit, d.globalPosition),
        onVerticalDragUpdate: (d) => _dragUpdate(d.globalPosition),
        onVerticalDragEnd: (_) => _dragEnd(),
        onVerticalDragCancel: () => _dragEnd(cancel: true),
        child: body,
      ),
    );
  }

  Widget _handle(FluxerHomeUnit unit, Widget child) => MouseRegion(
        cursor: unit.lockMove ? MouseCursor.defer : SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (d) => _dragStart(unit, d.globalPosition),
          onVerticalDragUpdate: (d) => _dragUpdate(d.globalPosition),
          onVerticalDragEnd: (_) => _dragEnd(),
          onVerticalDragCancel: () => _dragEnd(cancel: true),
          child: child,
        ),
      );
}

// ── El estilo de una fila ────────────────────────────────────────────────────

String _heroName(BuildContext context, String mode) => mode == FluxerHomeArrange.showcase
    ? FluxerStrings.of(context).heroShowcase
    : MediaBarStyle.values.asNameMap()[mode]?.label(AppLocalizations.of(context)) ?? mode;

String _kindName(FluxerStrings s, FluxerHomeUnit unit, HomeRowKind? kind) => switch (kind) {
      null => s.arrangeAsUsual,
      HomeRowKind.classic => unit.startsWide ? s.arrangePosters : s.arrangeAsUsual,
      HomeRowKind.modern => s.arrangeModern,
      HomeRowKind.carousel => s.arrangeCarousel,
    };

String _imageName(FluxerStrings s, ImageType? type) => switch (type) {
      ImageType.poster => s.arrangePoster,
      ImageType.thumb => s.arrangeThumb,
      ImageType.banner => s.arrangeBanner,
      _ => s.arrangeAsUsual,
    };

/// Cómo se llama el estilo que tiene; null si es el normal.
String? fluxerRowStyleName(BuildContext context, FluxerHomeUnit unit) {
  if (unit.isHero) return _heroName(context, FluxerHomeArrange.heroModeOf(unit.style));
  final s = FluxerStrings.of(context);
  final entry = HomeRowEntry.fromJson(unit.style);
  final parts = {_kindName(s, unit, entry.type), if (entry.imageType != null) _imageName(s, entry.imageType)}..remove(s.arrangeAsUsual);
  return parts.isEmpty ? null : parts.join(' · ');
}

typedef _StyleOption = ({String? heading, String label, bool selected, Map<String, dynamic> style});

/// Los estilos que admite la fila [unit], con el que quedaría en cada uno.
List<_StyleOption> _styleOptions(BuildContext context, FluxerHomeUnit unit) {
  final s = FluxerStrings.of(context);
  final entry = HomeRowEntry.fromJson(unit.style);
  Map<String, dynamic> put(String name, Object? value) {
    final style = {...unit.style}..remove(name);
    if (value != null) style[name] = value;
    // Solo «type: ''» es como no tener ninguno.
    if (style['type'] == '') style.remove('type');
    return style;
  }

  if (unit.isHero) {
    return [
      for (final mode in FluxerHomeArrange.heroModes)
        (heading: null, label: _heroName(context, mode), selected: mode == FluxerHomeArrange.heroModeOf(unit.style), style: put('hero', mode)),
    ];
  }
  final music = homeRowsSectionSkipsCarousel(HomeSectionType.values.asNameMap()[unit.moonfinType]);
  final kinds = <HomeRowKind?>[null, if (unit.startsWide) HomeRowKind.classic, HomeRowKind.modern, if (!music) HomeRowKind.carousel];
  final kind = entry.type == HomeRowKind.classic && !unit.startsWide ? null : entry.type;
  return [
    for (final (i, k) in kinds.indexed) (heading: i == 0 ? s.arrangeForm : null, label: _kindName(s, unit, k), selected: k == kind, style: put('type', k?.name)),
    if (!music && !(unit.startsWide && kind == null))
      for (final (i, type) in const [null, ImageType.poster, ImageType.thumb, ImageType.banner].indexed)
        (heading: i == 0 ? s.arrangeImage : null, label: _imageName(s, type), selected: type == entry.imageType, style: put('imageType', type?.name)),
  ];
}
