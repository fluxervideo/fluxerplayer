import 'dart:async';

import 'package:flutter/foundation.dart'; // FLUXER:
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The one owner of the system bars.
///
/// A screen holds a claim on immersive for as long as it wants the bars gone,
/// and the bars come back when the last claim is released. Releasing a claim
/// that is not held does nothing, so a screen can release from every exit path
/// without keeping count.
abstract final class SystemUi {
  static const _transparent = Color(0x00000000);

  static final Set<Object> _claims = Set.identity();
  static _ResumeObserver? _observer;

  @visibleForTesting
  static Future<void> Function(SystemUiMode mode) apply = _fluxerApply; // FLUXER:

  // FLUXER: los tres botones de Android (atrás, inicio y recientes) no se ven
  // en ninguna pantalla; salen un momento al deslizar desde el borde. Con
  // gestos no se toca nada: habría que hacer dos veces el de volver.
  static bool _fluxerButtons = false;

  // Con la barra de arriba a la vista, Android no los vuelve a esconder solo:
  // se quedan tras deslizar.
  static const _fluxerButtonsFor = Duration(seconds: 3);
  static Timer? _fluxerHideTimer;

  static void _fluxerHideLater() {
    _fluxerHideTimer?.cancel();
    _fluxerHideTimer = null;
    if (!_fluxerButtons || immersive) return;
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    // Con el teclado salen también, y se van con él.
    if (view == null || view.viewInsets.bottom > 0 || view.viewPadding.bottom <= 0) return;
    _fluxerHideTimer = Timer(_fluxerButtonsFor, () => unawaited(_sync()));
  }

  static Future<void> _fluxerApply(SystemUiMode mode) =>
      _fluxerButtons && mode == SystemUiMode.edgeToEdge
      ? SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: [SystemUiOverlay.top])
      : SystemChrome.setEnabledSystemUIMode(mode);

  static void _fluxerLookForButtons() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view == null) return;
    final gestures = view.systemGestureInsets.left > 0;
    final bar = view.viewPadding.bottom / view.devicePixelRatio;
    // Escondidos ya no ocupan: solo dejan de contar si se pasa a gestos.
    final buttons = !gestures && (_fluxerButtons || bar >= 40);
    if (buttons != _fluxerButtons) {
      _fluxerButtons = buttons;
      unawaited(_sync());
    }
    _fluxerHideLater();
  }

  static bool get immersive => _claims.isNotEmpty;

  static void install() {
    if (_observer != null) return;
    WidgetsBinding.instance.addObserver(_observer = _ResumeObserver());
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: _transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: _transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
    unawaited(_sync());
    _fluxerLookForButtons(); // FLUXER:
  }

  /// Applies even when the owner already holds a claim, because Android drops
  /// immersive on its own in cases like picture in picture and a screen coming
  /// back from one wants the bars gone again.
  static void hold(Object owner) {
    _claims.add(owner);
    unawaited(_sync());
  }

  static void release(Object owner) {
    if (_claims.remove(owner)) unawaited(_sync());
  }

  static Future<void> _sync() =>
      apply(immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);

  @visibleForTesting
  static void reset() {
    final observer = _observer;
    if (observer != null) WidgetsBinding.instance.removeObserver(observer);
    _observer = null;
    _claims.clear();
    _fluxerButtons = false; // FLUXER:
    _fluxerHideTimer?.cancel(); // FLUXER:
    apply = _fluxerApply; // FLUXER:
  }
}

/// Android can reset the window flags while the app sits in the background, so
/// the mode is applied again every time the app comes back.
class _ResumeObserver with WidgetsBindingObserver {
  @override
  void didChangeMetrics() => SystemUi._fluxerLookForButtons(); // FLUXER:

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(SystemUi._sync());
  }
}

/// Mix into a screen that hides the bars. The claim goes with the state, so a
/// screen that is popped, replaced or torn down by an error never leaves the
/// bars hidden behind it.
mixin ImmersiveSystemUi<T extends StatefulWidget> on State<T> {
  void setImmersive(bool immersive) =>
      immersive ? SystemUi.hold(this) : SystemUi.release(this);

  @override
  void dispose() {
    SystemUi.release(this);
    super.dispose();
  }
}
