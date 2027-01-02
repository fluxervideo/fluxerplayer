// FluxerPlayer: las salas de «Ver en grupo» del Hub, para el mismo motor que
// ya mueve el reproductor con las de otros (SiloWatchPartyManager). Lo que
// pasa en la sala llega por la conexión directa con el Hub
// (fluxer_direct.dart); lo que hace esta app va en peticiones cortas.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';
import 'package:server_silo/server_silo.dart';

import '../../watch_party/watch_party_backend.dart';
import '../remote/fluxer_direct.dart';
import 'fluxer_group.dart';

class FluxerGroupBackend implements WatchPartyBackend {
  /// Lo de la sala que [SiloRoom] no lleva.
  GroupRoomInfo? info;

  final _known = <String, GroupContent>{};

  /// Un título que se va a elegir: el motor solo pasa su id.
  void remember(GroupContent content) => _known[content.itemId] = content;

  /// Como las de Moonbase: con reacciones, estados y paso de anfitrión.
  @override
  bool get isMoonbase => true;

  Future<GroupJson> _call(String method, String path, [GroupJson? data]) => FluxerGroup.send(method, path, data);

  SiloRoom _room(GroupJson data) {
    final json = asJsonMap(data['room']);
    if (json == null) throw const FormatException('Falta la sala');
    return read(json);
  }

  SiloRoom read(GroupJson json) {
    info = GroupRoomInfo(json);
    return SiloRoom.fromJson(json);
  }

  SiloRoomAccess _access(GroupJson data) => SiloRoomAccess(_room(data), '${data['token'] ?? ''}');

  Future<SiloRoomAccess> createRoom({required String name, required bool public, required bool othersPause, GroupContent? content}) async =>
      _access(await _call('POST', '/rooms', {
        'name': name,
        'public': public,
        'policy': othersPause ? 'guests_can_pause' : 'host_only',
        'content': ?content?.toJson(),
      }));

  @override
  Future<SiloRoomAccess> create(String roomId, {String? pin}) => createRoom(name: '', public: false, othersPause: false);

  @override
  Future<SiloRoomAccess> join(String input, {String? roomId, String? pin}) async =>
      _access(await _call('POST', '/join', roomId != null ? {'room_id': roomId} : {'code': input}));

  /// Lo que hay que decirle al Hub de ese título. El siguiente episodio lo
  /// elige el motor: se lee del mismo servidor.
  Future<GroupContent> _content(String id) async {
    if (_known[id] case final known?) return known;
    final now = info?.content;
    if (now != null && now.itemId == id) return now;
    if (now != null) {
      final item = await FluxerGroup.item(GroupContent(serverUrl: now.serverUrl, itemId: id, title: ''));
      final content = item == null ? null : GroupContent.ofItem(item);
      if (content != null) return content;
    }
    throw const GroupError('no_access');
  }

  @override
  Future<SiloRoom> stage(String roomId, String token, String contentId) async =>
      _room(await _call('POST', '/rooms/$roomId/stage', {'content': (await _content(contentId)).toJson()}));

  @override
  Future<SiloRoom> start(String roomId, String token, {int atSeconds = 0}) async =>
      _room(await _call('POST', '/rooms/$roomId/start', {'position_seconds': atSeconds}));

  @override
  Future<SiloRoom> playNow(String roomId, String token, String contentId) async =>
      _room(await _call('POST', '/rooms/$roomId/start', {'content': (await _content(contentId)).toJson()}));

  @override
  Future<SiloRoom> stop(String roomId, String token) async => _room(await _call('POST', '/rooms/$roomId/stop'));

  @override
  Future<SiloRoom> setPolicy(String roomId, String token, String policy) async =>
      _room(await _call('POST', '/rooms/$roomId/policy', {'policy': policy == 'guest_play_pause' ? 'guests_can_pause' : policy}));

  Future<SiloRoom> promote(String roomId, String memberId) async => _room(await _call('POST', '/rooms/$roomId/promote', {'member_id': memberId}));

  Future<void> remove(String roomId, String memberId) => _call('POST', '/rooms/$roomId/remove', {'member_id': memberId});

  @override
  Future<void> close(String roomId, String token) => _call('POST', '/rooms/$roomId/close');

  @override
  Future<void> leave(String roomId, String token) => _call('POST', '/rooms/$roomId/leave');

  @override
  Uri? inviteUri(SiloRoom room) => Uri.tryParse(room.inviteUrl ?? '');

  @override
  Future<WatchPartyChannel> connect(String roomId, String token) async {
    final channel = FluxerGroupChannel(this, roomId);
    await channel.open();
    return channel;
  }

  // Sin votaciones.
  @override
  Future<SiloRoom> setVoting(String roomId, String token, bool voting) => throw UnsupportedError('Sin votaciones');
  @override
  Future<List<SiloRoomSuggestion>> suggestions(String roomId, String token) async => const [];
  @override
  Future<void> suggest(String roomId, String token, {required String suggestionId, required String contentId, required String title, String? subtitle}) async {}
  @override
  Future<void> vote(String roomId, String token, String suggestionId, bool voted) async {}
  @override
  Future<void> removeSuggestion(String roomId, String token, String suggestionId) async {}
  @override
  Future<SiloRoomResumePoint?> resumePoint(String roomId, String token, String contentId) async => null;
}

/// Los mensajes de una sala. Los del Hub son iguales para todos y van
/// numerados: lo de cada uno (si manda, su reproductor) se completa aquí, y si
/// falta alguno se pide la sala entera.
class FluxerGroupChannel implements WatchPartyChannel {
  FluxerGroupChannel(this._backend, this._roomId);

  final FluxerGroupBackend _backend;
  final String _roomId;
  final _controller = StreamController<Map<String, dynamic>>();
  final _outbox = <Map<String, Object?>>[];
  Timer? _poll;
  Timer? _gap;
  bool _flushing = false;
  bool _syncing = false;
  bool _closed = false;
  int _failures = 0;

  /// El último mensaje del Hub y el de la última orden que se ha dado.
  int _seq = 0;
  int _commandSeq = -1;
  String? _command;
  String? _self;
  String? _attached;

  /// Viéndolo a la vez que los demás, según el Hub.
  bool _inSync = false;
  List<Object?>? _lastReport;
  DateTime _reportedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Sin conexión directa, cada cuánto se pregunta.
  static const pollEvery = Duration(seconds: 3);
  static const _reportEvery = Duration(seconds: 10);
  static const _readyEvery = Duration(seconds: 1);

  @override
  Stream<Map<String, dynamic>> get messages => _controller.stream;

  /// Pone en hora la app antes de nada: la sala va con el reloj del Hub.
  Future<void> open() async {
    _take(await _post([_ping()]));
    FluxerDirect.instance.listenRoom(_roomId, onMessage: onDirect, onReady: () => unawaited(_sync()));
    _poll = Timer.periodic(pollEvery, (_) {
      if (!FluxerDirect.instance.hearsRoom(_roomId)) unawaited(_sync());
    });
  }

  static Map<String, Object?> _ping() => {'type': 'ping', 'client_sent_at': DateTime.now().toUtc().toIso8601String()};

  Future<GroupJson> _post(List<Map<String, Object?>> messages) => FluxerGroup.send('POST', '/rooms/$_roomId/messages', {'messages': messages});

  void _add(Map<String, dynamic> message) {
    if (!_closed) _controller.add(message);
  }

  /// La respuesta a algo que ha mandado o pedido esta app: cómo está la sala.
  void _take(GroupJson reply, {bool whole = false}) {
    if (_closed) return;
    for (final m in reply['messages'] as List? ?? const []) {
      if (asJsonMap(m) case final message?) _add(message);
    }
    final room = asJsonMap(reply['room']);
    final seq = (reply['seq'] as num?)?.toInt() ?? 0;
    if (room != null) {
      _self = room['self_member_id'] as String?;
      _attached = room['attached_session_id'] as String?;
      _snapshot(room);
    }
    final command = asJsonMap(reply['command']);
    // Sin quién la dio: el aviso ya ha salido o es de hace rato.
    if (command != null) _give({...command, 'by_display_name': null}, seq);
    if (reply['closed'] == true) _add({'type': 'room_closed', 'reason': 'closed'});
    if (whole) {
      if (seq > _seq) _seq = seq;
    } else if (seq > _seq) {
      // Los avisos de eso vienen de camino; si no llegan, se dan por perdidos.
      _gap?.cancel();
      _gap = Timer(const Duration(seconds: 2), () {
        if (seq > _seq) _seq = seq;
      });
    }
  }

  void _snapshot(Map<String, dynamic> json) {
    _backend.read(json);
    _inSync = [...?json['members'] as List?].any((m) => m is Map && m['profile_id'] == _self && m['status'] == 'in_sync');
    _add({'type': 'snapshot', 'room': json});
  }

  void _give(Map<String, dynamic> command, int seq) {
    if (command['command_id'] == _command || seq < _commandSeq) return;
    _command = command['command_id'] as String?;
    _commandSeq = seq;
    _add({'type': 'transport_command', 'command': command});
  }

  @visibleForTesting
  void onDirect(Map<String, dynamic> body) {
    if (_closed) return;
    final seq = (body['seq'] as num?)?.toInt();
    if (seq != null) {
      // Uno que ya venía en la respuesta a esta app: solo faltaban sus avisos.
      if (seq <= _seq) return;
      if (_seq > 0 && seq > _seq + 1) unawaited(_sync());
      _seq = seq;
    }
    for (final raw in body['messages'] as List? ?? const []) {
      final message = asJsonMap(raw);
      if (message == null) continue;
      switch (message['type']) {
        case 'snapshot':
          if (asJsonMap(message['room']) case final room?) _snapshot(_mine(room));
        case 'transport_command':
          if (asJsonMap(message['command']) case final command?) _give(command, seq ?? _commandSeq);
        case 'removed':
          if (message['member_id'] == _self) _add({'type': 'removed', 'reason': 'removed'});
        default:
          _add(message);
      }
    }
  }

  /// La sala que va para todos, con lo de esta app.
  Map<String, dynamic> _mine(Map<String, dynamic> room) {
    final host = room['host_member_id'] == _self;
    return {
      ...room,
      'self_member_id': _self,
      'self_role': host ? 'host' : 'guest',
      'self_can_control_transport': host || room['guest_control_policy'] != 'host_only',
      'attached_session_id': room['phase'] == 'playing' && room['playback_state'] != 'idle' ? _attached : null,
      'members': [
        for (final m in room['members'] as List? ?? const [])
          if (asJsonMap(m) case final member?) {...member, 'is_self': member['profile_id'] == _self},
      ],
    };
  }

  Future<void> _sync() async {
    if (_syncing || _closed) return;
    _syncing = true;
    try {
      _take(await FluxerGroup.send('GET', '/rooms/$_roomId'), whole: true);
      _failures = 0;
    } catch (e) {
      _failed(e);
    } finally {
      _syncing = false;
    }
  }

  @override
  bool send(Map<String, Object?> message) {
    if (_closed) return false;
    if (message['type'] == 'attach_session') _attached = null;
    if (message['type'] == 'state_report') {
      if (!_worthSending(message)) return true;
      _outbox.removeWhere((m) => m['type'] == 'state_report');
    }
    _outbox.add(message);
    if (!_flushing) unawaited(_flush());
    return true;
  }

  /// El motor cuenta cómo va cada dos segundos; al Hub le basta con saberlo al
  /// cambiar algo y cada diez, o enseguida mientras no vaya a la par.
  bool _worthSending(Map<String, Object?> m) {
    final report = [m['session_id'], m['status'], m['is_paused'], m['command_id'], m['is_ready']];
    final now = DateTime.now();
    final last = _lastReport;
    final changed = last == null || Iterable<int>.generate(report.length).any((i) => report[i] != last[i]);
    if (!changed && now.difference(_reportedAt) < (m['is_ready'] == true || !_inSync ? _readyEvery : _reportEvery)) return false;
    _lastReport = report;
    _reportedAt = now;
    return true;
  }

  Future<void> _flush() async {
    _flushing = true;
    try {
      while (_outbox.isNotEmpty && !_closed) {
        final batch = [..._outbox];
        _outbox.clear();
        try {
          _take(await _post(batch));
          _failures = 0;
        } catch (e) {
          _lastReport = null;
          _failed(e);
        }
      }
    } finally {
      _flushing = false;
    }
  }

  void _failed(Object error) {
    if (_closed) return;
    final status = error is DioException ? error.response?.statusCode : null;
    if (status == 404) {
      _add({'type': 'room_closed', 'reason': 'closed'});
      unawaited(_finish());
    } else if (status == 403 || status == 401) {
      _add({'type': 'removed', 'reason': 'removed'});
      unawaited(_finish());
    } else if (status != 429 && ++_failures >= 3) {
      // Sin Hub, cada uno sigue viendo lo suyo; el motor vuelve a intentarlo.
      unawaited(_finish());
    }
  }

  Future<void> _finish() async {
    if (_closed) return;
    _closed = true;
    _poll?.cancel();
    _gap?.cancel();
    _outbox.clear();
    FluxerDirect.instance.leaveRoom(_roomId);
    await _controller.close();
  }

  @override
  Future<void> close() => _finish();
}
