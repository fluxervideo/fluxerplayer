import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../util/focus/input_mode_tracker.dart';

/// Al enfocar algo de dentro con el mando, la lista vertical se desplaza hasta
/// que se ve entero: el póster con lo que crece y su texto. Flutter solo
/// enseña lo que tiene el foco, y el título queda fuera.
class FluxerRevealCell extends StatelessWidget {
  const FluxerRevealCell({super.key, this.growth = 0, required this.child});

  /// Lo que crece hacia arriba la tarjeta enfocada.
  final double growth;
  final Widget child;

  static const double _bottomMargin = 12;

  void _reveal(BuildContext context) {
    if (InputModeTracker.pointerIsLive(context)) return;
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    final box = context.findRenderObject();
    if (position == null || !position.hasContentDimensions || box is! RenderBox || !box.hasSize) return;
    // El hueco vertical, aunque haya una fila horizontal de por medio.
    var viewport = RenderAbstractViewport.maybeOf(box);
    while (viewport is RenderViewportBase && viewport.axis != Axis.vertical) {
      viewport = RenderAbstractViewport.maybeOf(viewport.parent);
    }
    if (viewport == null) return;
    final rect = Rect.fromLTRB(0, -growth, box.size.width, box.size.height + _bottomMargin);
    final atTop = viewport.getOffsetToReveal(box, 0, rect: rect).offset;
    final atBottom = viewport.getOffsetToReveal(box, 1, rect: rect).offset;
    // Si no cabe entero, manda el texto de abajo.
    final target = position.pixels < atBottom || atTop < atBottom
        ? atBottom
        : position.pixels > atTop
            ? atTop
            : position.pixels;
    final clamped = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((clamped - position.pixels).abs() > 0.5) position.jumpTo(clamped);
  }

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused) _reveal(context);
        },
        child: child,
      );
}
