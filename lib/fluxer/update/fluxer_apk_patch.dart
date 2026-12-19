// FluxerPlayer: en Android, si la versión nueva trae diferencias desde la
// instalada, se bajan solo esas y se rehace el APK (FluxerApkPatch.kt). Quien
// llama comprueba el resultado con el SHA-256 y, si no vale, baja el entero.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../data/services/app_update_service.dart';

const _channel = MethodChannel('fluxer/apk_installer');

/// Intenta dejar en [target] (dentro de cache/fluxer_update/) el APK de
/// [update] a partir de las diferencias. False: no hay o no se ha podido.
Future<bool> fluxerTryPatch(
  DesktopUpdateInfo update,
  File target, {
  CancelToken? cancel,
  void Function(double)? onProgress,
  void Function(int reused, int download)? onStart,
  void Function()? onApplying,
}) async {
  if (kIsWeb || !Platform.isAndroid || update.fluxerPatches.isEmpty || update.fluxerSha256 == null) return false;
  final patchFile = File('${target.path}.patch');
  try {
    final hash = await _channel.invokeMethod<String>('baseSha256');
    if (hash == null || hash.length < 16) return false;
    final patch = update.fluxerPatches[hash.substring(0, 16).toLowerCase()];
    if (patch == null) return false;
    final total = update.fluxerSize;
    final size = patch.size;
    if (total != null && size != null && total > size) onStart?.call(total - size, size);
    await Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 60)))
        .downloadUri(
          patch.uri,
          patchFile.path,
          cancelToken: cancel,
          onReceiveProgress: (received, total) {
            if (total > 0) onProgress?.call(received / total);
          },
        );
    if (cancel?.isCancelled ?? false) return false;
    if (patch.size != null && await patchFile.length() != patch.size) return false;
    onApplying?.call();
    return await _channel.invokeMethod<bool>('applyPatch', {
          'patch': patchFile.uri.pathSegments.last,
          'out': target.uri.pathSegments.last,
        }) ??
        false;
  } catch (e) {
    debugPrint('FluxerPlayer: sin diferencias, se baja entera: $e');
    return false;
  } finally {
    try {
      if (await patchFile.exists()) await patchFile.delete();
    } catch (_) {}
  }
}
