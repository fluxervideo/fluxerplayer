// FluxerPlayer: una línea del inicio nuevo: su nombre, las flechas del
// ordenador y sus tarjetas, que con el mando se recorren a izquierda y derecha.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/focus/locked_focus_row.dart';
import '../../util/platform_detection.dart';
import '../motion/fluxer_cascade.dart';
import '../widgets/fluxer_row_title.dart';
import 'fluxer_new_home_metrics.dart';
import 'fluxer_phone_menu.dart';

class FluxerHomeStrip<T> extends StatefulWidget {
  const FluxerHomeStrip({
    super.key,
    required this.id,
    required this.metrics,
    required this.items,
    required this.widthOf,
    required this.height,
    required this.itemBuilder,
    required this.focusNode,
    required this.onVertical,
    required this.onTap,
    this.title,
    this.itemKey,
    this.spacing,
    this.top = 0,
    this.onLongPress,
    this.onSelected,
    this.onNearEnd,
  });

  final String id;
  final FluxerHomeMetrics metrics;
  final String? title;
  final List<T> items;
  final Object Function(T item, int index)? itemKey;
  final double Function(int index) widthOf;
  final double height;

  /// Sitio sobre las tarjetas para lo que asoma por arriba.
  final double top;
  final double? spacing;
  final LockedFocusItemBuilder<T> itemBuilder;
  final FocusNode focusNode;
  final bool Function(bool isUp) onVertical;
  final void Function(T item) onTap;
  final void Function(T item)? onLongPress;
  final void Function(T item)? onSelected;

  /// Se acerca el final: hay que traer más.
  final VoidCallback? onNearEnd;

  @override
  State<FluxerHomeStrip<T>> createState() => _FluxerHomeStripState<T>();
}

class _FluxerHomeStripState<T> extends State<FluxerHomeStrip<T>> {
  final _scroll = ScrollController();
  int _asked = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  double get _spacing => widget.spacing ?? widget.metrics.gap;

  void _slide(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    unawaited(_scroll.animateTo(
      (position.pixels + direction * position.viewportDimension * 0.8).clamp(0.0, position.maxScrollExtent),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    ));
  }

  int _firstShown() {
    if (!_scroll.hasClients) return 0;
    var at = widget.metrics.left;
    for (var i = 0; i < widget.items.length; i++) {
      at += widget.widthOf(i) + _spacing;
      if (at > _scroll.offset) return i;
    }
    return 0;
  }

  void _built(int index) {
    if (widget.onNearEnd == null || index < widget.items.length - 6 || _asked == widget.items.length) return;
    _asked = widget.items.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onNearEnd?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.metrics;
    // El aro de lo elegido y lo que crece no se cortan.
    const around = 6.0;
    var total = m.left + m.right;
    for (var i = 0; i < widget.items.length; i++) {
      total += widget.widthOf(i) + (i > 0 ? _spacing : 0);
    }
    final arrows = PlatformDetection.useDesktopUi && total > m.size.width + 1;
    final title = widget.title;
    final row = FluxerCascade(
      id: widget.id,
      firstShown: _firstShown,
      builder: (context, wrap) => LockedFocusRow<T>(
      items: widget.items,
      itemKey: widget.itemKey,
      hubKey: 'fluxer-new-home:${widget.id}',
      controller: _scroll,
      focusNode: widget.focusNode,
      height: widget.height + around * 2,
      itemExtent: widget.widthOf(0),
      itemExtentOf: widget.widthOf,
      itemSpacing: _spacing,
      clipBehavior: Clip.none,
      padding: EdgeInsets.only(left: m.left, right: m.right, top: around, bottom: around),
      onVerticalNavigation: widget.onVertical,
      onLeftEdge: FluxerPhoneMenu.enterRail,
      onIndexChanged: (_, item) => widget.onSelected?.call(item),
      onTap: (_, item) => widget.onTap(item),
      onLongPress: widget.onLongPress == null ? null : (_, item) => widget.onLongPress!(item),
      itemBuilder: (context, item, index, focused) {
        _built(index);
        return wrap(index, widget.itemBuilder(context, item, index, focused));
      },
    ));
    final buttons = !arrows
        ? null
        : ExcludeFocus(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (icon, direction) in const [(Icons.chevron_left_rounded, -1), (Icons.chevron_right_rounded, 1)])
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: math.max(22, 30 * m.k),
                    color: AppColorScheme.onBackground.withValues(alpha: 0.75),
                    onPressed: () => _slide(direction),
                    icon: Icon(icon),
                  ),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          SizedBox(
            height: math.max(m.title * 1.5, buttons == null ? 0 : 40),
            child: Padding(
              padding: EdgeInsets.only(left: m.left, right: m.right),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: fluxerRowTitle(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: m.title, height: 1.2, fontWeight: FontWeight.w700, color: AppColorScheme.onBackground),
                      ),
                    ),
                  ),
                  ?buttons,
                ],
              ),
            ),
          ),
        SizedBox(height: widget.top),
        if (title == null && buttons != null)
          Stack(
            clipBehavior: Clip.none,
            children: [row, Positioned(right: m.right, top: 0, child: buttons)],
          )
        else
          row,
      ],
    );
  }
}
