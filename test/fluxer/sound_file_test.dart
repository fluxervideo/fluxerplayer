import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/sound/fluxer_sound_file.dart';
import 'package:moonfin/fluxer/sound/fluxer_sounds.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('en Android cada sonido sale de los archivos de la versión en uso, no del APK', () async {
    final folder = Directory.systemTemp.createTempSync('sonidos');
    PathProviderPlatform.instance = _Paths(folder.path);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      folder.deleteSync(recursive: true);
    });
    for (final sound in FluxerSound.values.where((s) => s != FluxerSound.own)) {
      final asset = 'assets/fluxer/sounds/${sound.file}.mp3';
      final uri = await fluxerSoundUri(asset);
      expect(uri, startsWith(folder.path));
      final data = await rootBundle.load(asset);
      expect(File(uri).readAsBytesSync(), data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    }
    await expectLater(fluxerSoundUri('assets/no_existe.mp3'), throwsA(anything));
  });

  test('en lo demás, como siempre', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(await fluxerSoundUri('assets/a.mp3'), 'asset:///assets/a.mp3');
  });
}
