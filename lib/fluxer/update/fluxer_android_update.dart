// FluxerPlayer: Actualizar en Android: descarga el APK y abre el instalador.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/services/app_update_service.dart';
import '../../ui/navigation/app_router.dart';
import '../../ui/widgets/app_update_dialog.dart';
import '../../util/app_distribution.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_events.dart';
import 'fluxer_background_update.dart';

const _channel = MethodChannel('fluxer/apk_installer');

/// ¿Esta copia se actualiza descargando el APK desde la app?
bool get fluxerAndroidInAppUpdate =>
    !kIsWeb &&
    Platform.isAndroid &&
    AppDistribution.channel == DistributionChannel.apk;

/// Descarga el APK de [update] (si no está ya descargado en segundo plano) y
/// lo instala. Con [visible], siempre con el instalador de Android, el que
/// funciona en todos los aparatos.
Future<void> fluxerDownloadAndInstallApk(BuildContext context, DesktopUpdateInfo update, {bool visible = false}) async {
  final s = FluxerStrings.of(context);
  final progress = ValueNotifier<double?>(null);
  final error = ValueNotifier<String?>(null);
  final installing = ValueNotifier<bool>(false);
  final cancel = CancelToken();
  var dialogOpen = true;

  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(s.updateDownloading(update.version)),
      content: SizedBox(
        width: 420,
        child: AnimatedBuilder(
          animation: Listenable.merge([progress, error, installing]),
          builder: (_, _) {
            final message = error.value;
            if (message != null) return Text(message, style: const TextStyle(color: Colors.redAccent));
            final value = installing.value ? null : progress.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: value, minHeight: 8),
                const SizedBox(height: 12),
                Text(installing.value ? s.updateInstalling : value == null ? s.updatePreparing : '${(value * 100).toStringAsFixed(0)} %'),
                const SizedBox(height: 8),
                Text(s.updateInstallHint, style: const TextStyle(fontSize: 12)),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () {
            cancel.cancel();
            Navigator.of(ctx).pop();
          },
          child: Text(s.cancel),
        ),
      ],
    ),
  ).whenComplete(() => dialogOpen = false);

  try {
    final dir = Directory('${(await getTemporaryDirectory()).path}/fluxer_update');
    final fileName = FluxerBackgroundUpdate.fileName(update);
    final path = '${dir.path}/$fileName';
    // Ya descargada en segundo plano: no se descarga otra vez.
    if (FluxerBackgroundUpdate.ready.value?.version != update.version || !await File(path).exists()) {
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      await Dio().downloadUri(
        update.downloadUri,
        path,
        cancelToken: cancel,
        onReceiveProgress: (received, total) {
          if (total > 0) progress.value = received / total;
        },
      );
      if (cancel.isCancelled) return;
    }

    installing.value = true;
    FluxerEvents.log('app.update.install_started', version: update.version, message: visible ? 'Android, instalador de Android (Ajustes)' : 'Android, descarga con diálogo');
    await _channel.invokeMethod<Object?>('install', {'name': fileName, 'visible': visible});
    FluxerEvents.flushLater();
    if (dialogOpen && context.mounted) Navigator.of(context, rootNavigator: true).pop();
  } catch (e) {
    if (cancel.isCancelled) return;
    debugPrint('FluxerPlayer: no se ha podido actualizar: $e');
    FluxerEvents.log('app.update.install_failed', version: update.version, message: e, detail: 'Android, descarga con diálogo');
    error.value = s.updateFailed;
  }
  await dialog;
}

/// El aviso automático de versión nueva (app_update_banner.dart), en Android:
/// en el móvil descarga e instala; en la tele enseña el diálogo para
/// elegir con el mando. Devuelve false si no hay dónde enseñarlo.
bool fluxerOfferAndroidUpdate(DesktopUpdateInfo update, {required bool fromButton}) {
  final context = appRouter.routerDelegate.navigatorKey.currentContext;
  if (context == null || !context.mounted) return false;
  if (fromButton) {
    fluxerDownloadAndInstallApk(context, update);
  } else if (PlatformDetection.useLeanbackUi) {
    showAppUpdateDialog(context, update);
  } else {
    return false;
  }
  return true;
}
