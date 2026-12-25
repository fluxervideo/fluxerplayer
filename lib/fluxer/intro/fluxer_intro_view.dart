// FluxerPlayer: la cortinilla (FluxerIntro) sobre el reproductor, con su sonido.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:media_kit/media_kit.dart';
import 'package:playback_core/playback_core.dart';

import '../../playback/mpv_player_registry.dart';
import '../../preference/user_preferences.dart';
import '../../util/platform_detection.dart';
import 'fluxer_intro.dart';
import 'fluxer_intro_painter.dart';

class FluxerIntroView extends StatefulWidget {
  const FluxerIntroView({super.key});

  @override
  State<FluxerIntroView> createState() => _FluxerIntroViewState();
}

class _FluxerIntroViewState extends State<FluxerIntroView> with SingleTickerProviderStateMixin {
  static const _sound = 'asset:///assets/fluxer/intro/flujo.mp3';

  /// Lo que se espera al sonido para ir a la vez; después empieza sin él.
  static const _soundWait = Duration(milliseconds: 600);

  static final _passKeys = {
    LogicalKeyboardKey.goBack,
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.browserBack,
    LogicalKeyboardKey.gameButtonB,
    LogicalKeyboardKey.audioVolumeUp,
    LogicalKeyboardKey.audioVolumeDown,
    LogicalKeyboardKey.audioVolumeMute,
  };
  static final _skipKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.mediaPlay,
    LogicalKeyboardKey.mediaPlayPause,
    LogicalKeyboardKey.mediaFastForward,
  };

  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<FluxerIntroTime>((at: 0, waiting: 0));
  Duration _last = Duration.zero;
  Player? _player;
  FluxerIntroHold? _showing;
  FluxerIntroArt? _art;

  /// La tecla que la ha saltado: al soltarla no debe pausar la película.
  LogicalKeyboardKey? _held;

  @override
  void initState() {
    super.initState();
    FluxerIntro.views++;
    FluxerIntro.current.addListener(_changed);
    FocusManager.instance.addEarlyKeyEventHandler(_key);
  }

  @override
  void dispose() {
    FluxerIntro.current.removeListener(_changed);
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
    FluxerIntro.views--;
    _showing?.cancel();
    _silence();
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final now = FluxerIntro.current.value;
    if (_ticker.isActive) _ticker.stop();
    _silence();
    _time.value = (at: 0, waiting: 0);
    _last = Duration.zero;
    setState(() => _showing = now);
    if (now != null) {
      _art ??= FluxerIntroArt(light: PlatformDetection.isTV);
      unawaited(_start(now));
    } else {
      _art = null;
    }
  }

  Future<void> _start(FluxerIntroHold hold) async {
    try {
      final player = _player = MpvPlayerRegistry.instance.create();
      await player.open(Media(_sound)).timeout(_soundWait);
    } catch (_) {}
    if (mounted && identical(_showing, hold) && !_ticker.isActive) unawaited(_ticker.start());
  }

  void _silence() {
    final player = _player;
    _player = null;
    if (player != null) unawaited(MpvPlayerRegistry.instance.dispose(player).catchError((_) {}));
  }

  /// Antes de irse a negro espera, con el logo latiendo, a que haya vídeo.
  void _tick(Duration elapsed) {
    final step = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    final (:at, :waiting) = _time.value;
    final next = at + step;
    if (next >= FluxerIntroArt.length) {
      _showing?.cancel();
    } else if (next >= FluxerIntroArt.holdAt && at <= FluxerIntroArt.holdAt && _showing?.isReady == false) {
      _time.value = (at: FluxerIntroArt.holdAt, waiting: waiting + step);
    } else {
      _time.value = (at: next, waiting: waiting);
    }
  }

  /// Volver y el volumen siguen su camino; lo demás no llega al reproductor.
  KeyEventResult _key(KeyEvent event) {
    final key = event.logicalKey;
    if (key == _held) {
      if (event is KeyUpEvent) _held = null;
      return KeyEventResult.handled;
    }
    if (_showing == null || _passKeys.contains(key)) return KeyEventResult.ignored;
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event is KeyDownEvent && _skipKeys.contains(key)) {
      _held = key;
      _showing?.cancel();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    if (_showing == null || art == null) return const SizedBox.shrink();
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _showing?.cancel,
        child: ExcludeSemantics(
          child: RepaintBoundary(child: CustomPaint(painter: FluxerIntroPainter(art, _time), size: Size.infinite)),
        ),
      ),
    );
  }
}

/// La carga de siempre, pero solo si tarda.
class FluxerIntroLateLoading extends StatefulWidget {
  const FluxerIntroLateLoading({super.key, required this.child});

  final Widget child;

  static bool get wanted =>
      GetIt.instance.isRegistered<UserPreferences>() && GetIt.instance<UserPreferences>().get(FluxerIntro.preference);

  @override
  State<FluxerIntroLateLoading> createState() => _FluxerIntroLateLoadingState();
}

class _FluxerIntroLateLoadingState extends State<FluxerIntroLateLoading> {
  bool _late = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () => setState(() => _late = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: Colors.black, child: _late ? widget.child : const SizedBox.expand());
}
