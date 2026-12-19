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
import 'fluxer_apk_patch.dart';
import 'fluxer_background_update.dart';
import 'fluxer_update_progress.dart';

const _channel = MethodChannel('fluxer/apk_installer');

/// ¿Esta copia se actualiza descargando el APK desde la app?
bool get fluxerAndroidInAppUpdate =>
    !kIsWeb &&
    Platform.isAndroid &&
    AppDistribution.channel == DistributionChannel.apk;

/// Al pulsar actualizar: si parece que no cabe, dice cuánto hay que liberar.
/// Es una estimación, así que deja intentarlo igualmente. False: no seguir.
Future<bool> fluxerConfirmUpdateSpace(BuildContext context, DesktopUpdateInfo update) async {
  final size = update.fluxerSize;
  if (!fluxerAndroidInAppUpdate || size == null) return true;
  var missing = 0;
  try {
    missing = await _channel.invokeMethod<int>('missingSpace', {'name': FluxerBackgroundUpdate.fileName(update), 'size': size}) ?? 0;
  } catch (_) {}
  if (missing <= 0 || !context.mounted) return true;
  final s = FluxerStrings.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.updateNoSpaceTitle),
          content: Text(s.updateNoSpaceText((missing / (1024 * 1024)).ceil())),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(s.updateTryAnyway)),
            TextButton(autofocus: true, onPressed: () => Navigator.of(ctx).pop(false), child: Text(s.cancel)),
          ],
        ),
      ) ??
      false;
}

/// Descarga el APK de [update] (si no está ya descargado en segundo plano) y
/// lo instala. Con [visible], siempre con el instalador de Android, el que
/// funciona en todos los aparatos.
Future<void> fluxerDownloadAndInstallApk(BuildContext context, DesktopUpdateInfo update, {bool visible = false}) async {
  if (!await fluxerConfirmUpdateSpace(context, update) || !context.mounted) return;
  final s = FluxerStrings.of(context);
  final progress = ValueNotifier<double?>(null);
  final patchSizes = ValueNotifier<(int, int)?>(null);
  final applying = ValueNotifier<bool>(false);
  final error = ValueNotifier<String?>(null);
  final installing = ValueNotifier<bool>(false);
  final cancel = CancelToken();
  var dialogOpen = true;

  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(s.updateDownloadingRelease(update.version.replaceFirst(RegExp('^[vV]'), ''))),
      content: SizedBox(
        width: 420,
        child: AnimatedBuilder(
          animation: Listenable.merge([progress, error, installing, patchSizes, applying]),
          builder: (_, _) {
            final message = error.value;
            if (message != null) return Text(message, style: const TextStyle(color: Colors.redAccent));
            final value = installing.value ? null : progress.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (installing.value) ...[
                  const LinearProgressIndicator(minHeight: 8),
                  const SizedBox(height: 12),
                  Text(s.updateInstalling),
                ] else
                  FluxerUpdateProgress(
                    progress: value,
                    total: update.fluxerSize,
                    patch: patchSizes.value,
                    applying: applying.value,
                  ),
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
      // Primero solo lo que cambia; si no hay o no cuadra, entera.
      final patched = await fluxerTryPatch(
            update,
            File(path),
            cancel: cancel,
            onProgress: (v) => progress.value = v,
            onStart: (reused, download) => patchSizes.value = (reused, download),
            onApplying: () => applying.value = true,
          ) &&
          await FluxerBackgroundUpdate.isValid(File(path), update);
      if (cancel.isCancelled) return;
      applying.value = false;
      if (!patched) {
        patchSizes.value = null;
        progress.value = null;
        await Dio().downloadUri(
          update.downloadUri,
          path,
          cancelToken: cancel,
          onReceiveProgress: (received, total) {
            if (total > 0) progress.value = received / total;
          },
        );
      }
      if (cancel.isCancelled) return;
    }

    installing.value = true;
    await _channel.invokeMethod<Object?>('install', {'name': fileName, 'visible': visible});
    if (dialogOpen && context.mounted) Navigator.of(context, rootNavigator: true).pop();
  } catch (e) {
    if (cancel.isCancelled) return;
    debugPrint('FluxerPlayer: no se ha podido actualizar: $e');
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
