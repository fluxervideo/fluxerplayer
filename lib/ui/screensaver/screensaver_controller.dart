import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult; // FLUXER:
import 'package:playback_core/playback_core.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/models/aggregated_item.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../util/app_exit.dart';
import '../../util/platform_detection.dart';

class ScreensaverController {
  ScreensaverController(this._prefs, this._playbackManager) {
    if (supported) { // FLUXER:
      _enabledCache = _prefs.get(UserPreferences.screensaverEnabled);
      _timeoutCache = _prefs.get(UserPreferences.screensaverTimeout);
      _sleepAfterCache = _prefs.get(UserPreferences.sleepAfterIdle);
      _duringAudioCache = _prefs.get(UserPreferences.screensaverDuringAudio);
      _playingSub = _playbackManager.state.playingStream.listen(
        _onPlayingChanged,
      );
      _prefs.addListener(_onPrefsChanged);
      _restartIdleTimer();
      _restartSleepTimer();
    }
    visible.addListener(_onVisibleChanged); // FLUXER:
    visible.addListener(refreshWakeLock);
    _refreshWakeLock();
  }

  // FLUXER: también en el ordenador.
  static bool get supported => PlatformDetection.isTV || PlatformDetection.isDesktop;

  static bool get _onComputer => PlatformDetection.isDesktop && !PlatformDetection.isTV;

  /// FLUXER: en el ordenador solo sale con la ventana en uso: quien trabaja en
  /// otra no quiere un vídeo sonando detrás.
  bool _windowFocused = true;

  set windowFocused(bool value) {
    if (!_onComputer || _windowFocused == value) return;
    _windowFocused = value;
    _onStateChanged();
  }

  final UserPreferences _prefs;
  final PlaybackManager _playbackManager;

  @visibleForTesting
  Future<void> Function() exitApp = AppExit.closeApp;

  /// Apple discourages apps quitting themselves, so on Apple TV the screen
  /// goes back to tvOS's own screensaver and sleep while Moonfin stays open.
  @visibleForTesting
  bool handBackInsteadOfExit = PlatformDetection.isAppleTV;

  @visibleForTesting
  bool get holdsScreenOn => _wakeLockEnabled;

  final ValueNotifier<bool> visible = ValueNotifier(false);

  StreamSubscription<bool>? _playingSub;
  Timer? _idleTimer;
  Timer? _sleepTimer;
  int _sleepAfterCache = 0;
  bool _screenHandedBack = false;
  bool _duringAudioCache = false;
  final Set<LogicalKeyboardKey> _consumedKeys = {};
  bool _enabledCache = false;
  ScreensaverTimeout _timeoutCache = ScreensaverTimeout.m5;
  bool _activityPaused = false;
  bool _playbackActive = false;
  bool _gameActive = false;
  bool _streamPlaying = false;
  bool _trailerActive = false;
  bool _homePreviewActive = false;
  bool _nativePlayerPresented = false;
  bool _wakeLockEnabled = false;
  bool _wakeLockHeld = false;
  bool _wakeLockSyncing = false;

  /// A desktop window that only lost focus is still on screen, so whatever
  /// plays in it keeps the screen on until the window is minimized.
  static bool pausesActivity(AppLifecycleState state) =>
      state != AppLifecycleState.resumed &&
      !(PlatformDetection.isDesktop && state == AppLifecycleState.inactive);

  bool get activityPaused => _activityPaused;

  set activityPaused(bool value) {
    if (_activityPaused == value) return;
    _activityPaused = value;
    _refreshWakeLock();
    _onStateChanged();
  }

  void setPlaybackActive(bool value) {
    if (_playbackActive == value) return;
    _playbackActive = value;
    _refreshWakeLock();
    _onStateChanged();
  }

  /// A game counts as playback. It also holds off sleep, since its pad input
  /// is handled natively and never restarts the sleep timer.
  void setGameActive(bool value) {
    _gameActive = value;
    setPlaybackActive(value);
  }

  /// Apple TV presents its player over the Flutter view, so our screensaver
  /// would draw underneath it and never be seen. While it is up the screen is
  /// left to tvOS, which means nothing is armed here and a paused player
  /// releases the idle timer so the system screensaver and sleep still work.
  void setNativePlayerPresented(bool value) {
    if (_nativePlayerPresented == value) return;
    _nativePlayerPresented = value;
    _refreshWakeLock();
    _onStateChanged();
  }

  void setMediaBarTrailerActive(bool value) {
    if (_trailerActive == value) return;
    _trailerActive = value;
    _refreshWakeLock();
    _onStateChanged();
  }

  /// A home card's preview, which can be a full trailer.
  void setHomePreviewActive(bool value) {
    if (_homePreviewActive == value) return;
    _homePreviewActive = value;
    _refreshWakeLock();
    _onStateChanged();
  }

  bool get _armed =>
      supported && // FLUXER:
      _windowFocused && // FLUXER:
      _enabledCache &&
      !_activityPaused &&
      !_playbackActive &&
      (!_streamPlaying || (_duringAudioCache && _playingAudio)) &&
      !_trailerActive &&
      !_homePreviewActive &&
      !_nativePlayerPresented;

  bool get _playingAudio {
    final item = _playbackManager.queueService.currentItem;
    return item is AggregatedItem && item.isAudioLike;
  }

  void notifyInteraction() {
    if (!supported || visible.value) return; // FLUXER:
    _restartSleepTimer();
    if (_armed) {
      _restartIdleTimer();
    } else {
      _idleTimer?.cancel();
    }
  }

  // FLUXER: «Probar salvapantallas», sin esperar.
  void showNow() {
    if (!supported) return;
    _idleTimer?.cancel();
    visible.value = true;
  }

  void dismiss() {
    if (visible.value) {
      visible.value = false;
    }
    _restartIdleTimer();
    _restartSleepTimer();
  }

  bool dismissIfVisible() {
    if (!visible.value) return false;
    dismiss();
    return true;
  }

  // FLUXER: el ratón, en el ordenador. Un roce no lo cierra, y al principio
  // tampoco: la mano sigue en el ratón al darle a «Probar salvapantallas».
  static const _mouseGrace = Duration(milliseconds: 700);
  static const _mouseSlack = 12.0;
  final _shownFor = Stopwatch();
  Offset? _mouseFrom;
  int? _dismissPointer;

  void _onVisibleChanged() {
    _mouseFrom = null;
    _shownFor.reset();
    visible.value ? _shownFor.start() : _shownFor.stop();
  }

  void mouseMoved(PointerEvent event) {
    if (!_onComputer) return;
    if (!visible.value) return notifyInteraction();
    final from = _mouseFrom;
    if (from == null || _shownFor.elapsed < _mouseGrace) {
      _mouseFrom = event.position;
    } else if ((event.position - from).distance > _mouseSlack) {
      dismiss();
    }
  }

  /// La rueda del ratón o el panel táctil.
  void mouseScrolled() {
    if (!_onComputer) return;
    if (!dismissIfVisible()) notifyInteraction();
  }

  void dismissWithPointer(PointerEvent event) {
    _dismissPointer = event.pointer;
    dismiss();
  }

  /// Si esa pulsación es la que lo ha cerrado: no hace nada más.
  bool pointerDismissed(PointerEvent event) => event.pointer == _dismissPointer;

  // FLUXER: la pulsación que cierra el salvapantallas es solo para cerrarlo:
  // ni al repetirse ni al soltarla llega a la app.
  KeyEvent? _swallowed;

  KeyEventResult fluxerEarlyKeyEvent(KeyEvent event) {
    final last = _swallowed;
    return last != null &&
            (identical(last, event) ||
                (last.runtimeType == event.runtimeType &&
                    last.logicalKey == event.logicalKey &&
                    last.timeStamp == event.timeStamp))
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  bool handleKeyEvent(KeyEvent event) {
    final handled = _handleKeyEvent(event);
    _swallowed = handled ? event : null;
    return handled;
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      _consumedKeys.remove(event.logicalKey);
    } else if (_consumedKeys.contains(event.logicalKey)) {
      if (event is KeyUpEvent) _consumedKeys.remove(event.logicalKey);
      return true;
    }
    if (!visible.value) {
      if (event is KeyDownEvent) {
        notifyInteraction();
      }
      return false;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _consumedKeys.add(event.logicalKey);
      dismiss();
      return true;
    }
    return false;
  }

  void _onPlayingChanged(bool playing) {
    if (_streamPlaying == playing) return;
    _streamPlaying = playing;
    _refreshWakeLock();
    _onStateChanged();
  }

  void _onPrefsChanged() {
    final enabled = _prefs.get(UserPreferences.screensaverEnabled);
    final timeout = _prefs.get(UserPreferences.screensaverTimeout);
    final sleepAfter = _prefs.get(UserPreferences.sleepAfterIdle);
    final duringAudio = _prefs.get(UserPreferences.screensaverDuringAudio);
    if (enabled == _enabledCache &&
        timeout == _timeoutCache &&
        sleepAfter == _sleepAfterCache &&
        duringAudio == _duringAudioCache) {
      return;
    }
    _enabledCache = enabled;
    _timeoutCache = timeout;
    _sleepAfterCache = sleepAfter;
    _duringAudioCache = duringAudio;
    _refreshWakeLock();
    _onStateChanged();
  }

  void _onStateChanged() {
    if (!supported) return; // FLUXER:
    _restartSleepTimer();
    if (!_armed) {
      _idleTimer?.cancel();
      if (visible.value) {
        visible.value = false;
      }
      return;
    }
    if (!visible.value) {
      _restartIdleTimer();
    }
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    if (!_armed) return;
    _idleTimer = Timer(Duration(minutes: _timeoutCache.minutes), () {
      if (_armed && !visible.value) {
        visible.value = true;
      }
    });
  }

  static bool get sleepAfterIdleSupported =>
      PlatformDetection.isTV &&
      (PlatformDetection.isAndroid || PlatformDetection.isAppleTV);

  /// A paused player counts as idle too, since it holds the screen on just
  /// like the screensaver does.
  bool get _sleepArmed =>
      sleepAfterIdleSupported &&
      _sleepAfterCache > 0 &&
      !_activityPaused &&
      !_gameActive &&
      !_streamPlaying;

  void _restartSleepTimer() {
    _sleepTimer?.cancel();
    if (_screenHandedBack) {
      _screenHandedBack = false;
      _refreshWakeLock();
    }
    if (!_sleepArmed) return;
    _sleepTimer = Timer(
      Duration(minutes: _sleepAfterCache),
      () => unawaited(_letTvSleep()),
    );
  }

  Future<void> _letTvSleep() async {
    if (!_sleepArmed) return;
    if (handBackInsteadOfExit) {
      _screenHandedBack = true;
      _refreshWakeLock();
      return;
    }
    if (_playbackManager.queueService.currentItem != null) {
      await _playbackManager.stop(userInitiated: false);
      await _playbackManager.lastStopReport.timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    }
    await exitApp();
  }

  // Only one request goes out at a time. The Linux plugin only remembers its
  // newest lock, so overlapping calls can leave one that never gets released.
  Future<void> _syncWakeLock() async {
    if (_wakeLockSyncing) return;
    _wakeLockSyncing = true;
    try {
      while (_wakeLockHeld != _wakeLockEnabled) {
        final enable = _wakeLockEnabled;
        await WakelockPlus.toggle(enable: enable);
        _wakeLockHeld = enable;
      }
    } catch (_) {
      // The next refresh tries again.
    } finally {
      _wakeLockSyncing = false;
    }
  }

  @visibleForTesting
  static bool wakeLockNeeded({
    required bool activityPaused,
    required bool playbackActive,
    required bool streamPlaying,
    required bool trailerActive,
    required bool screensaverVisible,
    required bool isTv,
    required bool screensaverEnabled,
    required bool nativePlayerPresented,
  }) {
    if (activityPaused) return false;
    return playbackActive ||
        streamPlaying ||
        trailerActive ||
        screensaverVisible ||
        (isTv && screensaverEnabled && !nativePlayerPresented);
  }

  // Browsers only offer a wake lock in a secure context. Without one
  // wakelock_plus plays a hidden video with sound instead, and iOS pauses our
  // own video or music to play it.
  static bool get _wakeLockWouldPauseMedia {
    if (!kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
    final page = Uri.base;
    return page.scheme != 'https' &&
        !const {'localhost', '127.0.0.1', '::1'}.contains(page.host);
  }

  void _refreshWakeLock() {
    _wakeLockEnabled =
        !_wakeLockWouldPauseMedia &&
        !_screenHandedBack &&
        wakeLockNeeded(
          activityPaused: _activityPaused,
          playbackActive: _playbackActive,
          streamPlaying: _streamPlaying,
          trailerActive: _trailerActive || _homePreviewActive,
          // FLUXER: el ordenador apaga la pantalla cuando le toque.
          screensaverVisible: visible.value && !_onComputer,
          isTv: PlatformDetection.isTV,
          screensaverEnabled: _enabledCache,
          nativePlayerPresented: _nativePlayerPresented,
        );
    unawaited(_syncWakeLock());
  }

  void refreshWakeLock() => _refreshWakeLock();

  void dispose() {
    visible.removeListener(_onVisibleChanged); // FLUXER:
    visible.removeListener(refreshWakeLock);
    _playingSub?.cancel();
    _idleTimer?.cancel();
    _sleepTimer?.cancel();
    _prefs.removeListener(_onPrefsChanged);
    _wakeLockEnabled = false;
    unawaited(_syncWakeLock());
  }
}
