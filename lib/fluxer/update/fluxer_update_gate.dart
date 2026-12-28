// FluxerPlayer: busca versión nueva al abrir, cada 30 minutos y al abrir la
// barra lateral o el menú de perfil (fluxerCheckForUpdate). En Windows (y en
// Android si deja actualizarse sin preguntar) se descarga en segundo plano
// (fluxer_background_update.dart) y, ya lista, sale el botón para reiniciar.
// Cuándo se instala sola: fluxer_auto_install.dart.
// En lo demás, al abrir sale una pantalla completa con «Actualizar» o «Cancelar».

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/services/app_update_service.dart';
import '../../ui/navigation/app_router.dart';
import '../../ui/widgets/app_update_dialog.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_events.dart';
import '../hub/fluxer_playback_log.dart';
import '../hub/fluxer_install.dart';
import 'fluxer_android_update.dart';
import 'fluxer_auto_install.dart';
import 'fluxer_background_update.dart';
import 'fluxer_beta_channel.dart';
import 'fluxer_min_version.dart';
import '../theme/fluxer_decoration.dart';

/// La versión nueva que se ofrece en la barra lateral, el menú y «Acerca de»:
/// ya descargada, o por descargar si no se ha podido en segundo plano.
final fluxerKnownUpdate = ValueNotifier<DesktopUpdateInfo?>(null);

DateTime? _lastCheck;

Future<DesktopUpdateInfo?> _checkNow() {
  _lastCheck = DateTime.now();
  return GetIt.instance<AppUpdateService>().fluxerCheckOnLaunch();
}

/// Busca versión nueva sin pantalla completa (solo el aviso de la barra
/// lateral y del menú del móvil). Nada si se buscó hace menos de 10 s.
/// Un fallo de red no borra el aviso.
Future<void> fluxerCheckForUpdate() async {
  final last = _lastCheck;
  if (last != null && DateTime.now().difference(last) < const Duration(seconds: 10)) return;
  try {
    if (!GetIt.instance.isRegistered<AppUpdateService>()) return;
    unawaited(FluxerMinVersion.refresh());
    final update = await _checkNow();
    if (update != null) await fluxerOfferUpdate(update);
  } catch (_) {}
}

Timer? _later;

/// Ofrece [update] y, si se puede, la descarga en segundo plano. Con [force],
/// también con datos móviles.
Future<void> fluxerOfferUpdate(DesktopUpdateInfo update, {bool force = false}) async {
  _later?.cancel();
  if (FluxerBackgroundUpdate.supports(update)) {
    // El botón sale ya: mientras se descarga dice cuánto lleva.
    fluxerKnownUpdate.value = update;
    final beta = FluxerBetaChannel.enabled;
    switch (await FluxerBackgroundUpdate.prepare(update, force: force)) {
      case FluxerUpdateDownload.busy:
        return;
      case FluxerUpdateDownload.waiting:
        _later?.cancel();
        _later = Timer(const Duration(minutes: 1), () => unawaited(fluxerOfferUpdate(update)));
        return;
      case FluxerUpdateDownload.ready:
      case FluxerUpdateDownload.manual:
        break;
    }
    // Se ha cambiado «Recibir versiones beta» mientras se descargaba.
    if (beta != FluxerBetaChannel.enabled) {
      fluxerForgetUpdate();
      return;
    }
    // «Siempre actualizado» y sin reinstalar: en cuanto no se vea nada.
    if (FluxerBackgroundUpdate.canApplyWithoutReinstall && FluxerAutoInstall.enabled) {
      unawaited(FluxerAutoInstall.instance.applyWhenFree());
    }
  }
  fluxerKnownUpdate.value = update;
}

/// Al cambiar «Recibir versiones beta»: lo encontrado puede no valer ya.
void fluxerForgetUpdate() {
  _later?.cancel();
  fluxerKnownUpdate.value = null;
  FluxerBackgroundUpdate.ready.value = null;
  _lastCheck = null;
  unawaited(fluxerCheckForUpdate());
}

class FluxerUpdateGate extends StatefulWidget {
  const FluxerUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  State<FluxerUpdateGate> createState() => _FluxerUpdateGateState();
}

class _FluxerUpdateGateState extends State<FluxerUpdateGate> {
  // Cada 10 min con «Recibir versiones beta»; si no, cada 30.
  static const _tick = Duration(minutes: 10);
  static const _ticksWithoutBeta = 3;
  int _ticks = 0;

  DesktopUpdateInfo? _update;
  Timer? _recheck;

  @override
  void initState() {
    super.initState();
    if (fluxerAndroidInAppUpdate) FluxerAutoInstall.instance.start();
    unawaited(FluxerMinVersion.load());
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
    _recheck = Timer.periodic(_tick, (_) {
      _ticks++;
      if (FluxerBetaChannel.enabled || _ticks % _ticksWithoutBeta == 0) unawaited(fluxerCheckForUpdate());
    });
  }

  @override
  void dispose() {
    _recheck?.cancel();
    FluxerAutoInstall.instance.stop();
    super.dispose();
  }

  Future<void> _check() async {
    unawaited(FluxerInstall.instance.report()); // la instalación, al Hub (el usuario no ve nada)
    try {
      if (!GetIt.instance.isRegistered<AppUpdateService>()) return;
      await FluxerBackgroundUpdate.cleanOld();
      unawaited(FluxerEvents.start());
      unawaited(FluxerPlaybackOutbox.start());
      final update = await _checkNow();
      if (!mounted || update == null) return;
      // Android: si ya estaba descargada, se instala ahora, antes de que se use
      // la app. Si no, se descarga y espera a otro momento.
      if (fluxerAndroidInAppUpdate && FluxerBackgroundUpdate.supports(update)) {
        final downloaded = await FluxerBackgroundUpdate.isDownloaded(update);
        await fluxerOfferUpdate(update, force: true);
        if (downloaded) await FluxerAutoInstall.instance.tryInstall(FluxerInstallMoment.opening);
        return;
      }
      unawaited(fluxerOfferUpdate(update));
      if (!FluxerBackgroundUpdate.supports(update)) setState(() => _update = update);
    } catch (_) {}
  }

  void _cancel() => setState(() => _update = null);

  void _accept() {
    final update = _update;
    setState(() => _update = null);
    if (update == null) return;
    // La descarga usa los diálogos de la app, que necesitan el navegador.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        unawaited(fluxerStartUpdate(context, update));
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final update = _update;
    return ValueListenableBuilder<String?>(
      valueListenable: FluxerMinVersion.required,
      builder: (context, minimum, _) {
        final blocked = minimum != null && FluxerMinVersion.blocks;
        return Stack(
          children: [
            ExcludeFocus(excluding: update != null || blocked, child: widget.child),
            if (update != null && !blocked)
              Positioned.fill(
                child: _UpdateScreen(
                  version: update.version.replaceFirst(RegExp('^[vV]'), ''),
                  onAccept: _accept,
                  onCancel: _cancel,
                ),
              ),
            // Versión mínima: encima de todo y sin poder cerrarla.
            if (blocked) Positioned.fill(child: FluxerMinVersionScreen(minimum: minimum)),
          ],
        );
      },
    );
  }
}

class _UpdateScreen extends StatelessWidget {
  const _UpdateScreen({
    required this.version,
    required this.onAccept,
    required this.onCancel,
  });

  final String version;
  final VoidCallback onAccept;
  final VoidCallback onCancel;

  static bool _isBack(KeyEvent event) =>
      event.logicalKey == LogicalKeyboardKey.goBack ||
      event.logicalKey == LogicalKeyboardKey.escape ||
      event.logicalKey == LogicalKeyboardKey.browserBack;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final mobile = PlatformDetection.useMobileUi;
    final muted = AppColorScheme.onSurface.withValues(alpha: 0.7);
    return Material(
      color: AppColorScheme.background,
      child: FocusScope(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && _isBack(event)) {
            onCancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: FluxerThemeLogo(height: mobile ? 56 : 72),
                    ),
                    const SizedBox(height: 36),
                    Icon(
                      Icons.system_update_alt_rounded,
                      size: 56,
                      color: AppColorScheme.accent,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.updateScreenTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: mobile ? 24 : 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.updateScreenBody(version),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: muted),
                    ),
                    const SizedBox(height: 32),
                    _OkKey(
                      onOk: onAccept,
                      child: FilledButton.icon(
                        autofocus: true,
                        onPressed: onAccept,
                        icon: const Icon(Icons.download_rounded),
                        label: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text(
                            s.updateNow,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        style: ButtonStyle(
                          side: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.focused)
                                ? const BorderSide(
                                    color: Colors.white,
                                    width: 3,
                                  )
                                : BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _OkKey(
                      onOk: onCancel,
                      child: OutlinedButton(
                        onPressed: onCancel,
                        style: ButtonStyle(
                          side: WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.focused) ||
                                states.contains(WidgetState.hovered)) {
                              return BorderSide(
                                color: AppColorScheme.accent,
                                width: 2,
                              );
                            }
                            return BorderSide(
                              color: AppColorScheme.onSurface.withValues(
                                alpha: 0.25,
                              ),
                            );
                          }),
                          foregroundColor: WidgetStateProperty.resolveWith((
                            states,
                          ) {
                            if (states.contains(WidgetState.focused) ||
                                states.contains(WidgetState.hovered)) {
                              return AppColorScheme.accent;
                            }
                            return AppColorScheme.onSurface.withValues(
                              alpha: 0.85,
                            );
                          }),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            s.cancel,
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// OK del mando (y Intro) sobre el botón de dentro, sin depender de los
/// atajos de la app: igual que las filas de los diálogos del reproductor.
class _OkKey extends StatelessWidget {
  const _OkKey({required this.onOk, required this.child});

  final VoidCallback onOk;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (_, event) {
      if (event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.select ||
              event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.numpadEnter ||
              event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
        onOk();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}
