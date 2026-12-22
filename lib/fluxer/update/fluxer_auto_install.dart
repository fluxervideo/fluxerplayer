// FluxerPlayer: instalar sola la versión ya descargada, nunca durante el uso.
// En Android hay tres momentos, siempre en el inicio y sin nada en
// reproducción: al abrir la app antes de tocar nada, tras un rato sin tocarla
// y poco después de salir de ella. Si se aplica sin reinstalar, además en
// cuanto no se esté viendo nada, tras avisar arriba 10 s ([applyWhenFree]);
// al abrir la app, en la pantalla de carga (fluxer_startup_update.dart).
// En Windows se instala al cerrar (FluxerBackgroundUpdate.installOnClose).
// Con «Actualizar yo» solo se instala al pulsar el botón (o si lo pide el Hub).

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:playback_core/playback_core.dart';

import '../../data/services/cast/cast_service.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/app_router.dart';
import '../../ui/navigation/destinations.dart';
import '../fluxer_strings.dart';
import '../server_message/fluxer_server_message.dart';
import 'fluxer_background_update.dart';
import 'fluxer_startup_update.dart';

/// [opening]: recién abierta. [idle]: abierta sin que nadie la toque.
/// [background]: el usuario ha salido de la app.
enum FluxerInstallMoment { opening, idle, background }

class FluxerAutoInstall with WidgetsBindingObserver {
  FluxerAutoInstall._();

  static final instance = FluxerAutoInstall._();

  static final _pref = Preference<bool>(key: 'fluxer_auto_install', defaultValue: true);

  static UserPreferences? get _prefs =>
      GetIt.instance.isRegistered<UserPreferences>() ? GetIt.instance<UserPreferences>() : null;

  /// «Siempre actualizado» (true) o «Actualizar yo» (solo en este aparato).
  static bool get enabled => _prefs?.get(_pref) ?? true;

  static Future<void> setEnabled(bool value) async => _prefs?.set(_pref, value);

  static const idleAfter = Duration(minutes: 5);
  static const _backgroundAfter = Duration(seconds: 30);

  /// Al volver después de este tiempo fuera cuenta como abrirla de nuevo.
  static const _reopenAfter = Duration(minutes: 30);

  bool _watching = false;
  bool _touched = false;
  bool _foreground = true;
  DateTime _lastUse = DateTime.now();
  DateTime? _leftAt;
  Timer? _idleCheck;
  Timer? _backgroundTimer;
  String? _idleTried;

  void start() {
    if (_watching) return;
    _watching = true;
    _touched = false;
    _lastUse = DateTime.now();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _idleCheck = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(tryInstall(FluxerInstallMoment.idle)));
  }

  void stop() {
    if (!_watching) return;
    _watching = false;
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _idleCheck?.cancel();
    _backgroundTimer?.cancel();
  }

  bool _onKey(KeyEvent event) {
    _used();
    return false;
  }

  void _onPointer(PointerEvent event) => _used();

  void _used() {
    _touched = true;
    _lastUse = DateTime.now();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    final now = DateTime.now();
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _backgroundTimer?.cancel();
      _lastUse = now;
      final left = _leftAt;
      _leftAt = null;
      if (left != null && now.difference(left) >= _reopenAfter) {
        _touched = false;
        unawaited(tryInstall(FluxerInstallMoment.opening));
      }
      return;
    }
    if (!_foreground) return;
    _foreground = false;
    _leftAt = now;
    _backgroundTimer?.cancel();
    _backgroundTimer = Timer(_backgroundAfter, () {
      // Android congela las apps en segundo plano: si el aviso llega tarde es
      // que el usuario está volviendo.
      if (DateTime.now().difference(now) > _backgroundAfter + const Duration(seconds: 5)) return;
      unawaited(tryInstall(FluxerInstallMoment.background));
    });
  }

  static bool get _busy {
    final getIt = GetIt.instance;
    if (getIt.isRegistered<PlaybackManager>()) {
      final playback = getIt<PlaybackManager>();
      // También en pausa: mientras haya algo en la cola no se instala.
      if (playback.state.isPlaying || playback.queueService.currentItem != null) return true;
    }
    return getIt.isRegistered<CastService>() && getIt<CastService>().activeKind != null;
  }

  static String get _route {
    final matches = appRouter.routerDelegate.currentConfiguration.matches;
    return matches.isEmpty ? Destinations.startup : matches.last.matchedLocation;
  }

  bool _applyWaiting = false;

  /// Lo que dura el aviso antes de reiniciarse con la versión nueva.
  static const _noticeMs = 10000;

  /// «Siempre actualizado», con la app abierta: lo descargado que se aplica
  /// sin reinstalar se pone en cuanto no se esté viendo nada, tras avisar
  /// arriba 10 s. Si en ese rato se pone algo, espera a que acabe. Fuera de
  /// la app lo hace el momento [FluxerInstallMoment.background].
  Future<void> applyWhenFree() async {
    if (_applyWaiting || !_watching) return;
    _applyWaiting = true;
    try {
      bool stillWanted() =>
          _watching &&
          enabled &&
          FluxerBackgroundUpdate.canApplyWithoutReinstall &&
          FluxerBackgroundUpdate.ready.value != null &&
          !FluxerStartupUpdate.active;
      while (true) {
        await fluxerWaitForNoPlayer();
        while (_busy || !_foreground) {
          if (!stillWanted()) return;
          await Future<void>.delayed(const Duration(seconds: 5));
          await fluxerWaitForNoPlayer();
        }
        if (!stillWanted()) return;
        final context = appRouter.routerDelegate.navigatorKey.currentContext;
        if (context != null && context.mounted) {
          final s = FluxerStrings.of(context);
          showFluxerServerMessage(header: s.updateRemoteNoticeTitle, text: s.updateAutoNoticeBody, timeoutMs: '$_noticeMs');
        }
        await Future<void>.delayed(const Duration(milliseconds: _noticeMs + 500));
        if (!stillWanted()) return;
        if (!fluxerPlayerOnScreen() && !_busy && _foreground) break;
      }
      await FluxerBackgroundUpdate.install();
    } finally {
      _applyWaiting = false;
    }
  }

  /// Instala lo descargado si es buen momento.
  Future<void> tryInstall(FluxerInstallMoment moment) async {
    final update = FluxerBackgroundUpdate.ready.value;
    if (!_watching || update == null) return;
    if (moment == FluxerInstallMoment.idle && _idleTried == update.version) return;
    if (!allowed(
      moment,
      enabled: enabled,
      busy: _busy,
      route: _route,
      foreground: _foreground,
      touched: _touched,
      idle: DateTime.now().difference(_lastUse),
      silent: FluxerBackgroundUpdate.canInstallSilently,
    )) {
      return;
    }
    // Sin uso, una sola vez: si Android pregunta y se cancela, no se insiste.
    if (moment == FluxerInstallMoment.idle) _idleTried = update.version;
    await FluxerBackgroundUpdate.installReady(quiet: moment == FluxerInstallMoment.background);
  }

  @visibleForTesting
  static bool allowed(
    FluxerInstallMoment moment, {
    required bool enabled,
    required bool busy,
    required String route,
    required bool foreground,
    required bool touched,
    required Duration idle,
    required bool silent,
  }) {
    if (!enabled || busy) return false;
    return switch (moment) {
      FluxerInstallMoment.opening =>
        foreground && !touched && (route == Destinations.home || route == Destinations.startup),
      FluxerInstallMoment.idle => foreground && route == Destinations.home && idle >= idleAfter,
      // Desde fuera no se puede abrir el instalador de Android.
      FluxerInstallMoment.background => !foreground && silent && route == Destinations.home,
    };
  }
}
