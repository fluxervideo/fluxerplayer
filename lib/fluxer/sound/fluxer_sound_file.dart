// FluxerPlayer: de dónde saca el reproductor un sonido de la app.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

final _files = <String, Future<String>>{};

/// En Android, media_kit busca los `asset://` en el APK instalado, y tras una
/// actualización sin reinstalar (FluxerRuntime.kt) lo nuevo no está ahí: se
/// saca con Flutter, que sí lee los de la versión en uso, a un archivo.
Future<String> fluxerSoundUri(String asset) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return 'asset:///$asset';
  try {
    return await (_files[asset] ??= _copy(asset));
  } catch (_) {
    _files.remove(asset)?.ignore();
    rethrow;
  }
}

Future<String> _copy(String asset) async {
  final data = await rootBundle.load(asset);
  final support = await getApplicationSupportDirectory();
  final file = File('${support.path}/fluxer_sounds/${asset.split('/').last}');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
  return file.path;
}
