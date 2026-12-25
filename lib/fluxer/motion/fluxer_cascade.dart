// FluxerPlayer: al abrir Inicio y al volver, las tarjetas de cada fila suben
// una tras otra. Una fila no lo repite al salir y entrar en la pantalla.

import 'package:flutter/material.dart';

import 'fluxer_motion.dart';

class FluxerCascadeController extends ChangeNotifier {
  final _seen = <String>{};

  /// La fila que no entra al volver: la de la tarjeta que se había abierto.
  String? _except;

  bool _first(String row) => _seen.add(row);

  void replay({String? except}) {
    _except = except;
    notifyListeners();
  }
}

class FluxerCascadeScope extends InheritedWidget {
  const FluxerCascadeScope({super.key, required this.controller, required super.child});

  final FluxerCascadeController controller;

  static FluxerCascadeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FluxerCascadeScope>()?.controller;

  @override
  bool updateShouldNotify(FluxerCascadeScope old) => !identical(old.controller, controller);
}

/// Una fila: [builder] envuelve cada tarjeta con lo que le da.
class FluxerCascade extends StatefulWidget {
  const FluxerCascade({super.key, required this.id, required this.firstShown, required this.builder});

  final String id;

  /// La primera tarjeta a la vista, para empezar por ella.
  final int Function() firstShown;
  final Widget Function(BuildContext context, Widget Function(int index, Widget card) wrap) builder;

  @override
  State<FluxerCascade> createState() => _FluxerCascadeState();
}

class _FluxerCascadeState extends State<FluxerCascade> with SingleTickerProviderStateMixin {
  static const _steps = 9;
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 720), value: 1);
  FluxerCascadeController? _controller;
  int _from = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = FluxerCascadeScope.maybeOf(context);
    if (identical(controller, _controller)) return;
    _controller?.removeListener(_again);
    _controller = controller?..addListener(_again);
    if (controller != null && controller._first(widget.id)) _play();
  }

  @override
  void dispose() {
    _controller?.removeListener(_again);
    _enter.dispose();
    super.dispose();
  }

  void _again() {
    if (_controller?._except != widget.id) _play();
  }

  void _play() {
    if (!mounted || !FluxerMotion.on(context)) return;
    _from = widget.firstShown();
    _enter.forward(from: 0);
  }

  Widget _wrap(int index, Widget card) => AnimatedBuilder(
        animation: _enter,
        builder: (_, child) {
          final order = (index - _from).clamp(0, _steps);
          final start = order / _steps * 0.5;
          final t = Curves.easeOutCubic.transform(((_enter.value - start) / 0.5).clamp(0.0, 1.0));
          return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 34 * (1 - t)), child: child));
        },
        child: card,
      );

  @override
  Widget build(BuildContext context) => widget.builder(context, _wrap);
}
