// FluxerPlayer: pasar el ratón por una opción la marca igual que llegar a ella
// con el teclado o el mando (asistente, temas y sagas).

import 'dart:async';

import 'package:flutter/widgets.dart';

class FluxerHoverFocus extends StatefulWidget {
  const FluxerHoverFocus({super.key, required this.child});

  /// Lo que se puede enfocar (una sola cosa).
  final Widget child;

  /// Cierto mientras el foco cambia por el ratón: la lista no se mueve, que lo
  /// de debajo del ratón sería otra cosa.
  static bool changing = false;

  @override
  State<FluxerHoverFocus> createState() => _FluxerHoverFocusState();
}

class _FluxerHoverFocusState extends State<FluxerHoverFocus> {
  final _node = FocusNode(debugLabel: 'fluxer_hover', canRequestFocus: false, skipTraversal: true);

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  void _take() {
    if (_node.hasFocus) return;
    final target = _node.descendants.where((n) => n.canRequestFocus).firstOrNull;
    if (target == null) return;
    FluxerHoverFocus.changing = true;
    target.requestFocus();
    scheduleMicrotask(() => FluxerHoverFocus.changing = false);
  }

  // onHover y no onEnter: solo si se mueve el ratón, no si la lista se
  // desplaza con el teclado por debajo de él.
  @override
  Widget build(BuildContext context) => MouseRegion(
        opaque: false,
        onHover: (_) => _take(),
        child: Focus(focusNode: _node, child: widget.child),
      );
}
