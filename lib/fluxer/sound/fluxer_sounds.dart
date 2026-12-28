// FluxerPlayer: los sonidos de la app (Ajustes → FluxerPlayer → «Sonidos»):
// cortos y flojos, y siempre callados con un vídeo delante. Los de los menús,
// también si ya suena otra cosa.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:media_kit/media_kit.dart';
import 'package:playback_core/playback_core.dart';

import '../../playback/mpv_player_registry.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../../util/device_performance.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../theme/fluxer_themes.dart';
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
  step0('step0'),
  step1('step1'),
  step2('step2'),
  step3('step3'),
  step4('step4'),
  bell0('bell0'),
  bell1('bell1'),
  bell2('bell2'),
  bell3('bell3'),
  bell4('bell4'),

  /// El subido desde el Hub para el tema puesto.
  own(''),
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

  bool get ofQuiz => index >= quizMusic.index;
  bool get ofMenu => index <= own.index;
}

/// Lo que suena al moverse por los menús. El tema manda solo el nombre
/// (`menuSound`); si esta versión no lo conoce, el normal.
enum FluxerMenuSound {
  normal([FluxerSound.step0, FluxerSound.step1, FluxerSound.step2, FluxerSound.step3, FluxerSound.step4], [0, 1, 2, 3, 4]),

  /// Cada paso, la siguiente nota del estribillo de «Jingle Bells» (do, re, mi, fa, sol).
  christmas([FluxerSound.bell0, FluxerSound.bell1, FluxerSound.bell2, FluxerSound.bell3, FluxerSound.bell4], [
    2, 2, 2, 2, 2, 2, 2, 4, 0, 1, 2, //
    3, 3, 3, 3, 3, 2, 2, 2, 2, 1, 1, 2, 1, 4,
    2, 2, 2, 2, 2, 2, 2, 4, 0, 1, 2,
    3, 3, 3, 3, 3, 2, 2, 2, 4, 4, 3, 1, 0,
  ]),

  /// El que trae el tema en su propio archivo.
  own([FluxerSound.own], [0]),
  none([], []);

  const FluxerMenuSound(this.sounds, this._order);
  final List<FluxerSound> sounds;
  final List<int> _order;

  static FluxerMenuSound named(Object? name) => values.asNameMap()[name] ?? normal;

  FluxerSound at(int step) => sounds[_order[step % _order.length]];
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
    return !_playing && !output!.busy;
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

/// El de pasar de un elemento a otro con el mando o el teclado.
class FluxerMenuSounds {
  FluxerMenuSounds._();
  static final instance = FluxerMenuSounds._();

  static const _arrowCounts = Duration(milliseconds: 150);
  static const _between = Duration(milliseconds: 70);

  final _clock = Stopwatch()..start();
  Duration _arrow = const Duration(days: -1);
  Duration _sounded = const Duration(days: -1);
  FocusNode? _focus;
  int _step = 0;
  FluxerMenuSound _sound = FluxerMenuSound.normal;
  String? _file;
  bool _listening = false;

  void listen() {
    if (_listening) return;
    _listening = true;
    HardwareKeyboard.instance.addHandler(_onKey);
    FocusManager.instance.addListener(_onFocus);
  }

  @visibleForTesting
  void unlisten() {
    _listening = false;
    HardwareKeyboard.instance.removeHandler(_onKey);
    FocusManager.instance.removeListener(_onFocus);
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final key = event.logicalKey;
    if (key.isUpKey || key.isDownKey || key.isLeftKey || key.isRightKey) _arrow = _clock.elapsed;
    return false;
  }

  void _onFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (identical(focus, _focus)) return;
    _focus = focus;
    if (focus != null && focus is! FocusScopeNode) _moved();
  }

  /// Ha cambiado lo elegido dentro de algo que lleva su propia cuenta y no
  /// mueve el foco (las filas de portadas, los destacados…).
  static void moved() => instance._moved();

  void _moved() {
    final now = _clock.elapsed;
    if (now - _arrow > _arrowCounts) return;
    // Con la flecha apretada, no una por cada paso.
    if (now - _sounded < _between) return;
    final file = FluxerThemes.menuSoundFile;
    final chosen = file == null ? FluxerThemes.menuSound : FluxerMenuSound.own;
    if (chosen != _sound || file != _file) {
      // Otro tema: se sueltan los del anterior y se empieza por el principio.
      FluxerSounds.stop(_sound.sounds);
      _sound = chosen;
      _file = file;
      _step = 0;
    }
    if (chosen == FluxerMenuSound.none) return;
    final sound = chosen.at(_step);
    if (!FluxerSounds.allowed(sound)) return;
    _sounded = now;
    _step++;
    FluxerSounds.play(sound);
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

  /// El de los menús suena a cada paso: más o menos a la mitad que los demás.
  static const _menuVolume = 70.0;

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
    } else if (sound.ofMenu) {
      await player.setVolume(_menuVolume);
    }
    final own = sound == FluxerSound.own ? FluxerThemes.menuSoundFile : null;
    final uri = own == null ? await fluxerSoundUri('assets/fluxer/sounds/${sound.file}.mp3') : (kIsWeb ? own : (await DefaultCacheManager().getSingleFile(own)).path);
    await player.open(Media(uri), play: false);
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
