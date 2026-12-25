// FluxerPlayer: los sonidos de la app (Ajustes → FluxerPlayer → «Sonidos»):
// cortos y flojos, y siempre callados con un vídeo delante. Los de los menús,
// también si ya suena otra cosa.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:media_kit/media_kit.dart';
import 'package:playback_core/playback_core.dart';

import '../../playback/mpv_player_registry.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../../ui/navigation/destinations.dart';
import '../../util/device_performance.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import 'fluxer_sound_file.dart';

enum FluxerSoundMode {
  all,
  quiz,
  none;

  String label(FluxerStrings s) => switch (this) {
        all => s.soundsAll,
        quiz => s.soundsQuiz,
        none => s.soundsNone,
      };
}

enum FluxerSound {
  open('open'),
  back('back'),
  step0('step0'),
  step1('step1'),
  step2('step2'),
  step3('step3'),
  step4('step4'),
  achievement('achievement'),
  roulette('roulette'),
  notice('notice'),
  error('error'),
  quizMusic('quiz_music'),
  quizPick('quiz_pick'),
  quizRight('quiz_right'),
  quizWrong('quiz_wrong'),
  quizStreak('quiz_streak'),
  quizTick('quiz_tick'),
  quizTime('quiz_time'),
  quizEnd('quiz_end');

  const FluxerSound(this.file);
  final String file;

  static const steps = [step0, step1, step2, step3, step4];

  bool get ofQuiz => index >= quizMusic.index;
  bool get ofMenu => index <= step4.index;
}

/// Lo que de verdad suena; en las pruebas, otra.
abstract interface class FluxerSoundOutput {
  void prepare(FluxerSound sound);
  void play(FluxerSound sound);
  void music(bool on);
  void stop(Iterable<FluxerSound> sounds);

  /// Suena algo que no es de aquí: un tráiler, la música de una ficha…
  bool get busy;
}

abstract final class FluxerSounds {
  /// Con poca memoria, solo los del Quiz; se pueden encender todos.
  static final preference = EnumPreference<FluxerSoundMode>(
    key: 'fluxer_sounds',
    defaultValue: deviceMemoryLooksLow(PlatformDetection.deviceMemory) ? FluxerSoundMode.quiz : FluxerSoundMode.all,
    values: FluxerSoundMode.values,
  );

  /// El de moverse es el que más se repite: viene apagado.
  static final stepsPreference = Preference<bool>(key: 'fluxer_sounds_steps', defaultValue: false);

  /// Null: sin sonidos (aún no ha arrancado, o no se puede en este aparato).
  @visibleForTesting
  static FluxerSoundOutput? output;
  static bool get on => output != null;
  static PlaybackManager? _manager;

  static UserPreferences? get _prefs => GetIt.instance.isRegistered<UserPreferences>() ? GetIt.instance<UserPreferences>() : null;

  static void install(PlaybackManager manager) {
    _manager = manager;
    if (output != null || PlatformDetection.isApple || PlatformDetection.isAppleTV) return;
    output = _MpvSounds();
    FluxerMenuSounds.instance.listen();
    // Con el vídeo, nada abierto: que el aparato tenga la salida de sonido libre.
    PlayerRouteObserver.instance.isPlayerActive.addListener(() {
      if (PlayerRouteObserver.instance.isPlayerActive.value) output?.stop(FluxerSound.values);
    });
    AppLifecycleListener(onHide: () => output?.stop(FluxerSound.values));
  }

  static bool allowed(FluxerSound sound) {
    final prefs = _prefs;
    if (prefs == null || output == null || PlayerRouteObserver.instance.isPlayerActive.value) return false;
    final mode = prefs.get(preference);
    if (sound.ofQuiz) return mode != FluxerSoundMode.none && (sound != FluxerSound.quizMusic || !_playing);
    if (mode != FluxerSoundMode.all) return false;
    if (_playing || output!.busy) return false;
    return !FluxerSound.steps.contains(sound) || prefs.get(stepsPreference);
  }

  static bool get _playing => _manager?.state.isPlaying ?? false;

  static void prepare(Iterable<FluxerSound> sounds) {
    for (final sound in sounds) {
      if (allowed(sound)) output!.prepare(sound);
    }
  }

  static void play(FluxerSound sound) {
    if (allowed(sound)) output!.play(sound);
  }

  static void quizMusic(bool on) {
    if (!on || allowed(FluxerSound.quizMusic)) output?.music(on);
  }

  static void stop(Iterable<FluxerSound> sounds) => output?.stop(sounds);

  /// Se ha tocado el ajuste: lo que ya no toca se suelta.
  static void changed() => stop([
        for (final sound in FluxerSound.values)
          if (!allowed(sound)) sound,
      ]);
}

/// Los de moverse, abrir y volver.
class FluxerMenuSounds {
  FluxerMenuSounds._();
  static final instance = FluxerMenuSounds._();

  static const _arrowCounts = Duration(milliseconds: 150);
  static const _pushCounts = Duration(seconds: 1);
  static const _between = Duration(milliseconds: 70);

  final _clock = Stopwatch()..start();
  Duration _arrow = const Duration(days: -1);
  Duration _input = const Duration(days: -1);
  Duration _sounded = const Duration(days: -1);
  FocusNode? _focus;
  int _step = 0;
  bool _listening = false;

  void listen() {
    if (_listening) return;
    _listening = true;
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    FocusManager.instance.addListener(_onFocus);
  }

  @visibleForTesting
  void unlisten() {
    _listening = false;
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    FocusManager.instance.removeListener(_onFocus);
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    _input = _clock.elapsed;
    final key = event.logicalKey;
    if (key.isUpKey || key.isDownKey || key.isLeftKey || key.isRightKey) _arrow = _input;
    return false;
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerUpEvent) _input = _clock.elapsed;
  }

  void _onFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (identical(focus, _focus)) return;
    _focus = focus;
    if (focus == null || focus is FocusScopeNode || _clock.elapsed - _arrow > _arrowCounts) return;
    if (_say(FluxerSound.steps[_step % FluxerSound.steps.length])) _step++;
  }

  /// Solo lo que abre quien la usa, no lo que se abre solo.
  void opened() {
    if (_clock.elapsed - _input < _pushCounts) _say(FluxerSound.open);
  }

  void closed() => _say(FluxerSound.back);

  /// Dos a la vez (cerrar un menú y abrir una ficha) suenan como uno.
  bool _say(FluxerSound sound) {
    final now = _clock.elapsed;
    if (now - _sounded < _between || !FluxerSounds.allowed(sound)) return false;
    _sounded = now;
    FluxerSounds.play(sound);
    return true;
  }
}

class FluxerSoundObserver extends NavigatorObserver {
  static bool _counts(Route<dynamic> route) {
    final name = route.settings.name;
    return route is ModalRoute && (name == null || !Destinations.isPlayerRoute(name));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && _counts(route)) FluxerMenuSounds.instance.opened();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && _counts(route)) FluxerMenuSounds.instance.closed();
  }
}

class _Voice {
  _Voice(this.player, this.ready);
  final Player player;
  final Future<void> ready;
  Timer? idle;
}

class _MpvSounds implements FluxerSoundOutput {
  /// Los sueltos se cierran al rato; los de los menús se quedan a mano.
  static const _keep = Duration(seconds: 20);
  static const _fadeStep = Duration(milliseconds: 25);

  final _voices = <FluxerSound, _Voice>{};
  Timer? _fade;
  double _musicVolume = 0;

  @override
  bool get busy => MpvPlayerRegistry.instance.fluxerSounding(except: {for (final voice in _voices.values) voice.player});

  _Voice? _voice(FluxerSound sound) {
    if (_voices[sound] case final voice?) return voice;
    try {
      final player = MpvPlayerRegistry.instance.create(configuration: const PlayerConfiguration(libass: false));
      final voice = _voices[sound] = _Voice(player, _open(player, sound));
      return voice;
    } catch (e) {
      debugPrint('[Sonidos] $e');
      return null;
    }
  }

  static Future<void> _open(Player player, FluxerSound sound) async {
    if (sound == FluxerSound.quizMusic) {
      await player.setPlaylistMode(PlaylistMode.single);
      await player.setVolume(0);
    }
    await player.open(Media(await fluxerSoundUri('assets/fluxer/sounds/${sound.file}.mp3')), play: false);
  }

  void _keepAWhile(FluxerSound sound, _Voice voice) {
    voice.idle?.cancel();
    if (!sound.ofMenu && !sound.ofQuiz) voice.idle = Timer(_keep, () => stop([sound]));
  }

  @override
  void prepare(FluxerSound sound) {
    final voice = _voice(sound);
    if (voice == null) return;
    voice.ready.ignore();
    _keepAWhile(sound, voice);
  }

  @override
  void play(FluxerSound sound) {
    final voice = _voice(sound);
    if (voice == null) return;
    _keepAWhile(sound, voice);
    unawaited(_restart(sound, voice));
  }

  Future<void> _restart(FluxerSound sound, _Voice voice) async {
    try {
      await voice.ready;
      if (!identical(_voices[sound], voice)) return;
      await voice.player.seek(Duration.zero);
      await voice.player.play();
    } catch (_) {
      // Cerrado a medias: se queda callado.
    }
  }

  @override
  void music(bool on) {
    _fade?.cancel();
    final voice = on ? _voice(FluxerSound.quizMusic) : _voices[FluxerSound.quizMusic];
    if (voice == null) return;
    if (on) {
      _musicVolume = 0;
      unawaited(voice.player.setVolume(0).catchError((Object _) {}));
      unawaited(_restart(FluxerSound.quizMusic, voice));
    }
    _fade = Timer.periodic(_fadeStep, (timer) {
      if (!identical(_voices[FluxerSound.quizMusic], voice)) return timer.cancel();
      _musicVolume = (_musicVolume + (on ? 7 : -10)).clamp(0, 100);
      unawaited(voice.player.setVolume(_musicVolume).catchError((Object _) {}));
      if (_musicVolume != (on ? 100 : 0)) return;
      timer.cancel();
      if (!on) unawaited(voice.player.pause().catchError((Object _) {}));
    });
  }

  @override
  void stop(Iterable<FluxerSound> sounds) {
    for (final sound in sounds.toList()) {
      final voice = _voices.remove(sound);
      if (voice == null) continue;
      voice.idle?.cancel();
      voice.ready.ignore();
      unawaited(MpvPlayerRegistry.instance.dispose(voice.player).catchError((Object _) {}));
    }
  }
}
