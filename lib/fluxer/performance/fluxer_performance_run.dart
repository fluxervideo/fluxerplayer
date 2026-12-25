// FluxerPlayer: el test de rendimiento en marcha, a pantalla completa. Primero
// mueve portadas como las de Inicio midiendo lo que cuesta dibujarlas; luego,
// con la pantalla quieta, el procesador y la memoria. Volver lo cancela.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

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
  bool _measuring = false;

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
    _measure(false);
    _lifecycle.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _measure(bool on) {
    if (on == _measuring) return;
    _measuring = on;
    on
        ? SchedulerBinding.instance.addTimingsCallback(_timings.addAll)
        : SchedulerBinding.instance.removeTimingsCallback(_timings.addAll);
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
      // Una vez sin contar: la primera, el aparato aún prepara los dibujos.
      await _scene.forward().orCancel;
      if (_over) return;
      _measure(true);
      await _scene.forward(from: 0).orCancel;
      await Future<void>.delayed(FluxerPerformanceRun._lastTimings);
      if (_over) return;
      _measure(false);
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

/// Un Inicio de mentira, siempre igual: los destacados al fondo y tres filas de
/// tarjetas con su imagen, su degradado y su texto, que se desplazan mientras
/// la elegida va cambiando. Como el de verdad, solo la elegida lleva sombra.
class FluxerPerformanceScene extends StatefulWidget {
  const FluxerPerformanceScene({super.key, required this.time});

  final Animation<double> time;

  @override
  State<FluxerPerformanceScene> createState() => _FluxerPerformanceSceneState();
}

class _FluxerPerformanceSceneState extends State<FluxerPerformanceScene> {
  static const _rows = 3, _perRow = 12, _steps = 12;

  late final ui.Image _hero = _paint(1280, 720, 0);
  late final List<ui.Image> _art = [for (var i = 0; i < 8; i++) _paint(480, 270, i + 1)];

  /// La elegida: cambia tres veces por segundo, como pasando con el mando.
  final _chosen = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    widget.time.addListener(_onTime);
  }

  @override
  void dispose() {
    widget.time.removeListener(_onTime);
    _chosen.dispose();
    _hero.dispose();
    for (final image in _art) {
      image.dispose();
    }
    super.dispose();
  }

  void _onTime() => _chosen.value = math.min((widget.time.value * _steps).floor(), _steps - 1);

  static ui.Image _paint(int width, int height, int seed) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(width.toDouble(), height.toDouble());
    final hue = seed * 43.0 % 360;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [HSVColor.fromAHSV(1, hue, 0.6, 0.85).toColor(), HSVColor.fromAHSV(1, (hue + 50) % 360, 0.8, 0.3).toColor()],
        ).createShader(Offset.zero & size),
    );
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(
        Offset(size.width * ((i * 37 + seed * 11) % 100) / 100, size.height * ((i * 53 + seed * 7) % 100) / 100),
        size.height * (0.12 + i * 0.05),
        Paint()..color = Colors.white.withValues(alpha: 0.1),
      );
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxWidth * 0.194).clamp(170.0, 420.0);
            final height = width * 0.565;
            final gap = width * 0.06;
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RawImage(image: _hero, fit: BoxFit.cover),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [AppColorScheme.background.withValues(alpha: 0.1), AppColorScheme.background],
                              stops: const [0, 0.8],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _moving(
                    (t) => Offset(0, box.maxHeight * (0.42 - 0.3 * t)),
                    OverflowBox(
                      alignment: Alignment.topLeft,
                      maxHeight: double.infinity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var row = 0; row < _rows; row++)
                            Padding(
                              padding: EdgeInsets.only(bottom: height * 0.3),
                              child: SizedBox(
                                height: height,
                                child: _moving(
                                  (t) => Offset(gap - (row.isEven ? t : 1 - t) * (width + gap) * 4, 0),
                                  OverflowBox(
                                    alignment: Alignment.topLeft,
                                    maxWidth: double.infinity,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (var i = 0; i < _perRow; i++)
                                          Padding(padding: EdgeInsets.only(right: gap), child: _card(row, i, width, height)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );

  Widget _moving(Offset Function(double t) offset, Widget child) => AnimatedBuilder(
        animation: widget.time,
        builder: (_, child) => Transform.translate(offset: offset(widget.time.value), child: child),
        child: child,
      );

  Widget _card(int row, int i, double width, double height) => RepaintBoundary(
        child: ValueListenableBuilder(
          valueListenable: _chosen,
          builder: (_, chosen, child) {
            final focused = row == chosen ~/ 4 && i == chosen % 4 + 2;
            return AnimatedScale(
              scale: focused ? 1.05 : 1,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: Container(
                width: width,
                height: height,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColorScheme.surface,
                  borderRadius: BorderRadius.circular(height * 0.066),
                  boxShadow: [if (focused) BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.4), blurRadius: 16, spreadRadius: 2)],
                ),
                child: child,
              ),
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              RawImage(image: _art[(row * 3 + i) % _art.length], fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00030815), Color(0x99030815), Color(0xF0030815)],
                    stops: [0.25, 0.6, 1],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: EdgeInsets.all(height * 0.09),
                  child: Text(
                    'Fluxer ${row * _perRow + i + 1}',
                    maxLines: 1,
                    style: TextStyle(fontSize: height * 0.115, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
