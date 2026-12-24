// FluxerPlayer: con «Siempre actualizado», en la pantalla de carga se busca
// versión nueva y, si se aplica sin reinstalar (misma base de Android, ver
// FluxerRuntime.kt), se descarga y se aplica ahí mismo: la app se reinicia un
// momento y entra ya con la nueva. Nunca hace esperar mucho: sin respuesta en
// unos segundos se entra sin actualizar, y si la descarga va lenta sale
// «Entrar sin esperar» (sigue por detrás y se aplica en otro momento,
// fluxer_auto_install.dart). Si la versión necesita reinstalar, nada aquí.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/services/app_update_service.dart';
import '../fluxer_strings.dart';
import '../home/fluxer_startup_preload.dart';
import 'fluxer_android_update.dart';
import 'fluxer_auto_install.dart';
import 'fluxer_background_update.dart';

enum FluxerStartupUpdatePhase { idle, checking, downloading, applying }

class FluxerStartupUpdate {
  FluxerStartupUpdate._();

  static final phase = ValueNotifier<FluxerStartupUpdatePhase>(FluxerStartupUpdatePhase.idle);

  /// Ya se puede entrar sin esperar a la descarga.
  static final canSkip = ValueNotifier<bool>(false);

  static const _checkTimeout = Duration(seconds: 3);
  static const _skipAfter = Duration(seconds: 8);

  static Future<void>? _run;
  static Completer<void>? _skip;
  static bool _left = false;

  /// Se está actualizando desde la pantalla de carga.
  static bool get active => phase.value != FluxerStartupUpdatePhase.idle;

  /// Empieza (una vez por arranque). Se espera con [wait].
  static Future<void> start() => _run ??= _start();

  /// Antes de entrar: espera a que acabe (o a que se pulse «Entrar sin esperar»).
  static Future<void> wait() => _run ?? Future.value();

  /// La pantalla de carga se ha ido: lo que quede, por detrás.
  static void leave() {
    _left = true;
    skip();
  }

  static void skip() {
    final skip = _skip;
    if (skip != null && !skip.isCompleted) skip.complete();
  }

  static Future<void> _start() async {
    if (!fluxerAndroidInAppUpdate || !FluxerAutoInstall.enabled) return;
    if (!GetIt.instance.isRegistered<AppUpdateService>()) return;
    Timer? skipTimer;
    try {
      phase.value = FluxerStartupUpdatePhase.checking;
      final update = await GetIt.instance<AppUpdateService>().checkForUpdateNow().timeout(_checkTimeout);
      if (_left || update == null || !FluxerBackgroundUpdate.supports(update)) return;
      if (!await FluxerBackgroundUpdate.sameRuntimeBase(update)) return;
      phase.value = FluxerStartupUpdatePhase.downloading;
      final skip = _skip = Completer<void>();
      skipTimer = Timer(_skipAfter, () => canSkip.value = true);
      // Si ya la está bajando la comprobación de siempre, se espera a esa.
      final download = FluxerBackgroundUpdate.pendingDownload ?? FluxerBackgroundUpdate.prepare(update, force: true);
      final result = await Future.any<FluxerUpdateDownload?>([download, skip.future.then((_) => null)]);
      if (_left || result != FluxerUpdateDownload.ready || !FluxerBackgroundUpdate.canApplyWithoutReinstall) return;
      phase.value = FluxerStartupUpdatePhase.applying;
      canSkip.value = false;
      if (await FluxerBackgroundUpdate.install() != FluxerInstallStart.committed) return;
      // La app se reinicia; si en unos segundos no lo ha hecho, se entra.
      await Future<void>.delayed(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('FluxerPlayer: sin actualizar al abrir: $e');
    } finally {
      skipTimer?.cancel();
      canSkip.value = false;
      phase.value = FluxerStartupUpdatePhase.idle;
    }
  }
}

/// Bajo el logo de la pantalla de carga: qué se está haciendo.
class FluxerStartupUpdateStatus extends StatelessWidget {
  const FluxerStartupUpdateStatus({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([
        FluxerStartupUpdate.phase,
        FluxerBackgroundUpdate.progress,
        FluxerBackgroundUpdate.applying,
        FluxerStartupLog.stage,
      ]),
      builder: (context, _) {
        final progress = FluxerBackgroundUpdate.progress.value;
        final text = switch (FluxerStartupUpdate.phase.value) {
          FluxerStartupUpdatePhase.checking => s.startupCheckingUpdate,
          FluxerStartupUpdatePhase.downloading => FluxerBackgroundUpdate.applying.value
              ? s.startupApplyingUpdate
              : s.startupDownloadingUpdate(progress == null ? null : (progress * 100).round()),
          FluxerStartupUpdatePhase.applying => s.startupApplyingUpdate,
          FluxerStartupUpdatePhase.idle => switch (FluxerStartupLog.stage.value) {
              FluxerStartupStage.connecting => s.startupConnecting,
              FluxerStartupStage.loading => s.startupHome,
              FluxerStartupStage.opening => s.startupOpening,
            },
        };
        // Una línea siempre: si no cabe, más pequeña.
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(text, maxLines: 1, style: TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w700)),
        );
      },
    );
  }
}

/// «Entrar sin esperar», cuando la descarga va lenta.
class FluxerStartupSkipButton extends StatelessWidget {
  const FluxerStartupSkipButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: FluxerStartupUpdate.canSkip,
        builder: (context, canSkip, _) {
          if (!canSkip) return const SizedBox.shrink();
          return Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: (_, event) {
                      if (event is KeyDownEvent &&
                          (event.logicalKey == LogicalKeyboardKey.select ||
                              event.logicalKey == LogicalKeyboardKey.enter ||
                              event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                              event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
                        FluxerStartupUpdate.skip();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: OutlinedButton(
                    autofocus: true,
                    onPressed: FluxerStartupUpdate.skip,
                    style: ButtonStyle(
                      side: WidgetStateProperty.resolveWith(
                        (states) => BorderSide(
                          color: states.contains(WidgetState.focused) || states.contains(WidgetState.hovered)
                              ? AppColorScheme.accent
                              : Colors.white.withValues(alpha: 0.3),
                          width: states.contains(WidgetState.focused) ? 2 : 1,
                        ),
                      ),
                      foregroundColor: const WidgetStatePropertyAll(Colors.white),
                      backgroundColor: const WidgetStatePropertyAll(Color(0x990A0E22)),
                    ),
                    child: Text(FluxerStrings.of(context).startupSkipUpdate),
                    ),
                  );
        },
      );
}
