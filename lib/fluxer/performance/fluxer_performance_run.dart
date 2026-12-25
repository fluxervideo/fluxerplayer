// FluxerPlayer: el test de rendimiento en marcha, a pantalla completa. Primero
// mueve portadas como las de Inicio midiendo lo que cuesta dibujarlas; luego,
// con la pantalla quieta, el procesador y la memoria. Volver lo cancela.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../fluxer_strings.dart';
import 'fluxer_performance.dart';
import 'fluxer_performance_work.dart';

enum _Part { graphics, cpu, memory }

class FluxerPerformanceRun extends StatefulWidget {
  const FluxerPerformanceRun({super.key});

  /// El resultado; null si se cancela o no se ha podido medir.
  static Future<FluxerPerformanceResult?> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<FluxerPerformanceResult>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => const FluxerPerformanceRun(),
      ));

  static const sceneTime = Duration(seconds: 4);

  /// Lo que tarda en llegar la medida de las últimas imágenes.
  static const _lastTimings = Duration(milliseconds: 1200);

  @override
  State<FluxerPerformanceRun> createState() => _FluxerPerformanceRunState();
}

class _FluxerPerformanceRunState extends State<FluxerPerformanceRun> with SingleTickerProviderStateMixin {
  late final _scene = AnimationController(vsync: this, duration: FluxerPerformanceRun.sceneTime);
  late final AppLifecycleListener _lifecycle;
  final _timings = <FrameTiming>[];
  _Part _part = _Part.graphics;
  bool _over = false;

  @override
  void initState() {
    super.initState();
    // En segundo plano no se dibuja: no valdría.
    _lifecycle = AppLifecycleListener(onHide: () => _finish(null));
    unawaited(_run());
  }

  @override
  void dispose() {
    _over = true;
    SchedulerBinding.instance.removeTimingsCallback(_timings.addAll);
    _lifecycle.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _finish(FluxerPerformanceResult? result) {
    if (_over) return;
    _over = true;
    Navigator.of(context).pop(result);
  }

  Future<void> _run() async {
    try {
      // Que la pantalla de antes acabe de irse.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (_over) return;
      SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
      await _scene.forward().orCancel;
      await Future<void>.delayed(FluxerPerformanceRun._lastTimings);
      if (_over) return;
      SchedulerBinding.instance.removeTimingsCallback(_timings.addAll);
      final drawn = fluxerFrameCost([
        for (final t in _timings) (build: t.buildDuration.inMicroseconds, raster: t.rasterDuration.inMicroseconds),
      ]);
      if (drawn == null) return _finish(null);

      setState(() => _part = _Part.cpu);
      final cpu = await fluxerCpuTest(1500);
      if (_over) return;
      final cpuAll = await fluxerCpuAllTest(1500, Platform.numberOfProcessors.clamp(1, 8));
      if (_over) return;
      setState(() => _part = _Part.memory);
      final memory = await fluxerMemoryTest(800);
      _finish(FluxerPerformanceResult(
        frameMs: drawn.ms,
        smooth: drawn.smooth,
        cpu: cpu,
        cpuAll: cpuAll,
        memory: memory,
        uhd: FluxerPerformance.supportsUhd,
      ));
    } catch (_) {
      _finish(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: Focus(
        autofocus: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_part == _Part.graphics) FluxerPerformanceScene(time: _scene),
            Align(
              alignment: _part == _Part.graphics ? Alignment.bottomCenter : Alignment.center,
              child: Container(
                margin: const EdgeInsets.all(28),
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(16)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      switch (_part) {
                        _Part.graphics => s.performanceGraphicsNow,
                        _Part.cpu => s.performanceCpuNow,
                        _Part.memory => s.performanceMemoryNow,
                      },
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_part.index + 1} / ${_Part.values.length} · ${s.performanceDontLeave}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo normal que cuesta una imagen (la del medio) y cuántas de cada cien
/// llegan a tiempo. Las primeras no cuentan: ahí se prepara la escena.
@visibleForTesting
({double ms, int smooth})? fluxerFrameCost(List<({int build, int raster})> frames) {
  const budget = 1e6 / 60;
  final counted = frames.skip(15).toList();
  // Un aparato muy lento dibuja pocas, pero alguna; sin ellas no hay medida.
  if (counted.length < 5) return null;
  final costs = [for (final f in counted) f.build + f.raster]..sort();
  final onTime = counted.where((f) => f.build <= budget && f.raster <= budget).length;
  return (ms: costs[costs.length ~/ 2] / 1000, smooth: (onTime * 100 / counted.length).round());
}

/// Filas de portadas que van y vienen, con sus sombras, degradados y textos,
/// y una que crece, como al moverse por Inicio. Siempre igual en todos.
class FluxerPerformanceScene extends StatelessWidget {
  const FluxerPerformanceScene({super.key, required this.time});

  final Animation<double> time;

  static const _rows = 4, _perRow = 14;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final height = box.maxHeight / (_rows - 0.6);
            final width = height * 0.62;
            return AnimatedBuilder(
              animation: time,
              builder: (context, _) {
                final t = time.value;
                return ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(-1 + t, -1),
                            end: Alignment(1, 1 - t),
                            colors: [AppColorScheme.accent.withValues(alpha: 0.45), AppColorScheme.background, AppColorScheme.background],
                          ),
                        ),
                      ),
                      for (var row = 0; row < _rows; row++)
                        for (var i = 0; i < _perRow; i++) _card(row, i, t, width, height, box.maxWidth),
                    ],
                  ),
                );
              },
            );
          },
        ),
      );

  Widget _card(int row, int i, double t, double width, double height, double screen) {
    final wave = math.sin(t * math.pi * 4 + row);
    final left = (i - 2) * width * 1.08 + wave * width * (row.isEven ? 2 : -2);
    if (left > screen + width || left < -2 * width) return const SizedBox.shrink();
    final grown = 1 + 0.12 * math.max(0, math.sin(t * math.pi * 8 - i * 0.9 - row));
    final hue = (row * 67 + i * 29) % 360;
    return Positioned(
      left: left,
      top: (row - 0.25) * height - t * height * 0.4,
      width: width,
      height: height * 0.94,
      child: Transform.scale(
        scale: grown,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 14 * grown, offset: const Offset(0, 6))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        HSVColor.fromAHSV(1, hue.toDouble(), 0.6, 0.85).toColor(),
                        HSVColor.fromAHSV(1, (hue + 50) % 360, 0.8, 0.35).toColor(),
                      ],
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                ),
                Opacity(
                  opacity: 0.55 + 0.4 * (wave + 1) / 2,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: EdgeInsets.all(width * 0.08),
                      child: Text(
                        'Fluxer ${row * _perRow + i + 1}',
                        maxLines: 1,
                        style: TextStyle(fontSize: width * 0.12, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
