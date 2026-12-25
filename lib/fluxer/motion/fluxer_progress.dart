// FluxerPlayer: en «Continuar viendo», la barra crece desde donde estaba hasta
// donde se ha dejado.

import 'package:flutter/material.dart';

import 'fluxer_motion.dart';

class FluxerProgress extends StatefulWidget {
  const FluxerProgress({super.key, required this.id, required this.value, required this.builder});

  /// Qué es, para recordar por dónde iba. Null: sin animar.
  final String? id;

  /// De 0 a 1.
  final double value;

  /// [moving]: aún no ha llegado a [value].
  final Widget Function(BuildContext context, double value, bool moving) builder;

  @override
  State<FluxerProgress> createState() => _FluxerProgressState();
}

class _FluxerProgressState extends State<FluxerProgress> with SingleTickerProviderStateMixin {
  static final _seen = <String, double>{};
  static const _run = Interval(0.25, 1, curve: Curves.easeInOutCubic);

  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500), value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _settle();
    });
  late double _from = widget.value;
  bool _waiting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _check();
  }

  @override
  void didUpdateWidget(FluxerProgress old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _controller.value = 1;
      _waiting = false;
      _from = widget.value;
    } else if (_controller.isAnimating) {
      return;
    }
    _check();
  }

  void _settle() {
    final id = widget.id;
    if (id != null) _seen[id] = widget.value;
    _waiting = false;
  }

  void _check() {
    if (_controller.isAnimating) return;
    final before = _seen[widget.id];
    if (before == null || (before - widget.value).abs() < 0.004 || !FluxerMotion.on(context)) return _settle();
    _from = before;
    // Tapada (al salir del vídeo aún no se ve): espera quieta donde estaba.
    if (_waiting = !TickerMode.valuesOf(context).enabled) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (!_waiting && !_controller.isAnimating) return widget.builder(context, widget.value, false);
          final t = _waiting ? 0.0 : _run.transform(_controller.value);
          return widget.builder(context, _from + (widget.value - _from) * t, true);
        },
      );
}
