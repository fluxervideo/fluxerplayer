// FluxerPlayer: conexión directa con el Hub. La app abre un WebSocket con el
// Hub y se suscribe a su canal; el Hub le manda por ahí las órdenes con el
// mismo formato que usa el servidor en su socket, así que se atienden igual,
// lea la app de un servidor o de otro. Si no hay conexión, el Hub usa el
// servidor.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../auth/repositories/server_repository.dart';
import '../../auth/repositories/session_repository.dart';
import '../../data/services/socket_handler.dart';
import '../../data/services/websocket_message_parser.dart';
import '../fluxer_config.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_install.dart';
import 'fluxer_remote.dart';

class FluxerDirect with WidgetsBindingObserver {
  FluxerDirect._();

  static final FluxerDirect instance = FluxerDirect._();

  /// Lo que el Hub puede mandar por aquí; nada más.
  static const _allowed = {'Play', 'Playstate', 'GeneralCommand'};

  static const _ping = Duration(seconds: 25);

  String? _key;
  String? _path;
  String? _deviceId;
  String? _owner;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _observing = false;
  String? _subscribed;
  String? _socketId;

  // La sala de «Ver en grupo» en la que se está.
  String? _room;
  String? _roomHeard;
  void Function(Map<String, dynamic> body)? _onRoom;
  void Function()? _onRoomReady;

  /// Abre (o vuelve a abrir, si ha cambiado la cuenta) la conexión.
  void start({required Map<String, dynamic> config, required String deviceId, required String? owner}) {
    final key = config['key']?.toString();
    if (key == null || key.isEmpty) return;
    final same = key == _key && deviceId == _deviceId && owner == _owner && _channel != null;
    _key = key;
    _path = config['path']?.toString() ?? '/app/';
    _deviceId = deviceId;
    _owner = owner;
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
    }
    if (same) return;
    _attempt = 0;
    _connect();
  }

  /// Con la conexión abierta y escuchando.
  bool get isConnected => _subscribed != null;

  /// Conectada sin sesión, por el canal de la instalación (fluxer_install.dart).
  bool get isAnonymous => _key != null && _owner == null;

  static String _roomChannel(String id) => 'private-fluxer-room.$id';

  /// Escucha esa sala. [onReady], cada vez que se empieza a oír (también al
  /// volver la conexión): lo de entre medias hay que pedirlo.
  void listenRoom(String id, {required void Function(Map<String, dynamic> body) onMessage, required void Function() onReady}) {
    if (_room case final other? when other != id) leaveRoom(other);
    _room = id;
    _onRoom = onMessage;
    _onRoomReady = onReady;
    unawaited(_subscribeRoom());
  }

  void leaveRoom(String id) {
    if (_room != id) return;
    if (_roomHeard != null) _sendFrame('pusher:unsubscribe', {'channel': _roomChannel(id)});
    _room = null;
    _roomHeard = null;
    _onRoom = null;
    _onRoomReady = null;
  }

  /// ¿Llega por aquí lo que pasa en esa sala?
  bool hearsRoom(String id) => _roomHeard == id && _channel != null;

  Future<void> _subscribeRoom() async {
    final id = _room;
    final socketId = _socketId;
    if (id == null || socketId == null) return;
    try {
      final res = await FluxerHubClient.instance.group('POST', '/rooms/$id/channel', {'socket_id': socketId});
      if (id != _room || socketId != _socketId) return;
      _sendFrame('pusher:subscribe', {'channel': res['channel'], 'auth': res['auth']});
    } catch (_) {
      // Sin firma, la sala pregunta cada pocos segundos.
    }
  }

  void stop() {
    _key = null;
    _close();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver a la app, si se había caído, enseguida.
    if (state == AppLifecycleState.resumed && _key != null && _channel == null) {
      _attempt = 0;
      _connect();
    }
  }

  void _connect() {
    _close();
    final key = _key;
    if (key == null) return;
    final base = Uri.parse(fluxerHubUrl);
    final uri = base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${_path ?? '/app/'}$key',
      queryParameters: {'protocol': '7', 'client': 'fluxerplayer', 'version': '1.0'},
    );
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      // El fallo al conectar llega también por el stream (ahí se reintenta).
      // Sin atender este, saldría como un error de la app.
      channel.ready.ignore();
      _sub = channel.stream.listen(_onFrame, onDone: _retry, onError: (_) => _retry(), cancelOnError: true);
    } catch (_) {
      _retry();
    }
  }

  void _close() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
    _subscribed = null;
    _socketId = null;
    _roomHeard = null;
  }

  void _retry() {
    _pingTimer?.cancel();
    _sub?.cancel();
    _sub = null;
    _channel = null;
    _subscribed = null;
    _socketId = null;
    _roomHeard = null;
    if (_key == null) return;
    _retryTimer?.cancel();
    final seconds = min(60, 2 << min(_attempt, 5));
    _attempt++;
    _retryTimer = Timer(Duration(seconds: seconds), _connect);
  }

  void _sendFrame(String event, Object? data) {
    try {
      _channel?.sink.add(jsonEncode({'event': event, 'data': data}));
    } catch (_) {}
  }

  Future<void> _onFrame(dynamic raw) async {
    Map<String, dynamic> frame;
    try {
      frame = Map<String, dynamic>.from(jsonDecode(raw.toString()) as Map);
    } catch (_) {
      return;
    }
    final event = frame['event'];
    final data = frame['data'];
    switch (event) {
      case 'pusher:connection_established':
        final info = data is String ? jsonDecode(data) : data;
        final socketId = info is Map ? info['socket_id']?.toString() : null;
        if (socketId != null) {
          _socketId = socketId;
          await _subscribe(socketId);
          await _subscribeRoom();
        }
      case 'pusher:ping':
        _sendFrame('pusher:pong', const {});
      case 'pusher_internal:subscription_succeeded' when _room != null && frame['channel'] == _roomChannel(_room!):
        _roomHeard = _room;
        _onRoomReady?.call();
      case 'pusher_internal:subscription_succeeded':
        _attempt = 0;
        _pingTimer?.cancel();
        _pingTimer = Timer.periodic(_ping, (_) => _sendFrame('pusher:ping', const {}));
      case 'pusher:error':
        // Firma rechazada u otro fallo: se vuelve a intentar más tarde.
        _channel?.sink.close();
      case 'command':
        final body = data is String ? jsonDecode(data) : data;
        if (_room != null && frame['channel'] == _roomChannel(_room!)) {
          if (body is Map) _onRoom?.call(Map<String, dynamic>.from(body));
          return;
        }
        if (frame['channel'] != _subscribed) return;
        if (body is Map) await _command(Map<String, dynamic>.from(body));
    }
  }

  Future<void> _subscribe(String socketId) async {
    final deviceId = _deviceId;
    if (deviceId == null) return;
    // Sin sesión, el canal de la instalación; con ella, el de la cuenta y el aparato.
    final res = _owner == null
        ? await FluxerInstall.instance.postJson('channel', {'socket_id': socketId})
        : await FluxerHubClient.instance.remoteJson('channel', {'device_id': deviceId, 'socket_id': socketId});
    final channel = res?['channel']?.toString();
    final auth = res?['auth']?.toString();
    if (channel == null || auth == null) {
      _channel?.sink.close();
      return;
    }
    _subscribed = channel;
    _sendFrame('pusher:subscribe', {'channel': channel, 'auth': auth});
  }

  Future<void> _command(Map<String, dynamic> json) async {
    if (!_allowed.contains(json['MessageType'])) return;
    if (_owner == null) {
      // Sin sesión no hay socket del servidor: solo las órdenes de Fluxer.
      final data = json['Data'];
      final args = data is Map ? data['Arguments'] : null;
      final raw = args is Map ? args[FluxerRemote.argument] : null;
      if (json['MessageType'] == 'GeneralCommand' && data is Map && data['Name'] == 'SendString' && raw is String) {
        await FluxerRemote.instance.handle(raw);
      }
      return;
    }
    final message = WebSocketMessageParser.parseJson(json);
    if (message == null) return;
    final getIt = GetIt.instance;
    if (message is PlayMessage) {
      // El título puede ser de otro servidor de la app: el Hub dice cuál.
      final data = json['Data'];
      final url = data is Map ? data['FluxerServerUrl']?.toString() : null;
      if (getIt.isRegistered<SessionRepository>()) {
        await getIt<SessionRepository>().handleHubPlay(message, serverId: _serverIdFor(url));
      }
      return;
    }
    if (getIt.isRegistered<SocketHandler>()) getIt<SocketHandler>().inject(message);
  }

  String? _serverIdFor(String? url) {
    if (url == null || !GetIt.instance.isRegistered<ServerRepository>()) return null;
    final host = Uri.tryParse(url)?.host.toLowerCase();
    if (host == null || host.isEmpty) return null;
    for (final server in GetIt.instance<ServerRepository>().servers) {
      if (Uri.tryParse(server.address)?.host.toLowerCase() == host) return server.id;
    }
    return null;
  }
}
