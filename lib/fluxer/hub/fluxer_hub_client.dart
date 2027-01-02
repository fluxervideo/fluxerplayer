// FluxerPlayer: Cliente de la API de la app en la cuenta de Fluxer (token propio).

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../auth/repositories/session_repository.dart';
import '../fluxer_build_info.dart';
import '../fluxer_config.dart';
import 'fluxer_companions.dart';
import '../gaming/fluxer_rewards.dart';
import '../gaming/quiz/fluxer_quiz.dart';
import '../group/fluxer_group.dart';
import 'fluxer_direct_paths.dart';
import 'fluxer_install.dart';
import '../widgets/fluxer_row_title.dart';

class FluxerHubClient {
  FluxerHubClient._();

  static final FluxerHubClient instance = FluxerHubClient._();

  /// Token de cada usuario: `fluxer_hub_app_token:<servidor>:<usuario>`.
  /// La clave sola guarda el último vinculado, para entrar sin sesión abierta.
  static const _lastKey = 'fluxer_hub_app_token';

  final _storage = const FlutterSecureStorage();
  final _dio = Dio(
    BaseOptions(
      baseUrl: '$fluxerHubUrl/api/app/',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      // La versión, para las filas del inicio solo para la beta.
      headers: const {'Accept': 'application/json', 'X-Fluxer-Version': fluxerVersion},
    ),
  );

  final Map<String, String?> _tokens = {};

  /// No se pudo leer el almacén seguro: que falte un token no significa nada.
  bool storageUnavailable = false;

  /// Cambia cada vez que se guarda o se borra un token (fluxer_link_gate.dart).
  final linkChanges = ValueNotifier<int>(0);

  @visibleForTesting
  void forgetCachedTokens() {
    _tokens.clear();
    _meCache = null;
  }

  /// El usuario activo, como `<servidor>:<usuario>`.
  static String? get activeOwner => _activeOwner;

  static String? get _activeOwner {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<SessionRepository>()) return null;
    final session = getIt<SessionRepository>();
    final serverId = session.activeServerId;
    final userId = session.activeUserId;
    return serverId == null || userId == null ? null : '$serverId:$userId';
  }

  static String _keyFor(String? owner) => owner == null ? _lastKey : '$_lastKey:$owner';

  Future<String?> _read(String key) async {
    if (_tokens.containsKey(key)) return _tokens[key];
    String? value;
    try {
      value = await _storage.read(key: key);
    } catch (_) {
      storageUnavailable = true;
    }
    return _tokens[key] = value;
  }

  Future<void> _write(String key, String? value) async {
    _tokens[key] = value;
    linkChanges.value++;
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {
      // Sin almacén seguro (llavero bloqueado): vale para esta sesión.
    }
  }

  @visibleForTesting
  set debugAdapter(HttpClientAdapter adapter) => _dio.httpClientAdapter = adapter;

  @visibleForTesting
  void debugMe(String token, Map<String, dynamic> me) => _meCache = (token, DateTime.now(), me);

  /// El token del usuario activo; sin sesión abierta, el último vinculado.
  Future<String?> token() => _tokenOf(_activeOwner);

  Future<String?> _tokenOf(String? owner) async {
    if (owner == null) return _read(_lastKey);
    // Solo el suyo: el último guardado puede ser de otra cuenta.
    return _read(_keyFor(owner));
  }

  Future<bool> get isLinked async => (await token()) != null;

  /// ¿Ese usuario tiene su token? Sin él cuenta como no logueado.
  Future<bool> hasToken({required String serverId, required String userId}) async =>
      (await _tokenOf('$serverId:$userId')) != null;

  Future<void> saveToken(String token, {required String serverId, required String userId}) async {
    await _write(_keyFor('$serverId:$userId'), token);
    await _write(_lastKey, token);
  }

  Future<void> clearToken() => _clearTokenOf(_activeOwner);

  Future<void> _clearTokenOf(String? owner) async {
    final current = await _tokenOf(owner);
    _meCache = null;
    if (owner != null) await _write(_keyFor(owner), null);
    if (current != null && await _read(_lastKey) == current) await _write(_lastKey, null);
  }

  /// Estado del plan, servidor, avisos y URLs del portal. Null si la app no
  /// está vinculada o no hay conexión. Con [serverId] y [userId], los de ese
  /// usuario en vez del activo («Cambiar de usuario»).
  Future<Map<String, dynamic>?> me({bool fresh = false, String? serverId, String? userId}) async {
    // Lo piden varias pantallas a la vez (lateral, menú del usuario, avisos):
    // 1 minuto de caché.
    final owner = serverId != null && userId != null ? '$serverId:$userId' : _activeOwner;
    final current = await _tokenOf(owner);
    final cached = _meCache;
    if (!fresh && cached != null && cached.$1 == current &&
        DateTime.now().difference(cached.$2) < const Duration(minutes: 1)) {
      return cached.$3;
    }
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('me', options: options),
      owner: owner,
    );
    final data = response?.data;
    _meCache = data == null || current == null ? null : (current, DateTime.now(), data);
    if (data != null) {
      FluxerRewards.remember(owner, data['rewards']);
      _rememberGroup(owner, data['customer']);
      FluxerQuiz.remember(owner, data['quiz']);
      FluxerGroup.remember(owner, data['group_rooms']);
    }
    if (data != null && owner == _activeOwner) {
      await FluxerDirectPaths.save((data['server'] as Map?)?.cast<String, dynamic>());
      await fluxerSaveServerColors((data['server'] as Map?)?.cast<String, dynamic>());
    }
    return data;
  }

  (String, DateTime, Map<String, dynamic>)? _meCache;

  /// El primer grupo del cliente de cada usuario, de lo último que dijo el
  /// Hub; se guarda para enseñarlo también sin conexión.
  static final groups = ValueNotifier<Map<String, String?>>(const {});

  static String _groupKey(String owner) => 'fluxer_group_$owner';

  static String? groupOf(String? owner) {
    if (owner == null) return null;
    if (groups.value.containsKey(owner)) return groups.value[owner];
    final getIt = GetIt.instance;
    final saved = getIt.isRegistered<PreferenceStore>() ? getIt<PreferenceStore>().getString(_groupKey(owner)) : null;
    return saved == null || saved.isEmpty ? null : saved;
  }

  static void _rememberGroup(String? owner, Object? customer) {
    if (owner == null || customer is! Map) return;
    final group = (customer['groups'] as List? ?? const []).whereType<String>().firstOrNull;
    if (groups.value.containsKey(owner) && groups.value[owner] == group) return;
    groups.value = {...groups.value, owner: group};
    if (GetIt.instance.isRegistered<PreferenceStore>()) {
      unawaited(GetIt.instance<PreferenceStore>().setString(_groupKey(owner), group ?? ''));
    }
  }

  Future<void> acknowledgeNotice(int id) async {
    await _request((options) => _dio.post<dynamic>('notices/$id/acknowledge', options: options));
  }

  /// Manda un «Reportar un problema». Devuelve su número en FluxerHub, o
  /// null si la app ya no está vinculada.
  Future<int?> report({
    required String type,
    required String title,
    String? comment,
    String? symptom,
    String? embyItemId,
    String? embyItemType,
    int? seasonNumber,
    int? episodeNumber,
    String? serverUrl,
    int? connectionTestId,
    Map<String, dynamic>? player,
  }) async {
    final response = await _request(
      (options) => _dio.post<dynamic>(
        'reports',
        options: options,
        data: {
          'type': type,
          'title': title,
          'comment': ?comment,
          'symptom': ?symptom,
          'emby_item_id': ?embyItemId,
          'emby_item_type': ?embyItemType,
          'season_number': ?seasonNumber,
          'episode_number': ?episodeNumber,
          'server_url': ?serverUrl,
          'app_version': fluxerVersion,
          'connection_test_id': ?connectionTestId,
          'player': ?player,
        },
      ),
      rethrowErrors: true,
    );
    return _id(response);
  }

  /// Manda el registro de diagnóstico: adjunto a [reportId] (un reporte que
  /// se acaba de mandar) o como solicitud nueva. Número de la solicitud, o
  /// null si la app ya no está vinculada.
  Future<int?> diagnostics(String log, {String? comment, int? reportId}) async {
    final response = await _request(
      (options) => _dio.post<dynamic>(
        'diagnostics',
        options: options.copyWith(sendTimeout: const Duration(seconds: 60)),
        data: {'log': log, 'comment': ?comment, 'report_id': ?reportId},
      ),
      rethrowErrors: true,
    );
    return _id(response);
  }

  /// Eventos de la app (actualizaciones, errores) para el Hub. True si los
  /// ha recibido.
  Future<bool> events(Map<String, dynamic> body) async {
    try {
      final response = await _request(
        (options) => _dio.post<dynamic>('events', options: options, data: body),
        rethrowErrors: true,
      );
      return response != null;
    } on DioException catch (e) {
      // Rechazados por el Hub (422…): no se reintentan.
      final code = e.response?.statusCode;
      return code != null && code >= 400 && code < 500 && code != 429;
    }
  }

  /// Lo que ha tardado en abrirse la app (FluxerStartupTimes). False si no ha
  /// llegado y vale la pena repetirlo.
  Future<bool> startup(Map<String, dynamic> body, {required String owner}) async {
    try {
      await _request(
        (options) => _dio.post<dynamic>('startups', options: options, data: body),
        owner: owner,
        rethrowErrors: true,
      );
      return true;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      return code != null && code >= 400 && code < 500 && code != 429;
    }
  }

  /// Cómo ha ido una reproducción (FluxerPlaybackLog). False si no ha llegado
  /// y vale la pena repetirlo.
  Future<bool> playback(Map<String, dynamic> body, {required String owner}) async {
    try {
      await _request(
        (options) => _dio.post<dynamic>('playbacks', options: options, data: body),
        owner: owner,
        rethrowErrors: true,
      );
      return true;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      // 404: el Hub aún no lo recibe.
      return code != null && code >= 400 && code < 500 && code != 429 && code != 404;
    }
  }

  /// El resultado del test de rendimiento, para la ficha del cliente.
  Future<void> performance(Map<String, dynamic> body, {required String owner}) => _request(
        (options) => _dio.post<dynamic>('performance-tests', options: options, data: body),
        owner: owner,
      );

  /// Control remoto desde el Hub (fluxer_remote.dart): [path] es `hello`,
  /// `state` o `logs`. True si el Hub lo ha recibido.
  Future<bool> remote(String path, Map<String, dynamic> body) async {
    try {
      final response = await _request(
        (options) => _dio.post<dynamic>(
          'remote/$path',
          options: options.copyWith(sendTimeout: const Duration(seconds: 30)),
          data: body,
        ),
      );
      return response != null;
    } catch (_) {
      return false;
    }
  }

  /// Una imagen del directo (JPEG en el cuerpo).
  Future<bool> remoteBytes(String path, Uint8List bytes, String deviceId) async {
    try {
      final response = await _request(
        (options) => _dio.post<dynamic>(
          'remote/$path',
          queryParameters: {'device_id': deviceId},
          options: options.copyWith(contentType: 'image/jpeg', sendTimeout: const Duration(seconds: 10)),
          data: bytes,
        ),
      );
      return response != null;
    } catch (_) {
      return false;
    }
  }

  /// Como [remote], pero con la respuesta del Hub (null si falla).
  Future<Map<String, dynamic>?> remoteJson(String path, Map<String, dynamic> body) async {
    try {
      final response = await _request(
        (options) => _dio.post<dynamic>(
          'remote/$path',
          options: options.copyWith(sendTimeout: const Duration(seconds: 30)),
          data: body,
        ),
      );
      final data = response?.data;
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      return null;
    }
  }

  static int? _id(Response<dynamic>? response) {
    if (response == null) return null;
    final data = response.data;
    final id = data is Map ? data['id'] : null;
    return id is int ? id : (id is num ? id.toInt() : 0);
  }

  /// Sesión de Emby nueva, sin contraseña, para la cuenta con la que se
  /// vinculó la app. Null si la app no está vinculada (o ya no lo está) o
  /// el Hub no puede dársela (cuenta inactiva, sin conexión…).
  Future<Map<String, dynamic>?> session({String? serverId, String? userId}) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('session', options: options),
        rethrowErrors: true,
        owner: serverId == null || userId == null ? null : '$serverId:$userId',
      );
      return response?.data;
    } catch (_) {
      return null;
    }
  }

  /// Sesiones en los servidores acompañantes de la cuenta (mismo usuario):
  /// `[{server_url, server_name, server_type, user_id, user_name,
  /// access_token}]`; un servidor que falló trae `error`. Null si la app no
  /// está vinculada o no hay conexión.
  Future<List<Map<String, dynamic>>?> companionSessions() async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('companion-sessions', options: options),
        rethrowErrors: true,
      );
      final sessions = response?.data?['sessions'];
      return sessions is List ? sessions.whereType<Map>().map((s) => s.cast<String, dynamic>()).toList() : null;
    } catch (_) {
      return null;
    }
  }

  /// Enlace al portal con la sesión ya iniciada (un solo uso, 10 min).
  /// [to]: plans, account o support. Null si no está vinculada o sin conexión.
  /// [owner] ('serverId:userId'): el de ese usuario en vez del activo.
  Future<String?> portalLink(String to, {String? owner}) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('portal-link', options: options, data: {'to': to}),
        rethrowErrors: true,
        owner: owner,
      );
      return response?.data?['url'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Dirección de «Tu año en Fluxer», o null si no se ha podido preparar.
  Future<String?> yearInFluxer() async {
    try {
      final response = await _request(
        (options) => _dio.get<Map<String, dynamic>>(
          'wrapped',
          // La primera vez el Hub tarda en juntarlo.
          options: options.copyWith(receiveTimeout: const Duration(seconds: 60)),
        ),
      );
      return response?.data?['share_url'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Cambia la foto de perfil de Fluxer (la del portal); el Hub la pone en
  /// todas sus cuentas de Emby antes de contestar. False si esa cuenta no
  /// tiene la app vinculada; [FluxerHubMessage] si el Hub no la acepta.
  Future<bool> uploadAvatar(Uint8List bytes, String contentType, {required String serverId, required String userId}) async {
    final extension = contentType == 'image/png' ? 'png' : 'jpg';
    try {
      final response = await _request(
        (options) => _dio.post<dynamic>(
          'avatar',
          options: options.copyWith(sendTimeout: const Duration(seconds: 60), receiveTimeout: const Duration(seconds: 60)),
          data: FormData.fromMap({
            'avatar': MultipartFile.fromBytes(bytes, filename: 'avatar.$extension', contentType: DioMediaType.parse(contentType)),
          }),
        ),
        rethrowErrors: true,
        owner: '$serverId:$userId',
      );
      return response != null;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Quita la foto de perfil de Fluxer (en Emby queda la de Telegram, si tiene).
  Future<bool> removeAvatar({required String serverId, required String userId}) async {
    try {
      final response = await _request(
        (options) => _dio.delete<dynamic>('avatar', options: options.copyWith(receiveTimeout: const Duration(seconds: 60))),
        rethrowErrors: true,
        owner: '$serverId:$userId',
      );
      return response != null;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Logros y avatares, con lo que tiene y lo que lleva puesto. Null sin
  /// vincular o sin conexión.
  Future<Map<String, dynamic>?> rewards() async =>
      (await _request((options) => _dio.get<Map<String, dynamic>>('rewards', options: options)))?.data;

  /// Ponerse o quitarse un avatar, un título o trofeos. [FluxerHubMessage] si
  /// el Hub no lo acepta.
  Future<Map<String, dynamic>?> equipReward(Map<String, dynamic> body) async {
    try {
      final response = await _request(
        (options) => _dio.put<Map<String, dynamic>>('rewards/equipped', data: body, options: options),
        rethrowErrors: true,
      );
      return response?.data;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Acaba de ver o marcar algo: el Hub lo mira ya.
  Future<bool> rewardsRefresh() async =>
      await _request((options) => _dio.post<dynamic>('rewards/refresh', options: options)) != null;

  /// Lo que acaba de buscar (fluxer_search_rewards.dart): cuántos avatares o
  /// logros ha ganado con ello; 0 también sin conexión.
  Future<int> rewardsSearch(String query) async {
    final response = await _request((options) => _dio.post<Map<String, dynamic>>('rewards/search', data: {'q': query}, options: options));
    final won = response?.data?['won'];
    return won is List ? won.length : 0;
  }

  /// Ya ha visto lo nuevo.
  Future<bool> rewardsSeen() async =>
      await _request((options) => _dio.post<dynamic>('rewards/seen', options: options)) != null;

  /// «Ver en grupo»: los avatares de quien está en [groupId], por nombre, de
  /// entre [names]. Null sin vincular o sin conexión.
  Future<Map<String, String?>?> groupAvatars(String groupId, List<String> names) async {
    final response = await _request(
      (options) => _dio.post<Map<String, dynamic>>('group-avatars', data: {'group_id': groupId, 'names': names}, options: options),
    );
    final list = response?.data?['avatars'];
    return list is List ? {for (final a in list.whereType<Map>()) '${a['name']}': a['avatar_url'] as String?} : null;
  }

  /// Fluxer Quiz (fluxer_quiz.dart). [FluxerHubMessage] si no se puede, sin
  /// texto cuando no hay conexión.
  /// Lo que sabe enseñar la app en las preguntas del reto, aparte de texto,
  /// cuatro respuestas e imagen: el Hub no deja jugar el reto de un día que
  /// lleve algo que no esté aquí.
  static const quizFeatures = ['answers2', 'answers3', 'reveal', 'detail', 'photos', 'answer_images', 'audio'];

  Future<Map<String, dynamic>> quiz(String method, String path, Map<String, dynamic>? data) async {
    try {
      final response = await _request(
        (options) => _dio.request<Map<String, dynamic>>(
          'quiz$path',
          data: data,
          options: options.copyWith(method: method, headers: {...?options.headers, 'X-Fluxer-Quiz': quizFeatures.join(',')}),
        ),
        rethrowErrors: true,
      );
      return response?.data ?? (throw const FluxerHubMessage(null));
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// «Ver en grupo» (fluxer_group.dart). Los errores, tal cual: la sala mira
  /// su estado HTTP y su motivo.
  Future<Map<String, dynamic>> group(String method, String path, [Map<String, dynamic>? data]) async {
    final response = await _request(
      (options) => _dio.request<Map<String, dynamic>>('group$path', data: data, options: options.copyWith(method: method)),
      rethrowErrors: true,
    );
    return response?.data ?? (throw const FluxerHubMessage(null));
  }

  /// «Tendencias de hoy», en orden: `items` (cada título con sus copias, la
  /// del servidor de la app primero) e `ids` (solo los de ese servidor).
  Future<Map<String, dynamic>> trending() async {
    final response = await _request((options) => _dio.get<Map<String, dynamic>>('trending', options: options));
    return response?.data ?? const {};
  }

  /// Saga de una película (por su id de TMDb), con el estado de cada parte
  /// para este cliente; `saga` null si no es de ninguna. Null sin vincular.
  Future<Map<String, dynamic>?> sagaForMovie(String tmdbId) async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('sagas/movie', queryParameters: {'tmdb_id': tmdbId, 'series': 1}, options: options),
    );
    return response?.data;
  }

  /// Una saga por su id, como las de [sagaForMovie] (`saga` y `requests_left_today`).
  Future<Map<String, dynamic>?> saga(int id) async {
    final response = await _request((options) => _dio.get<Map<String, dynamic>>('sagas/$id', options: options));
    return response?.data;
  }

  /// Los documentos (PDF) de una película (`movie`) o serie (`series`), con
  /// su enlace firmado: `{documents: [...]}`, null sin conexión o sin vincular.
  Future<Map<String, dynamic>?> documents(String type, String tmdbId) async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('documents', queryParameters: {'type': type, 'tmdb_id': tmdbId}, options: options),
    );
    return response?.data;
  }

  /// Lo que tiene algún PDF, para el filtro «Con PDF»:
  /// `{movie: [tmdb_id…], series: [tmdb_id…]}`, null sin conexión o sin vincular.
  Future<Map<String, dynamic>?> documentTitles() async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('documents/titles', options: options),
    );
    return response?.data;
  }

  /// Ajustes de este perfil en este tipo de aparato (mobile, desktop, tv):
  /// `{}` si aún no hay nada guardado, null sin conexión o sin vincular.
  Future<Map<String, dynamic>?> playerSettings(String profile) async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('player-settings', queryParameters: {'profile': profile}, options: options),
    );
    final data = response?.data;
    if (data == null) return null;
    final settings = data['settings'];
    return settings is Map ? settings.cast<String, dynamic>() : <String, dynamic>{};
  }

  /// El inicio y los valores por defecto del Hub para este tipo de aparato
  /// (mobile, desktop, tv). Null sin conexión o sin vincular.
  /// Las filas que entiende esta app: 2, también las del inicio nuevo.
  static const homeVersion = 2;

  Future<Map<String, dynamic>?> playerHome(String profile) async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('player-home', queryParameters: {'profile': profile, 'home': homeVersion}, options: options),
    );
    return response?.data;
  }

  /// Los temas Fluxer y el que toca el día [day]. Null sin conexión.
  Future<Map<String, dynamic>?> fluxerThemes({required int format, required String day, required String theme, bool beta = false}) async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>(
        'fluxer-themes',
        queryParameters: {'format': format, 'day': day, if (theme.isNotEmpty) 'theme': theme, if (beta) 'beta': 1},
        options: options,
      ),
    );
    return response?.data;
  }

  /// Lo que cambia la cuenta en los temas, por pasos. Devuelve cómo queda;
  /// null si no ha llegado.
  Future<Map<String, dynamic>?> fluxerThemesMine(List<Map<String, dynamic>> ops) async {
    final response = await _request((options) => _dio.post<Map<String, dynamic>>('fluxer-themes/mine', data: {'ops': ops}, options: options));
    final mine = response?.data?['mine'];
    return mine is Map ? mine.cast<String, dynamic>() : null;
  }

  /// La fecha de nacimiento (AAAA-MM-DD), o null para quitarla.
  Future<bool> saveBirthday(String? birthday) async {
    final response = await _request((options) => _dio.put<dynamic>('birthday', data: {'birthday': birthday}, options: options));
    return response != null;
  }

  /// Guarda el inicio entero (filas en orden con su estilo) y devuelve el
  /// inicio que queda. Null sin conexión.
  Future<Map<String, dynamic>?> savePlayerHome(
    String profile,
    List<Map<String, dynamic>> rows,
    Map<String, dynamic> allStyle, {
    int home = homeVersion,
  }) async {
    final response = await _request(
      (options) => _dio.put<Map<String, dynamic>>(
        'player-home',
        data: {'profile': profile, 'home': home, 'rows': rows, 'all_style': allStyle},
        options: options,
      ),
    );
    return response?.data;
  }

  /// Vuelve una fila (o, sin [row], el inicio entero) a lo de por defecto.
  Future<Map<String, dynamic>?> restorePlayerHome(String profile, {String? row}) async {
    final response = await _request(
      (options) => _dio.post<Map<String, dynamic>>(
        'player-home/restore',
        data: {'profile': profile, 'home': homeVersion, 'row': ?row},
        options: options,
      ),
    );
    return response?.data;
  }

  /// Los títulos de una lista que puede abrir: [{tmdb_id, items: [{server_url, item_id}]}].
  Future<List<Map<String, dynamic>>> playerList(String key) async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('player-home/lists/${Uri.encodeComponent(key)}', options: options),
    );
    final list = response?.data?['items'];
    return list is List ? list.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : const [];
  }

  /// Los vídeos del salvapantallas, por categorías. Null si no se han podido leer.
  Future<List<Map<String, dynamic>>?> screensaverVideos() => _topicList('screensaver-videos', 'categories');

  /// Los grupos y subgrupos de «Temáticas». Null si no se han podido leer.
  Future<List<Map<String, dynamic>>?> topics() => _topicList('topics', 'topics');

  /// Los títulos de un subgrupo de «Temáticas», como los de una lista.
  Future<List<Map<String, dynamic>>?> topicTitles(String path) => _topicList('topics/$path', 'items');

  /// Los universos en los que puede abrir algo. Null si no se han podido leer.
  Future<List<Map<String, dynamic>>?> universes() => _topicList('universes?side_by_side=1', 'universes');

  /// Un universo con sus `items`, como los de una lista, y sus `sagas`. Null si no se ha podido leer.
  Future<Map<String, dynamic>?> universe(int id) async {
    final response = await _request((options) => _dio.get<Map<String, dynamic>>('universes/$id', options: options));
    final universe = response?.data?['universe'];
    return universe is Map ? universe.cast<String, dynamic>() : null;
  }

  Future<List<Map<String, dynamic>>?> _topicList(String path, String key) async {
    final response = await _request((options) => _dio.get<Map<String, dynamic>>(path, options: options));
    final list = response?.data?[key];
    return list is List ? list.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : null;
  }

  /// Guarda los ajustes de este perfil en este tipo de aparato.
  Future<bool> savePlayerSettings(String profile, Map<String, dynamic> settings) async {
    final response = await _request(
      (options) => _dio.put<dynamic>('player-settings', data: {'profile': profile, 'settings': settings}, options: options),
    );
    return response != null;
  }

  /// Temas personalizados del perfil. Null sin conexión o sin vincular.
  Future<List<Map<String, dynamic>>?> playerThemes() async {
    final response = await _request((options) => _dio.get<Map<String, dynamic>>('player-themes', options: options));
    return _themes(response?.data);
  }

  /// Guarda un tema con nombre (con el mismo nombre, lo sustituye). Lanza
  /// [FluxerHubMessage] con el texto si no se puede (ya hay 5…).
  Future<List<Map<String, dynamic>>?> savePlayerTheme(Map<String, dynamic> theme) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('player-themes', data: theme, options: options),
        rethrowErrors: true,
      );
      return _themes(response?.data);
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  Future<List<Map<String, dynamic>>?> deletePlayerTheme(int id) async {
    final response = await _request((options) => _dio.delete<Map<String, dynamic>>('player-themes/$id', options: options));
    return _themes(response?.data);
  }

  static List<Map<String, dynamic>>? _themes(Map<String, dynamic>? data) {
    final list = data?['themes'];
    return list is List ? list.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : null;
  }

  /// Fila «Sagas» del inicio: las sagas de las que ve 2 películas o más.
  Future<List<Map<String, dynamic>>> sagasHome() async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('sagas', queryParameters: {'all': 1}, options: options),
    );
    final list = response?.data?['sagas'];
    return list is List ? list.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : const [];
  }

  /// Pide una película o serie que falta de una saga. Devuelve las peticiones que le
  /// quedan hoy. Lanza [FluxerHubMessage] con el texto si no se puede.
  Future<int?> requestSagaPart(int tmdbId, {bool series = false}) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('sagas/request', options: options, data: {'tmdb_id': tmdbId, if (series) 'media_type': 'series'}),
        rethrowErrors: true,
      );
      return (response?.data?['requests_left_today'] as num?)?.toInt();
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Test de velocidad: lo que puede elegir (lo visto en 7 días o el vídeo
  /// de prueba) y si puede empezar ahora. Null si no está vinculada.
  Future<Map<String, dynamic>?> speedTestOptions() async {
    final response = await _request(
      (options) => _dio.get<Map<String, dynamic>>('connection-test', options: options),
      rethrowErrors: true,
    );
    return response?.data;
  }

  /// Empieza una prueba: el enlace firmado al tramo del vídeo y el del ping.
  /// Lanza [FluxerHubMessage] con el texto para el cliente si no se puede.
  /// [reported]: al reportar un corte, con ese título y sin la espera entre
  /// pruebas.
  Future<Map<String, dynamic>?> speedTestStart(int? eventId, {FluxerSpeedReported? reported}) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('connection-test', options: options, data: {
          'event_id': eventId,
          if (reported != null) ...{
            'for_report': true,
            'item_id': reported.itemId,
            'server_url': ?reported.serverUrl,
          },
        }),
        rethrowErrors: true,
      );
      return response?.data;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Manda lo medido; el Hub calcula las medias y el veredicto.
  Future<Map<String, dynamic>?> speedTestResult(int id, Map<String, dynamic> data) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('connection-test/$id/result', options: options, data: data),
        rethrowErrors: true,
      );
      return response?.data;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Recargar saldo: métodos (los de la web), atajos de importe, saldo y
  /// el Telegram de soporte. Null si no está vinculada.
  /// [owner] ('serverId:userId') en todas las de recarga: la de ese usuario.
  Future<Map<String, dynamic>?> rechargeOptions({String? owner}) async {
    final response = await _request(
      // rich=1: los comentarios llegan con **negrita** (las versiones antiguas, sin asteriscos).
      (options) => _dio.get<Map<String, dynamic>>('recharge', queryParameters: {'rich': 1}, options: options),
      rethrowErrors: true,
      owner: owner,
    );
    return response?.data;
  }

  /// El código de 4 cifras para el concepto del pago (reservado para él).
  Future<String?> rechargeCode(String method, {String? owner}) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>('recharge/code', options: options, data: {'payment_method': method}),
        rethrowErrors: true,
        owner: owner,
      );
      return response?.data?['code'] as String?;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Anota la solicitud de recarga; devuelve {id, status, amount, balance}.
  Future<Map<String, dynamic>?> rechargeRequest(String method, double? amount, String concept, {String? owner}) async {
    try {
      final response = await _request(
        (options) => _dio.post<Map<String, dynamic>>(
          'recharge',
          options: options,
          data: {'payment_method': method, 'amount': amount, 'concept': concept},
        ),
        rethrowErrors: true,
        owner: owner,
      );
      return response?.data;
    } on DioException catch (e) {
      throw FluxerHubMessage(_message(e));
    }
  }

  /// Estado de una solicitud: pending, completed o rejected (y el saldo).
  Future<Map<String, dynamic>?> rechargeStatus(int id, {String? owner}) async {
    final response = await _request((options) => _dio.get<Map<String, dynamic>>('recharge/$id', options: options), owner: owner);
    return response?.data;
  }

  static String? _message(DioException e) {
    final data = e.response?.data;
    return data is Map && data['message'] is String ? data['message'] as String : null;
  }

  Future<void> logout() async {
    final owner = _activeOwner;
    await _request((options) => _dio.post<dynamic>('logout', options: options));
    await clearToken();
    await _forgetCompanions(owner);
  }

  /// Fuera del aparato los servidores acompañantes de ese usuario.
  static Future<void> _forgetCompanions(String? owner) async {
    final parts = owner?.split(':');
    if (parts == null || parts.length != 2) return;
    await FluxerCompanions.removeFor(parts[0], parts[1]);
  }

  /// Desvincula ese usuario (no el activo).
  Future<void> logoutUser({required String serverId, required String userId}) async {
    final owner = '$serverId:$userId';
    await _request((options) => _dio.post<dynamic>('logout', options: options), owner: owner);
    await _clearTokenOf(owner);
    await _forgetCompanions(owner);
  }

  Future<Response<T>?> _request<T>(
    Future<Response<T>> Function(Options options) send, {
    bool rethrowErrors = false,
    String? owner,
  }) async {
    owner ??= _activeOwner;
    final current = await _tokenOf(owner);
    if (current == null) return null;
    try {
      // Con las cabeceras de la instalación, el Hub la une a esta cuenta.
      return await send(Options(headers: {'X-App-Token': current, ...FluxerInstall.instance.headers}));
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await _clearTokenOf(owner);
        return null;
      }
      if (rethrowErrors) rethrow;
      return null;
    }
  }
}

/// El título del que se reporta un corte, para el test de velocidad.
class FluxerSpeedReported {
  const FluxerSpeedReported({required this.itemId, this.serverUrl});

  final String itemId;
  final String? serverUrl;
}

/// Un error del Hub con el texto para el cliente (o null: sin conexión…).
class FluxerHubMessage implements Exception {
  const FluxerHubMessage(this.message);

  final String? message;
}
