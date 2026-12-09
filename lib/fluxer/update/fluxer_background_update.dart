// FluxerPlayer: la versión nueva se descarga en segundo plano (Windows, y
// Android si deja actualizarse sin preguntar); el botón de actualizar solo
// reinicia con ella ya puesta.

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:playback_core/playback_core.dart';

import '../../data/services/app_update_service.dart';
import '../../util/app_distribution.dart';
import '../fluxer_build_info.dart';
import '../hub/fluxer_events.dart';
import 'fluxer_android_update.dart';
import 'fluxer_beta_channel.dart';

/// [waiting]: más tarde (se está reproduciendo algo). [busy]: ya hay una
/// descarga en marcha. [manual]: no se ha podido; se descarga al pulsar.
enum FluxerUpdateDownload { ready, waiting, busy, manual }

class FluxerBackgroundUpdate {
  FluxerBackgroundUpdate._();

  /// La versión descargada y comprobada, lista para instalar.
  static final ready = ValueNotifier<DesktopUpdateInfo?>(null);

  static const _channel = MethodChannel('fluxer/apk_installer');
  static bool _busy = false;
  static bool _installing = false;
  static bool _androidSilent = false;

  static bool get _windows =>
      !kIsWeb && Platform.isWindows && AppDistribution.channel == DistributionChannel.windows;

  static bool supports(DesktopUpdateInfo update) {
    final path = update.downloadUri.path.toLowerCase();
    return update.downloadUri.isScheme('https') &&
        ((fluxerAndroidInAppUpdate && _androidSilent && path.endsWith('.apk')) || (_windows && path.endsWith('.exe')));
  }

  /// «FluxerPlayer-1.2.0-beta.1.apk».
  @visibleForTesting
  static String fileName(DesktopUpdateInfo update) {
    final version = update.version.replaceFirst(RegExp('^[vV]'), '').replaceAll(RegExp(r'[^0-9A-Za-z.\-]'), '_');
    return 'FluxerPlayer-$version${update.downloadUri.path.toLowerCase().endsWith('.exe') ? '.exe' : '.apk'}';
  }

  // En Android es la carpeta que lee FluxerApkInstaller.kt.
  static Future<Directory> _dir() async =>
      Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}fluxer_update');

  static Future<File> _file(DesktopUpdateInfo update) async =>
      File('${(await _dir()).path}${Platform.pathSeparator}${fileName(update)}');

  static Future<FluxerUpdateDownload> prepare(DesktopUpdateInfo update) async {
    if (ready.value?.version == update.version) return FluxerUpdateDownload.ready;
    if (_busy) return FluxerUpdateDownload.busy;
    _busy = true;
    try {
      final file = await _file(update);
      if (!(await file.exists() && await isValid(file, update))) {
        if (await _onlyMobileData()) return FluxerUpdateDownload.manual;
        if (_playing) return FluxerUpdateDownload.waiting;
        await file.parent.create(recursive: true);
        final part = File('${file.path}.part');
        await Dio(
          BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 60)),
        ).downloadUri(update.downloadUri, part.path);
        if (!await isValid(part, update)) {
          await part.delete();
          FluxerEvents.log('app.update.download_failed', version: update.version, message: 'El archivo no coincide (tamaño o SHA-256)');
          return FluxerUpdateDownload.manual;
        }
        if (await file.exists()) await file.delete();
        await part.rename(file.path);
        FluxerEvents.log('app.update.downloaded', version: update.version);
      }
      await _clean(keep: file.path);
      // Android: el APK ya copiado al instalador, para no esperar al pulsar.
      if (Platform.isAndroid) {
        try {
          await _channel.invokeMethod<bool>('prepare', {'name': fileName(update)});
        } catch (_) {}
      }
      ready.value = update;
      return FluxerUpdateDownload.ready;
    } catch (e) {
      debugPrint('FluxerPlayer: no se ha podido descargar la actualización: $e');
      FluxerEvents.log('app.update.download_failed', version: update.version, message: e);
      return FluxerUpdateDownload.manual;
    } finally {
      _busy = false;
    }
  }

  /// Instala lo descargado, sin ventanas. False si no se ha podido.
  static Future<bool> install() async {
    final update = ready.value;
    if (update == null) return false;
    if (_installing) return true;
    _installing = true;
    try {
      final file = await _file(update);
      if (!await file.exists() || !await isValid(file, update)) {
        FluxerEvents.log('app.update.install_failed', version: update.version, message: await file.exists() ? 'El archivo descargado no coincide' : 'Falta el archivo descargado', detail: 'Botón, ya descargada');
        ready.value = null;
        return false;
      }
      FluxerEvents.log('app.update.install_started', version: update.version, message: 'Botón, ya descargada${Platform.isAndroid ? (_androidSilent ? ', sin preguntar' : '') : ''}');
      if (Platform.isWindows) {
        await FluxerEvents.flush();
        await Process.start(file.path, fluxerSilentInstallArgs, mode: ProcessStartMode.detached);
        exit(0);
      }
      await _channel.invokeMethod<bool>('install', {'name': fileName(update)});
      FluxerEvents.flushLater();
      return true;
    } catch (e) {
      debugPrint('FluxerPlayer: no se ha podido instalar la actualización: $e');
      FluxerEvents.log('app.update.install_failed', version: update.version, message: e, detail: 'Botón, ya descargada');
      ready.value = null;
      return false;
    } finally {
      _installing = false;
    }
  }

  /// Al cerrar la app en Windows: instala lo descargado y no la vuelve a abrir.
  static Future<void> installOnClose() async {
    final update = ready.value;
    if (update == null || !_windows || _installing) return;
    _installing = true;
    try {
      final file = await _file(update);
      if (!await file.exists() || !await isValid(file, update)) return;
      FluxerEvents.log('app.update.install_started', version: update.version, message: 'Windows, al cerrar la app');
      await Process.start(file.path, [...fluxerSilentInstallArgs, '/FLUXERCLOSE=1'], mode: ProcessStartMode.detached);
    } catch (e) {
      debugPrint('FluxerPlayer: no se ha podido actualizar al cerrar: $e');
    } finally {
      _installing = false;
    }
  }

  /// Al abrir: mira si Android deja actualizarse sin preguntar (si no, todo
  /// como antes) y quita lo descargado de versiones que ya no son nuevas.
  static Future<void> cleanOld() async {
    if (fluxerAndroidInAppUpdate) {
      try {
        _androidSilent = await _channel.invokeMethod<bool>('canUpdateSilently') ?? false;
      } catch (_) {
        _androidSilent = false;
      }
    }
    try {
      await _clean();
    } catch (_) {}
  }

  /// Borra las descargas menos [keep]; sin él, solo las ya instaladas o a medias.
  static Future<void> _clean({String? keep}) async {
    if (!fluxerAndroidInAppUpdate && !_windows) return;
    final dir = await _dir();
    if (!await dir.exists()) return;
    await for (final f in dir.list()) {
      if (f is! File || f.path == keep) continue;
      final version = RegExp(r'FluxerPlayer-(\d.*)\.(?:apk|exe)$').firstMatch(f.path)?.group(1);
      if (keep == null && version != null && fluxerCompareVersions(version, fluxerVersion) > 0) continue;
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  /// El tamaño y el SHA-256 que da GitHub, si los da.
  @visibleForTesting
  static Future<bool> isValid(File file, DesktopUpdateInfo update) async {
    final length = await file.length();
    if (length == 0 || (update.fluxerSize != null && length != update.fluxerSize)) return false;
    final expected = update.fluxerSha256;
    if (expected == null) return true;
    return await _sha256(file.path) == expected.toLowerCase();
  }

  // En otro hilo: en una tele tarda segundos.
  static Future<String> _sha256(String path) =>
      Isolate.run(() async => (await sha256.bind(File(path).openRead()).first).toString());

  static bool get _playing =>
      GetIt.instance.isRegistered<PlaybackManager>() && GetIt.instance<PlaybackManager>().state.isPlaying;

  static Future<bool> _onlyMobileData() async {
    if (!Platform.isAndroid) return false;
    try {
      final live = (await Connectivity().checkConnectivity())
          .where((r) => r != ConnectivityResult.none && r != ConnectivityResult.vpn);
      return live.isNotEmpty && live.every((r) => r == ConnectivityResult.mobile);
    } catch (_) {
      return false;
    }
  }
}

/// El instalador de Windows sin ventanas; al acabar vuelve a abrir la app.
const fluxerSilentInstallArgs = ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS'];
