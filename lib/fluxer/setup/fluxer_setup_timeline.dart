// FluxerPlayer: los pasos del asistente en una línea, arriba del todo.

import 'package:flutter/material.dart';

import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import 'fluxer_setup_welcome.dart';

class FluxerSetupTimeline extends StatelessWidget {
  const FluxerSetupTimeline({super.key, required this.steps, required this.current});

  final List<String> steps;

  /// Desde 0; -1, aún sin empezar.
  final int current;

  @override
  Widget build(BuildContext context) {
    final phone = PlatformDetection.useMobileUi;
    final s = FluxerStrings.of(context);
    return Semantics(
      label: current < 0 ? null : s.setupStepOf(current + 1, steps.length),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (var i = 0; i < steps.length; i++) Expanded(child: _step(i, phone))],
      ),
    );
  }

  /// En la bienvenida, señalado el primero.
  Widget _step(int i, bool phone) {
    const accent = FluxerSetupBrand.accent;
    const pending = FluxerSetupBrand.muted;
    final done = i < current;
    final now = i == (current < 0 ? 0 : current);
    final size = phone ? 24.0 : 28.0;
    Widget line(bool shown, bool reached) => Expanded(
          child: shown ? Container(height: 2, color: reached ? accent : pending) : const SizedBox(),
        );
    return Column(
      children: [
        Row(
          children: [
            line(i > 0, i <= current),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: size,
              height: size,
              margin: EdgeInsets.symmetric(horizontal: phone ? 4 : 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: done || now ? accent : pending, width: 2)),
              child: done
                  ? Icon(Icons.check_rounded, size: size * 0.6, color: accent)
                  : Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontFamily: fluxerSetupFont,
                        color: now ? accent : Colors.white,
                        fontSize: 13,
                        height: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            line(i < steps.length - 1, i < current),
          ],
        ),
        // En el móvil no caben: el título ya dice cuál es.
        if (!phone) ...[
          const SizedBox(height: 4),
          Text(
            steps[i],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: 12, fontWeight: now ? FontWeight.w800 : FontWeight.w500),
          ),
        ],
      ],
    );
  }
}
