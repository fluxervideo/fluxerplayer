// FluxerPlayer: las animaciones propias y su interruptor (Ajustes →
// FluxerPlayer). Apagado, la app entera las da por desactivadas, como con la
// opción de accesibilidad del aparato: tampoco hay nieve ni luces que parpadeen.

import 'package:flutter/material.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';
import '../../util/device_performance.dart';
import '../../util/platform_detection.dart';

class FluxerMotion {
  FluxerMotion._();

  /// Con poca memoria vienen apagadas; se pueden encender.
  static final preference = Preference<bool>(
    key: 'fluxer_animations',
    defaultValue: !deviceMemoryLooksLow(PlatformDetection.deviceMemory),
  );

  static bool wanted(UserPreferences prefs) => prefs.get(preference);

  static bool on(BuildContext context) => !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  /// Lo que tarda en aparecer una carátula que no estaba ya cargada.
  static Duration imageFade(BuildContext context) => on(context) ? const Duration(milliseconds: 220) : Duration.zero;
}

/// Pasa de 0 a 1 una vez. Tapado por otra pantalla, espera a que se vea.
class FluxerOnce extends StatefulWidget {
  const FluxerOnce({
    super.key,
    required this.duration,
    required this.builder,
    this.delay = Duration.zero,
    this.curve = Curves.easeOutCubic,
    this.play = true,
    this.onDone,
    this.child,
  });

  final Duration duration;
  final Duration delay;
  final Curve curve;

  /// Sin ella, ya terminada.
  final bool play;
  final VoidCallback? onDone;
  final Widget Function(BuildContext context, Animation<double> animation, Widget? child) builder;
  final Widget? child;

  @override
  State<FluxerOnce> createState() => _FluxerOnceState();
}

class _FluxerOnceState extends State<FluxerOnce> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: widget.delay + widget.duration)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone?.call();
    });
  late final _animation = CurvedAnimation(
    parent: _controller,
    curve: Interval(widget.delay.inMicroseconds / _atLeastOne(_controller.duration!.inMicroseconds), 1, curve: widget.curve),
  );
  bool _started = false;

  static int _atLeastOne(int value) => value < 1 ? 1 : value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    if (!widget.play || !FluxerMotion.on(context)) {
      _started = true;
      _controller.value = 1;
    } else if (TickerMode.valuesOf(context).enabled) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _animation, widget.child);
}

/// Aparece desde [offset] a la vez que se funde.
class FluxerReveal extends StatelessWidget {
  const FluxerReveal({super.key, required this.animation, required this.child, this.offset = const Offset(0, 24)});

  final Animation<double> animation;
  final Offset offset;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          builder: (_, child) => Transform.translate(offset: offset * (1 - animation.value), child: child),
          child: child,
        ),
      );
}

/// Una luz que cruza [child] una vez.
class FluxerShine extends StatelessWidget {
  const FluxerShine({super.key, required this.child, this.delay = const Duration(milliseconds: 700)});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    if (!FluxerMotion.on(context)) return child;
    return FluxerOnce(
      delay: delay,
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      builder: (_, animation, child) => AnimatedBuilder(
        animation: animation,
        builder: (_, child) {
          final t = animation.value;
          final idle = t <= 0 || t >= 1;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (rect) => fluxerSweep(idle ? 0 : t, idle ? 0 : 0.75).createShader(rect),
            child: child,
          );
        },
        child: child,
      ),
      child: child,
    );
  }
}

/// La franja de luz, por donde va en [t] (0 a 1).
LinearGradient fluxerSweep(double t, double strength) {
  final at = -0.35 + t * 1.7;
  double stop(double value) => value.clamp(0.0, 1.0);
  const none = Color(0x00FFFFFF);
  return LinearGradient(
    begin: const Alignment(-1, -0.25),
    end: const Alignment(1, 0.25),
    colors: [none, none, Colors.white.withValues(alpha: at <= -0.2 || at >= 1.2 ? 0 : strength), none, none],
    stops: [0, stop(at - 0.18), stop(at), stop(at + 0.18), 1],
  );
}
