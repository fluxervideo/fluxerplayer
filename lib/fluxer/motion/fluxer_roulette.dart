// FluxerPlayer: «Sorpréndeme» como una ruleta: las carátulas pasan deprisa,
// frenan y se paran en la elegida. OK, tocar o Atrás se la salta.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/bounded_network_image.dart';
import '../../util/focus/dpad_keys.dart';
import '../sound/fluxer_sounds.dart';

class FluxerRoulette extends StatefulWidget {
  const FluxerRoulette({super.key, required this.posters, required this.onDone});

  /// La primera es la elegida.
  final List<String> posters;
  final VoidCallback onDone;

  /// Con menos no parece una ruleta.
  static const least = 3;

  @override
  State<FluxerRoulette> createState() => _FluxerRouletteState();
}

class _FluxerRouletteState extends State<FluxerRoulette> with SingleTickerProviderStateMixin {
  static const _turns = 24;
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 3300));
  bool _asked = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    FluxerSounds.prepare(const [FluxerSound.roulette]);
    unawaited(_start());
  }

  Future<void> _start() async {
    // Que no gire con huecos, pero sin hacer esperar.
    await Future.any([
      Future.wait([for (final url in widget.posters) BoundedNetworkImage.precache(context, url, layoutWidth: 260, maxWidth: 520)]),
      Future<void>.delayed(const Duration(milliseconds: 900)),
    ]);
    if (!mounted) return;
    FluxerSounds.play(FluxerSound.roulette);
    await _spin.forward().orCancel.catchError((Object _) {});
    if (mounted) _finish();
  }

  @override
  void dispose() {
    if (!_done) FluxerSounds.stop(const [FluxerSound.roulette]);
    _spin.dispose();
    super.dispose();
  }

  void _finish() {
    if (_done) return;
    _done = true;
    if (_spin.value < 0.8) FluxerSounds.stop(const [FluxerSound.roulette]);
    widget.onDone();
  }

  /// Deprisa al principio, frenando cada vez más; el último tramo queda para
  /// ver la elegida parada.
  double get _at => _turns * (1 - math.pow(1 - (_spin.value / 0.8).clamp(0.0, 1.0), 3.4).toDouble());

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event.logicalKey.isBackKey || event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey.isSelectKey) _finish();
          return KeyEventResult.handled;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _finish,
          child: LayoutBuilder(
            builder: (context, box) {
              final height = math.min(box.maxHeight * 0.62, box.maxWidth * 0.56 * 1.5);
              final width = height / 1.5;
              final step = width * 1.12;
              return ClipRect(
                child: AnimatedBuilder(
                  animation: _spin,
                  builder: (_, _) {
                    final at = _at;
                    final still = ((_spin.value - 0.8) / 0.12).clamp(0.0, 1.0);
                    final center = at.round();
                    final around = (box.maxWidth / step / 2).ceil() + 1;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        // La del centro, la última: queda encima al crecer.
                        for (final i in [for (var d = around; d > 0; d--) ...[center - d, center + d], center])
                          _poster(i, i - at, width, height, step, i == _turns ? still : 0, still),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
      );

  Widget _poster(int i, double away, double width, double height, double step, double chosen, double still) {
    final url = widget.posters[(i - _turns) % widget.posters.length];
    final near = (1 - away.abs()).clamp(0.0, 1.0);
    return Transform.translate(
      key: ValueKey(i),
      offset: Offset(away * step, 0),
      child: Transform.scale(
        scale: 0.84 + 0.16 * near + 0.08 * Curves.easeOutBack.transform(chosen),
        child: Opacity(
          opacity: (0.45 + 0.55 * near) * (chosen > 0 ? 1 : 1 - still * 0.7),
          child: Container(
            width: width,
            height: height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [if (chosen > 0) BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.6 * chosen), blurRadius: 40, spreadRadius: 4)],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: chosen > 0 ? Border.all(color: AppColorScheme.accent.withValues(alpha: chosen), width: 4) : null,
            ),
            child: BoundedNetworkImage(imageUrl: url, maxWidth: 520, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}
