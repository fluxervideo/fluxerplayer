// FluxerPlayer: un número que cuenta hasta llegar.

import 'package:flutter/material.dart';

import 'fluxer_motion.dart';

class FluxerCount extends StatefulWidget {
  const FluxerCount({super.key, required this.value, required this.builder, this.from, this.delay = Duration.zero, this.duration = const Duration(milliseconds: 700)});

  final int value;

  /// Desde dónde cuenta la primera vez; sin él, ya puesto.
  final int? from;
  final Duration delay;
  final Duration duration;
  final Widget Function(BuildContext context, int value) builder;

  @override
  State<FluxerCount> createState() => _FluxerCountState();
}

class _FluxerCountState extends State<FluxerCount> {
  late int _from = widget.from ?? widget.value;

  @override
  void didUpdateWidget(FluxerCount old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _from = old.value;
  }

  @override
  Widget build(BuildContext context) => FluxerOnce(
        key: ValueKey((_from, widget.value)),
        play: _from != widget.value,
        delay: widget.delay,
        duration: widget.duration,
        builder: (_, animation, _) => AnimatedBuilder(
          animation: animation,
          builder: (context, _) => widget.builder(context, (_from + (widget.value - _from) * animation.value).round()),
        ),
      );
}
