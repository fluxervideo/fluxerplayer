// FluxerPlayer: en Inicio, al elegir una saga salen sus portadas en abanico por
// detrás, como cartas.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/models/aggregated_item.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../sagas/fluxer_sagas.dart';
import 'fluxer_motion.dart';

class FluxerSagaFan extends StatefulWidget {
  const FluxerSagaFan({super.key, required this.item, required this.focused, required this.width, required this.height, required this.child});

  final AggregatedItem item;
  final bool focused;

  /// Lo que mide la portada, desde arriba.
  final double width;
  final double height;
  final Widget child;

  static bool applies(AggregatedItem item) => item.rawData['FluxerSaga'] == true && (item.tmdbId ?? '').isNotEmpty;

  @visibleForTesting
  static Future<List<String>> Function(AggregatedItem item) postersOf = _postersOf;

  static Future<List<String>> _postersOf(AggregatedItem item) async {
    final loaded = await FluxerSagas.loadByTmdb(item.tmdbId!);
    final id = item.rawData['FluxerSagaId'];
    if (loaded == null) return const [];
    final saga = [loaded, ...loaded.others].where((s) => s.id == id).firstOrNull ?? loaded;
    return [for (final part in saga.parts) ?part.poster].take(4).toList();
  }

  @override
  State<FluxerSagaFan> createState() => _FluxerSagaFanState();
}

class _FluxerSagaFanState extends State<FluxerSagaFan> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 200),
  );
  Timer? _wait;
  List<String> _posters = const [];

  @override
  void initState() {
    super.initState();
    if (widget.focused) _ask();
  }

  @override
  void didUpdateWidget(FluxerSagaFan old) {
    super.didUpdateWidget(old);
    if (old.focused == widget.focused) return;
    widget.focused ? _ask() : _close();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _open.dispose();
    super.dispose();
  }

  void _close() {
    _wait?.cancel();
    _open.reverse();
  }

  /// Pasando de largo no se pide nada.
  void _ask() {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted || !FluxerMotion.on(context)) return;
      if (_posters.isEmpty) {
        final posters = await FluxerSagaFan.postersOf(widget.item);
        if (!mounted || posters.length < 2) return;
        setState(() => _posters = posters);
      }
      if (widget.focused) unawaited(_open.forward());
    });
  }

  /// A cada lado, de fuera adentro: giro, cuánto se aparta y cuánto sube.
  static const _spots = [(-0.26, -0.3, 0.10), (0.26, 0.3, 0.10), (-0.13, -0.16, 0.15), (0.13, 0.16, 0.15)];

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: [
          if (_posters.isNotEmpty)
            Positioned(
              left: 0,
              top: 0,
              width: widget.width,
              height: widget.height,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _open,
                  builder: (_, _) {
                    if (_open.value == 0) return const SizedBox.shrink();
                    final t = _open.status == AnimationStatus.reverse ? _open.value : Curves.easeOutBack.transform(_open.value);
                    return Stack(
                      clipBehavior: Clip.none,
                      fit: StackFit.expand,
                      children: [
                        for (final (i, url) in _posters.indexed)
                          Transform.translate(
                            offset: Offset(_spots[i].$2 * widget.width, -_spots[i].$3 * widget.height) * t,
                            child: Transform.rotate(
                              angle: _spots[i].$1 * t,
                              alignment: Alignment.bottomCenter,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: BoundedNetworkImage(imageUrl: url, maxWidth: 400, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          widget.child,
        ],
      );
}
