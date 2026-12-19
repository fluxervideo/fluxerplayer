// FluxerPlayer: la instalación de la app en el Hub. Al abrir la app se da de
// alta (o se pone al día) sin cuenta; el usuario no ve nada salvo el código
// corto, pequeño, en la pantalla de entrar. Sin sesión, el Hub la maneja por
// el canal de la instalación (fluxer_direct.dart, fluxer_remote.dart).

import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart' show DeviceInfo;

import '../app_login/fluxer_login_service.dart';
import '../fluxer_build_info.dart';
import '../fluxer_config.dart';
import '../remote/fluxer_direct.dart';
import '../remote/fluxer_remote.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_min_version.dart';
import 'fluxer_hub_client.dart';

class FluxerInstall {
  FluxerInstall._();

  static final FluxerInstall instance = FluxerInstall._();

  static const _idKey = 'fluxer_install_id';
  static const _secretKey = 'fluxer_install_secret';
  static const _codeKey = 'fluxer_install_code';

  final _storage = const FlutterSecureStorage();
  final _dio = Dio(
    BaseOptions(
      baseUrl: '$fluxerHubUrl/api/app/install',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: const {'Accept': 'application/json', 'X-Fluxer-Version': fluxerVersion},
    ),
  );

  String? _id;
  String? _secret;
  bool _loaded = false;
  Future<void>? _running;
  bool? _lastSignedIn;

  /// El código corto de la instalación (para la pantalla de entrar).
  final code = ValueNotifier<String?>(null);

  /// Las cabeceras de la instalación, para que el Hub la una a la cuenta.
  Map<String, String> get headers =>
      _id == null || _secret == null ? const {} : {'X-Fluxer-Install': _id!, 'X-Install-Secret': _secret!};

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      _id = await _storage.read(key: _idKey);
      _secret = await _storage.read(key: _secretKey);
      code.value = await _storage.read(key: _codeKey);
    } catch (_) {}
  }

  /// Avisa al Hub (al abrir la app y al quedarse sin sesión). Sin sesión,
  /// abre el canal de la instalación para el control remoto.
  Future<void> report() {
    if (kIsWeb) return Future.value();
    return _running ??= _report().whenComplete(() => _running = null);
  }

  Future<void> _report() async {
    await _load();
    final signedIn = await _signedIn();
    final device = GetIt.instance.isRegistered<DeviceInfo>() ? GetIt.instance<DeviceInfo>() : null;
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '',
        data: {
          'install_id': ?_id,
          'secret': ?_secret,
          if (device != null) ...{
            // Igual que al pedir código (app-login/start): el mismo aparato en Emby.
            'device_id': FluxerLoginService.deviceField(device.id, 100),
            'device_name': FluxerLoginService.deviceField(device.name, 80),
            'client_name': FluxerLoginService.deviceField(device.appName, 60),
          },
          'app_version': fluxerVersion,
          'platform': Platform.operatingSystem,
          'os': await _os(),
          'ui': FluxerRemote.instance.uiProfile,
          'channel': FluxerBetaChannel.enabled ? 'beta' : 'stable',
          'protocol': FluxerRemote.protocol,
          'signed_in': signedIn,
        },
      );
      final data = response.data ?? const {};
      final id = data['install_id']?.toString();
      final secret = data['secret']?.toString();
      if (id != null && id != _id) await _save(_idKey, _id = id);
      if (secret != null) await _save(_secretKey, _secret = secret);
      final newCode = data['code']?.toString();
      if (newCode != null && newCode != code.value) {
        code.value = newCode;
        await _save(_codeKey, newCode);
      }
      _lastSignedIn = signedIn;
      unawaited(FluxerMinVersion.set(data['min_version']?.toString()));
      final direct = data['direct'];
      if (!signedIn && direct is Map) startAnonymous(Map<String, dynamic>.from(direct));
    } catch (_) {
      // Sin conexión: la próxima vez que se abra.
    }
  }

  /// Sin sesión: la conexión directa con el canal de la instalación.
  void startAnonymous(Map<String, dynamic> direct) {
    final device = GetIt.instance.isRegistered<DeviceInfo>() ? GetIt.instance<DeviceInfo>() : null;
    if (device == null || _id == null || FluxerHubClient.activeOwner != null) return;
    FluxerDirect.instance.start(config: direct, deviceId: device.id, owner: null);
  }

  /// La app se ha quedado sin sesión (pantalla de entrar): si el Hub la
  /// tenía con sesión, se lo dice y abre el canal de la instalación.
  Future<void> signedOut() async {
    if (_lastSignedIn == false && FluxerDirect.instance.isAnonymous) return;
    await report();
  }

  /// POST a la instalación (`install/<path>`) con sus cabeceras. True si el Hub lo ha recibido.
  Future<bool> post(String path, Map<String, dynamic> body) async => (await postJson(path, body)) != null;

  /// Una imagen del directo (JPEG en el cuerpo).
  Future<bool> postBytes(String path, Uint8List bytes) async {
    await _load();
    if (_id == null || _secret == null) return false;
    try {
      await _dio.post<dynamic>(
        '/$path',
        data: bytes,
        options: Options(headers: headers, contentType: 'image/jpeg', sendTimeout: const Duration(seconds: 10)),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Como [post], con la respuesta del Hub (null si falla).
  Future<Map<String, dynamic>?> postJson(String path, Map<String, dynamic> body) async {
    await _load();
    if (_id == null || _secret == null) return null;
    try {
      final response = await _dio.post<dynamic>(
        '/$path',
        data: body,
        options: Options(headers: headers, sendTimeout: const Duration(seconds: 30)),
      );
      final data = response.data;
      return data is Map ? Map<String, dynamic>.from(data) : const {};
    } on DioException catch (e) {
      // El Hub ya no la conoce (borrada): la próxima vez se da de alta otra.
      if (e.response?.statusCode == 401) {
        _id = null;
        _secret = null;
        await _save(_idKey, null);
        await _save(_secretKey, null);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Con algún token del Hub guardado (aunque la sesión aún no se haya
  /// abierto al arrancar). Al cerrar sesión se borra.
  Future<bool> _signedIn() => FluxerHubClient.instance.isLinked;

  Future<void> _save(String key, String? value) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {}
  }

  static Future<String> _os() async {
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await plugin.androidInfo;
        return 'Android ${a.version.release} (SDK ${a.version.sdkInt})';
      }
      if (Platform.isWindows) {
        final w = await plugin.windowsInfo;
        return '${w.productName} ${w.displayVersion} (${w.buildNumber})';
      }
    } catch (_) {}
    final v = Platform.operatingSystemVersion;
    return v.length > 120 ? v.substring(0, 120) : v;
  }
}
