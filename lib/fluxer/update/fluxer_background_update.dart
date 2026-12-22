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
import 'fluxer_android_update.dart';
import 'fluxer_apk_asset.dart';
import 'fluxer_apk_patch.dart';
import 'fluxer_auto_install.dart';
import 'fluxer_beta_channel.dart';

/// [waiting]: más tarde (se está reproduciendo algo). [busy]: ya hay una
/// descarga en marcha. [manual]: no se ha podido; se descarga al pulsar.
enum FluxerUpdateDownload { ready, waiting, busy, manual }

/// Cómo ha empezado la instalación. [committed]: en marcha (Android avisa
/// por [FluxerBackgroundUpdate.installStatus]); [installer]: se ha abierto el
/// instalador de Android; [busy]: ya había una en marcha.
enum FluxerInstallStart { committed, installer, busy, failed }

/// Lo que dice Android de la instalación en marcha. [confirm]: ha abierto su
/// ventana para confirmar; [installer]: ha abierto su instalador.
enum FluxerInstallStatus { confirm, installer, success, failed }

class FluxerBackgroundUpdate {
  FluxerBackgroundUpdate._();

  /// La versión descargada y comprobada, lista para instalar.
  static final ready = ValueNotifier<DesktopUpdateInfo?>(null);

  /// La versión que se está descargando y cuánto lleva (0–1; null sin saberlo).
  static final downloading = ValueNotifier<String?>(null);
  static final progress = ValueNotifier<double?>(null);

  /// Con diferencias: lo que se aprovecha del APK instalado y lo que se baja
  /// (bytes); [progress] es entonces de lo que se baja. [applying]: ya
  /// bajadas, rehaciendo el APK.
  static final patchSizes = ValueNotifier<(int, int)?>(null);
  static final applying = ValueNotifier<bool>(false);

  static final _status = StreamController<(FluxerInstallStatus, String?)>.broadcast();
  static Stream<(FluxerInstallStatus, String?)> get installStatus => _status.stream;

  static const _channel = MethodChannel('fluxer/apk_installer');
  static Future<FluxerUpdateDownload>? _current;
  static bool _installing = false;
  static bool _androidSilent = false;
  static bool _sessionReady = false;

  /// Android: lo descargado se puede usar sin reinstalar (solo cambia el
  /// código de la app; FluxerRuntime.kt): basta con reiniciar la app.
  static bool _hotReady = false;

  /// ¿Se puede instalar sin preguntar y sin esperas (sin reinstalar, o con el
  /// APK ya copiado al instalador de Android)?
  static bool get canInstallSilently => _hotReady || (_androidSilent && _sessionReady);

  /// Lo descargado se aplica sin reinstalar: solo reinicia la app.
  static bool get canApplyWithoutReinstall => _hotReady;

  /// La descarga en marcha, si hay.
  static Future<FluxerUpdateDownload>? get pendingDownload => _current;

  /// ¿[update] tiene la misma base que el APK instalado? Entonces, una vez
  /// descargada, se aplicará sin reinstalar. False si no se sabe.
  static Future<bool> sameRuntimeBase(DesktopUpdateInfo update) async {
    final base = update.fluxerRuntimeBase;
    if (base == null || !fluxerAndroidInAppUpdate) return false;
    try {
      return await _channel.invokeMethod<String>('runtimeBase') == base;
    } catch (_) {
      return false;
    }
  }
  static bool _listening = false;

  static bool get _windows =>
      !kIsWeb && Platform.isWindows && AppDistribution.channel == DistributionChannel.windows;

  /// ¿Esta copia puede instalarse sola (Android con APK y Windows)?
  static bool get supported => fluxerAndroidInAppUpdate || _windows;

  static bool supports(DesktopUpdateInfo update) {
    final path = update.downloadUri.path.toLowerCase();
    return update.downloadUri.isScheme('https') &&
        ((fluxerAndroidInAppUpdate && fluxerIsApk(update.downloadUri)) || (_windows && path.endsWith('.exe')));
  }

  /// «FluxerPlayer-1.2.0-beta.1.apk».
  static String fileName(DesktopUpdateInfo update) {
    final version = update.version.replaceFirst(RegExp('^[vV]'), '').replaceAll(RegExp(r'[^0-9A-Za-z.\-]'), '_');
    return 'FluxerPlayer-$version${update.downloadUri.path.toLowerCase().endsWith('.exe') ? '.exe' : '.apk'}';
  }

  // En Android es la carpeta que lee FluxerApkInstaller.kt.
  static Future<Directory> _dir() async =>
      Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}fluxer_update');

  static Future<File> _file(DesktopUpdateInfo update) async =>
      File('${(await _dir()).path}${Platform.pathSeparator}${fileName(update)}');

  /// ¿Está ya descargada? Se comprobó entera al descargarla: aquí basta con el
  /// tamaño (el SHA-256 tarda segundos en una tele).
  static Future<bool> isDownloaded(DesktopUpdateInfo update) async {
    final file = await _file(update);
    if (!await file.exists()) return false;
    final size = update.fluxerSize;
    return size != null ? await file.length() == size : await isValid(file, update);
  }

  /// Descarga [update]. Con [force] (lo ha pedido el usuario) se descarga
  /// aunque se esté reproduciendo o solo haya datos móviles, y si ya hay una
  /// descarga en marcha se espera a que acabe.
  static Future<FluxerUpdateDownload> prepare(DesktopUpdateInfo update, {bool force = false}) {
    if (ready.value?.version == update.version) return Future.value(FluxerUpdateDownload.ready);
    final current = _current;
    if (current != null) return force ? current : Future.value(FluxerUpdateDownload.busy);
    final next = _prepare(update, force: force);
    _current = next;
    return next.whenComplete(() => _current = null);
  }

  static Future<FluxerUpdateDownload> _prepare(DesktopUpdateInfo update, {required bool force}) async {
    try {
      final file = await _file(update);
      if (!await isDownloaded(update)) {
        if (!force && await _onlyMobileData()) return FluxerUpdateDownload.manual;
        if (!force && _playing) return FluxerUpdateDownload.waiting;
        await file.parent.create(recursive: true);
        final part = File('${file.path}.part');
        progress.value = null;
        downloading.value = update.version;
        // Primero solo lo que cambia; si no hay o no cuadra, entera.
        final patched = await fluxerTryPatch(
              update,
              part,
              onProgress: (v) => progress.value = v,
              onStart: (reused, download) => patchSizes.value = (reused, download),
              onApplying: () => applying.value = true,
            ) &&
            await isValid(part, update);
        applying.value = false;
        if (!patched) {
          patchSizes.value = null;
          progress.value = null;
          await Dio(
            BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 60)),
          ).downloadUri(
            update.downloadUri,
            part.path,
            onReceiveProgress: (received, total) {
              if (total > 0) progress.value = received / total;
            },
          );
        }
        if (!patched && !await isValid(part, update)) {
          await part.delete();
          return FluxerUpdateDownload.manual;
        }
        if (await file.exists()) await file.delete();
        await part.rename(file.path);
      }
      await _clean(keep: file.path);
      // Android: el APK ya copiado al instalador, para no esperar al pulsar.
      // Solo si deja actualizar sin preguntar: si no, esa copia no se usa y
      // ocupa otro tanto (en un Fire TV no cabe).
      if (Platform.isAndroid) {
        _sessionReady = false;
        try {
          _hotReady = await _channel.invokeMethod<bool>('canApplyHot', {'name': fileName(update)}) ?? false;
        } catch (_) {
          _hotReady = false;
        }
        try {
          if (_hotReady) {
            // Sin reinstalar no hace falta la copia para el instalador.
            await _channel.invokeMethod<void>('dropPrepared');
          } else if (_androidSilent) {
            _sessionReady = await _channel.invokeMethod<bool>('prepare', {'name': fileName(update)}) ?? false;
          } else {
            await _channel.invokeMethod<void>('dropPrepared');
          }
        } catch (_) {}
      }
      ready.value = update;
      return FluxerUpdateDownload.ready;
    } catch (e) {
      debugPrint('FluxerPlayer: no se ha podido descargar la actualización: $e');
      return FluxerUpdateDownload.manual;
    } finally {
      downloading.value = null;
      progress.value = null;
      patchSizes.value = null;
      applying.value = false;
    }
  }

  /// Escucha lo que dice Android de la instalación (FluxerApkInstaller.kt).
  static void _listen() {
    if (_listening || !Platform.isAndroid) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'installStatus') return null;
      final args = call.arguments;
      final status = args is Map ? '${args['status']}' : '';
      final message = args is Map ? args['message']?.toString() : null;
      final value = switch (status) {
        'confirm' => FluxerInstallStatus.confirm,
        'installer' => FluxerInstallStatus.installer,
        'success' => FluxerInstallStatus.success,
        _ => FluxerInstallStatus.failed,
      };
      if (value != FluxerInstallStatus.success) _installing = false;
      _status.add((value, message));
      return null;
    });
  }

  /// Instala lo descargado. Con [quiet] (el usuario está fuera de la app),
  /// Android no la vuelve a abrir ni avisa.
  static Future<FluxerInstallStart> install({bool quiet = false}) async {
    final update = ready.value;
    if (update == null) return FluxerInstallStart.failed;
    if (_installing) return FluxerInstallStart.busy;
    _installing = true;
    var keepBusy = false;
    try {
      // Ya se comprobó al descargar: aquí basta con el tamaño (el SHA-256
      // tarda segundos en un móvil).
      final file = await _file(update);
      final size = update.fluxerSize;
      if (!await file.exists() || (size != null && await file.length() != size)) {
        ready.value = null;
        return FluxerInstallStart.failed;
      }
      if (Platform.isWindows) {
        await Process.start(file.path, fluxerSilentInstallArgs, mode: ProcessStartMode.detached);
        exit(0);
      }
      _listen();
      final result = await _channel.invokeMethod<Object?>('install', {'name': fileName(update), 'quiet': quiet});
      switch (result) {
        case 'installer':
          return FluxerInstallStart.installer;
        case 'busy':
          return FluxerInstallStart.busy;
        default:
          // Hasta que Android diga algo (installStatus) no se empieza otra.
          keepBusy = true;
          return FluxerInstallStart.committed;
      }
    } catch (e) {
      debugPrint('FluxerPlayer: no se ha podido instalar la actualización: $e');
      ready.value = null;
      return FluxerInstallStart.failed;
    } finally {
      if (!keepBusy) _installing = false;
    }
  }

  /// El instalador de Android de siempre con lo descargado (si la instalación
  /// sin preguntar no avanza).
  static Future<bool> openAndroidInstaller() async {
    final update = ready.value;
    if (update == null || !Platform.isAndroid) return false;
    try {
      await _channel.invokeMethod<Object?>('openInstaller', {'name': fileName(update)});
      _installing = false;
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Android, al pulsar «Reiniciar para actualizar» o desde el Hub: la
  /// descarga si aún no está (lo ya descargado no se vuelve a bajar) y la
  /// instala directamente. Sola, solo cuando lo decide [FluxerAutoInstall].
  static Future<void> installNow(DesktopUpdateInfo update) async {
    if (!Platform.isAndroid) return;
    if (await prepare(update, force: true) != FluxerUpdateDownload.ready) return;
    await installReady();
  }

  /// Android: instala lo ya descargado (sin preguntar si Android lo deja; si
  /// no, con el instalador de Android, que funciona en todos). Sin pantallas
  /// de la app. Si no se puede, queda el botón de la barra y del menú.
  static Future<void> installReady({bool quiet = false}) async {
    if (!Platform.isAndroid) return;
    if (_androidSilent || _hotReady) {
      final started = await install(quiet: quiet);
      if (started == FluxerInstallStart.committed || started == FluxerInstallStart.installer || started == FluxerInstallStart.busy) return;
    }
    final ready = FluxerBackgroundUpdate.ready.value;
    if (ready == null || quiet) return;
    try {
      await _channel.invokeMethod<Object?>('openInstaller', {'name': fileName(ready)});
      _installing = false;
    } catch (_) {
      // Sin instalador: se queda el botón de actualizar.
    }
  }

  /// Al cerrar la app en Windows: instala lo descargado y no la vuelve a abrir
  /// (nada con «Instalar actualizaciones automáticamente» apagado).
  static Future<void> installOnClose() async {
    final update = ready.value;
    if (update == null || !_windows || _installing || !FluxerAutoInstall.enabled) return;
    _installing = true;
    try {
      final file = await _file(update);
      if (!await file.exists() || !await isValid(file, update)) return;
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
      // Esta versión arranca bien: si es una descargada, se queda.
      try {
        await _channel.invokeMethod<void>('runtimeStarted', {'version': fluxerVersion});
      } catch (_) {}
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
