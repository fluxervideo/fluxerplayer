// FluxerPlayer: qué archivo de Android se descarga al actualizar: el de este
// procesador (menos de la mitad de tamaño) o, si la versión no lo trae, el
// completo. Los crea fluxer/split_apk.sh.

import '../../util/game_cores_abi_stub.dart'
    if (dart.library.io) '../../util/game_cores_abi_io.dart';

/// El final del nombre del archivo de este procesador; null si no hay.
String? fluxerApkSuffix([String? abi]) => switch ((abi ?? currentAbiTag()).toLowerCase()) {
      'androidarm64' => '_arm64-v8a.update',
      'androidarm' => '_armeabi-v7a.update',
      _ => null,
    };

/// ¿Es un APK, completo o de un procesador?
bool fluxerIsApk(Uri uri) {
  final path = uri.path.toLowerCase();
  return path.endsWith('.apk') || path.endsWith('.update');
}
