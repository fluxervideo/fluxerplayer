// FluxerPlayer: test de rendimiento, al lado del de velocidad.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/screens/settings/settings_app_bar.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_tile.dart';
import 'fluxer_performance.dart';
import 'fluxer_performance_run.dart';

class FluxerPerformanceScreen extends StatefulWidget {
  const FluxerPerformanceScreen({super.key, @visibleForTesting this.run = FluxerPerformanceRun.open});

  final Future<FluxerPerformanceResult?> Function(BuildContext context) run;

  @override
  State<FluxerPerformanceScreen> createState() => _FluxerPerformanceScreenState();
}

class _FluxerPerformanceScreenState extends State<FluxerPerformanceScreen> {
  FluxerPerformanceResult? _result;
  int? _last;
  bool _running = false;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    unawaited(FluxerPerformance.last().then((score) {
      if (mounted && _result == null) setState(() => _last = score);
    }));
  }

  Future<void> _start() async {
    if (_running) return;
    _running = true;
    final before = _result?.score ?? _last;
    final result = await widget.run(context);
    _running = false;
    if (result != null) unawaited(FluxerPerformance.save(result));
    if (!mounted) return;
    setState(() {
      _stopped = result == null;
      _result = result ?? _result;
      if (result != null) _last = before;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final result = _result;
    final soft = AppColorScheme.onSurface.withValues(alpha: 0.75);
    return RequestInitialFocus(
      child: Scaffold(
        appBar: buildSettingsAppBar(context, Text(s.performanceTest)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (result == null)
              Text(s.performanceIntro, style: TextStyle(height: 1.35, color: AppColorScheme.onSurface.withValues(alpha: 0.8)))
            else
              ..._resultView(s, result, soft),
            if (_last case final last?) ...[
              const SizedBox(height: 12),
              Text(s.performanceLast(fluxerScore(last)), textAlign: result == null ? null : TextAlign.center, style: TextStyle(color: soft)),
            ],
            if (_stopped) ...[
              const SizedBox(height: 12),
              Text(s.performanceStopped, style: TextStyle(color: AppColorScheme.statusRequested)),
            ],
            const SizedBox(height: 20),
            FluxerTile(
              autofocus: true,
              leading: Icon(result == null ? Icons.play_arrow_rounded : Icons.refresh),
              title: Text(result == null ? s.performanceStart : s.speedTestAgain),
              onTap: _start,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _resultView(FluxerStrings s, FluxerPerformanceResult r, Color soft) {
    final (tone, icon, title, help) = switch (r.smoothness) {
      FluxerSmoothness.great => (AppColorScheme.statusAvailable, Icons.check_circle_outline, s.performanceGreat, s.performanceGreatHelp),
      FluxerSmoothness.fine => (const Color(0xFFF5A623), Icons.thumb_up_outlined, s.performanceFine, s.performanceFineHelp),
      FluxerSmoothness.poor => (AppColorScheme.statusRequested, Icons.warning_amber_rounded, s.performancePoor, s.performancePoorHelp),
    };
    return [
      const SizedBox(height: 8),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          fluxerScore(r.score),
          style: TextStyle(fontSize: 72, height: 1.1, fontWeight: FontWeight.w900, color: AppColorScheme.accent),
        ),
      ),
      Text(s.performancePoints, textAlign: TextAlign.center, style: TextStyle(color: soft)),
      const SizedBox(height: 20),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: tone, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tone)),
                const SizedBox(height: 4),
                Text(help, style: const TextStyle(height: 1.35)),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      for (final (label, value, color) in [
        if (r.uhd != null) (s.performanceUhd, r.uhd! ? s.performanceUhdYes : s.performanceUhdNo, r.uhd! ? AppColorScheme.statusAvailable : null),
        (s.performanceGraphics, fluxerScore(r.graphicsScore), null),
        (s.performanceCpu, fluxerScore(r.cpuScore), null),
        (s.performanceMemory, fluxerScore(r.memoryScore), null),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(label, style: TextStyle(color: soft))),
              Text(value, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: color)),
            ],
          ),
        ),
    ];
  }
}

/// 12.345: con el punto de los miles.
String fluxerScore(int score) => '$score'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');
