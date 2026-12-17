import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/app_update_service.dart';
import 'package:moonfin/fluxer/update/fluxer_apk_asset.dart';
import 'package:moonfin/fluxer/update/fluxer_background_update.dart';

DesktopUpdateInfo _info(String url, {int? size, String? sha}) => DesktopUpdateInfo(
  version: 'v1.7.0-beta.1',
  downloadUri: Uri.parse(url),
  releaseNotesUrl: 'https://example.com',
  fluxerSize: size,
  fluxerSha256: sha,
);

void main() {
  const apk = 'https://example.com/FluxerPlayer_Android.apk';

  test('the file name carries the version', () {
    expect(FluxerBackgroundUpdate.fileName(_info(apk)), 'FluxerPlayer-1.7.0-beta.1.apk');
    expect(FluxerBackgroundUpdate.fileName(_info('https://example.com/a.exe')), 'FluxerPlayer-1.7.0-beta.1.exe');
  });

  test('a download is only valid with the right size and hash', () async {
    final dir = await Directory.systemTemp.createTemp('fluxer_update');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.apk')..writeAsBytesSync([1, 2, 3]);
    final sha = sha256.convert([1, 2, 3]).toString();
    expect(await FluxerBackgroundUpdate.isValid(file, _info(apk)), isTrue);
    expect(await FluxerBackgroundUpdate.isValid(file, _info(apk, size: 3, sha: sha)), isTrue);
    expect(await FluxerBackgroundUpdate.isValid(file, _info(apk, size: 4, sha: sha)), isFalse);
    expect(await FluxerBackgroundUpdate.isValid(file, _info(apk, size: 3, sha: 'x')), isFalse);
  });

  test('nothing downloads in the background where it cannot install', () {
    expect(FluxerBackgroundUpdate.supports(_info(apk)), isFalse);
  });

  test('each processor downloads its own file, saved as an APK', () {
    expect(fluxerApkSuffix('androidarm64'), '_arm64-v8a.update');
    expect(fluxerApkSuffix('androidarm'), '_armeabi-v7a.update');
    // Sin archivo propio: el completo.
    expect(fluxerApkSuffix('androidx64'), isNull);
    const own = 'https://example.com/FluxerPlayer_Android_arm64-v8a.update';
    expect(fluxerIsApk(Uri.parse(own)), isTrue);
    expect(fluxerIsApk(Uri.parse('https://example.com/a.exe')), isFalse);
    expect(FluxerBackgroundUpdate.fileName(_info(own)), 'FluxerPlayer-1.7.0-beta.1.apk');
    // Las versiones anteriores cogen el primero que acabe en .apk: solo el completo.
    expect(own.endsWith('.apk'), isFalse);
  });
}
