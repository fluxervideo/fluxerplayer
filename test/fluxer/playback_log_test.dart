import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/hub/fluxer_playback_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _step = Duration(milliseconds: 500);

/// Un reproductor de mentira que avanza de medio en medio segundo.
class _Player {
  final meter = FluxerPlaybackMeter();
  Duration position = Duration.zero;

  void run(double seconds, {bool buffering = false, bool paused = false, bool starting = false, int ahead = 40, int? bits = 8000000}) {
    for (var i = 0; i < seconds * 2; i++) {
      final playing = !buffering && !paused && !starting;
      if (playing) position += _step;
      meter.tick(_step, FluxerPlayerMoment(
        position: position,
        duration: const Duration(hours: 2),
        bufferAhead: Duration(seconds: ahead),
        playing: playing,
        paused: paused,
        buffering: buffering,
        starting: starting,
        bitsPerSecond: bits,
      ));
    }
  }
}

class _Hub implements HttpClientAdapter {
  int status = 200;
  final bodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    bodies.add((o.data as Map).cast<String, dynamic>());
    return ResponseBody.fromString('{"ok":true}', status, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cuenta las paradas a cargar, con cuándo y cuánto', () {
    final p = _Player()
      ..run(3, starting: true)
      ..run(60)
      ..run(8, buffering: true, ahead: 0)
      ..run(60);
    final r = p.meter.result();
    expect(r['stall_count'], 1);
    expect(r['stall_ms'], 8000);
    expect(r['stalls'], [[63, 8000]]);
    expect(r['start_ms'], inInclusiveRange(3000, 4500));
    expect(r['watched_s'], inInclusiveRange(118, 120));
    expect(p.meter.worthSending, isTrue);
  });

  test('saltar, pausar o cambiar de pista no es un corte', () {
    final p = _Player()..run(60);
    p.position += const Duration(minutes: 10);
    p
      ..run(5, buffering: true)
      ..run(20)
      ..run(30, paused: true)
      ..run(4, starting: true, buffering: true)
      ..run(20);
    final r = p.meter.result();
    expect(r['stall_count'], 0);
    expect(r['paused_s'], 30);
  });

  test('un salto que se ve después de empezar a cargar tampoco', () {
    final p = _Player()..run(60);
    p.run(1, buffering: true);
    p.position += const Duration(minutes: 10);
    p
      ..run(5, buffering: true)
      ..run(20);
    expect(p.meter.result()['stall_count'], 0);
  });

  test('una muestra cada 30 segundos, con velocidad y precarga', () {
    final p = _Player()..run(61, ahead: 25);
    final samples = p.meter.result()['samples'] as List;
    expect(samples, hasLength(2));
    expect(samples.first[1], 8.0);
    expect(samples.first[2], 25);
    final sin = _Player()..run(31, bits: null);
    expect(((sin.meter.result()['samples'] as List).first as List)[1], isNull);
  });

  test('en un vídeo muy largo no crece sin fin', () {
    final p = _Player()..run(3600 * 9);
    expect((p.meter.result()['samples'] as List).length, lessThan(480));
  });

  test('salir en plena parada la cuenta; si no arranca, se manda', () {
    final p = _Player()
      ..run(10)
      ..run(20, buffering: true);
    expect(p.meter.result()['stall_ms'], 20000);
    final never = _Player()..run(15, starting: true);
    expect(never.meter.started, isFalse);
    expect(never.meter.worthSending, isTrue);
    expect(never.meter.result().containsKey('start_ms'), isFalse);
    expect((_Player()..run(20)).meter.worthSending, isFalse);
  });

  group('envío', () {
    late _Hub hub;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({'fluxer_hub_app_token:s:u': 't'});
      FluxerHubClient.instance.forgetCachedTokens();
      FluxerHubClient.instance.debugAdapter = hub = _Hub();
    });

    test('se manda una vez, con la hora del envío', () async {
      await FluxerPlaybackOutbox.add({'owner': 's:u', 'ref': 'a'});
      await FluxerPlaybackOutbox.flush();
      expect(hub.bodies, hasLength(1));
      expect(hub.bodies.single['ref'], 'a');
      expect(hub.bodies.single['sent_at'], isNotNull);
      expect(hub.bodies.single.containsKey('owner'), isFalse);
    });

    test('si el Hub no contesta, se guarda y sale la próxima vez', () async {
      hub.status = 503;
      await FluxerPlaybackOutbox.add({'owner': 's:u', 'ref': 'a'});
      hub
        ..status = 200
        ..bodies.clear();
      await FluxerPlaybackOutbox.start();
      expect(hub.bodies.single['ref'], 'a');
    });

    test('la que quedó a medias al cerrarse la app se manda al abrirla', () async {
      await FluxerPlaybackOutbox.keep({'owner': 's:u', 'ref': 'b'});
      await FluxerPlaybackOutbox.start();
      expect(hub.bodies.single['ref'], 'b');
      expect((await SharedPreferences.getInstance()).getString('fluxer_open_playback'), isNull);
      expect(jsonEncode(hub.bodies.single), isNot(contains('owner')));
    });
  });
}
