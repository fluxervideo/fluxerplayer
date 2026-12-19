// FluxerPlayer: al pulsar «Actualizar a la beta X» (Android y Windows, con la
// descarga en segundo plano), una ventana dice siempre qué pasa: descargando
// con su porcentaje, instalando, o qué ha fallado. Pulsar otra vez no empieza
// otra instalación. Si Android no avanza, se puede abrir su instalador.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/services/app_update_service.dart';
import '../fluxer_strings.dart';
import 'fluxer_background_update.dart';
import 'fluxer_update_progress.dart';

enum _Phase { downloading, installing, slow, failed }

bool _open = false;

/// Descarga (si falta) e instala [update] con la ventana. False si no se ha
/// podido descargar: entonces que se use la descarga de siempre.
Future<bool> fluxerInstallWithDialog(BuildContext context, DesktopUpdateInfo update) async {
  if (_open) return true;
  _open = true;
  final s = FluxerStrings.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final phase = ValueNotifier<_Phase>(
    FluxerBackgroundUpdate.ready.value?.version == update.version ? _Phase.installing : _Phase.downloading,
  );
  final error = ValueNotifier<String?>(null);
  var dialogOpen = true;
  var downloaded = true;
  Timer? slow;
  StreamSubscription<(FluxerInstallStatus, String?)>? sub;

  void close() {
    if (dialogOpen) {
      dialogOpen = false;
      navigator.pop();
    }
  }

  void fail(String? message) {
    slow?.cancel();
    error.value = message;
    phase.value = _Phase.failed;
  }

  Future<void> install() async {
    error.value = null;
    phase.value = _Phase.installing;
    slow?.cancel();
    switch (await FluxerBackgroundUpdate.install()) {
      case FluxerInstallStart.installer:
        close();
      case FluxerInstallStart.failed:
        fail(null);
      case FluxerInstallStart.committed:
      case FluxerInstallStart.busy:
        slow = Timer(const Duration(seconds: 90), () {
          if (phase.value == _Phase.installing) phase.value = _Phase.slow;
        });
    }
  }

  sub = FluxerBackgroundUpdate.installStatus.listen((event) {
    final (status, message) = event;
    switch (status) {
      case FluxerInstallStatus.confirm:
      case FluxerInstallStatus.installer:
        close();
      case FluxerInstallStatus.success:
        break;
      case FluxerInstallStatus.failed:
        fail(message);
    }
  });

  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          phase,
          error,
          FluxerBackgroundUpdate.progress,
          FluxerBackgroundUpdate.patchSizes,
          FluxerBackgroundUpdate.applying,
        ]),
        builder: (ctx, _) {
          final p = phase.value;
          final progress = FluxerBackgroundUpdate.progress.value;
          final Widget content;
          switch (p) {
            case _Phase.downloading:
              content = FluxerUpdateProgress(
                progress: progress,
                total: update.fluxerSize,
                patch: FluxerBackgroundUpdate.patchSizes.value,
                applying: FluxerBackgroundUpdate.applying.value,
              );
            case _Phase.installing:
            case _Phase.slow:
              content = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LinearProgressIndicator(minHeight: 8),
                  const SizedBox(height: 12),
                  Text(s.updateInstallingNow),
                  if (p == _Phase.slow) ...[
                    const SizedBox(height: 8),
                    Text(s.updateSlow, style: const TextStyle(fontSize: 12)),
                  ],
                ],
              );
            case _Phase.failed:
              content = Text(
                [s.updateFailed, ?error.value].join('\n\n'),
                style: const TextStyle(color: Colors.redAccent),
              );
          }
          return AlertDialog(
            title: Text(
              p == _Phase.downloading
                  ? s.updateDownloadingRelease(update.version.replaceFirst(RegExp('^[vV]'), ''))
                  : s.updateToRelease(update.version.replaceFirst(RegExp('^[vV]'), '')),
            ),
            content: SizedBox(width: 420, child: content),
            actions: [
              if (p == _Phase.downloading)
                TextButton(autofocus: true, onPressed: close, child: Text(s.updateKeepInBackground)),
              if (p == _Phase.slow)
                TextButton(
                  autofocus: true,
                  onPressed: () async {
                    if (await FluxerBackgroundUpdate.openAndroidInstaller()) {
                      close();
                    } else {
                      fail(null);
                    }
                  },
                  child: Text(s.updateUseAndroidInstaller),
                ),
              if (p == _Phase.failed) ...[
                TextButton(onPressed: close, child: Text(s.close)),
                if (FluxerBackgroundUpdate.ready.value?.version == update.version)
                  TextButton(autofocus: true, onPressed: () => unawaited(install()), child: Text(s.retry)),
              ],
            ],
          );
        },
      ),
    ),
  ).whenComplete(() {
    dialogOpen = false;
    _open = false;
    slow?.cancel();
    unawaited(sub?.cancel());
  });

  if (phase.value == _Phase.downloading) {
    final result = await FluxerBackgroundUpdate.prepare(update, force: true);
    if (result != FluxerUpdateDownload.ready) {
      downloaded = false;
      close();
    } else if (dialogOpen) {
      await install();
    }
  } else {
    await install();
  }
  if (!downloaded) {
    await dialog;
    return false;
  }
  return true;
}
