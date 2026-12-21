import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/hub/fluxer_companions.dart';

/// Responde con [status] y apunta la última petición.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, {this.fail = false});
  final int status;
  final bool fail;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    if (fail) throw DioException.connectionError(requestOptions: options, reason: 'sin red');
    return ResponseBody.fromString(jsonEncode({}), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  // Cada usuario de Fluxer solo tiene sus acompañantes: la fusión de
  // servidores no junta los de otro usuario guardado en el aparato.
  final data = <String, dynamic>{
    'amber:main': {'at': 0, 'accounts': ['negrite:main-negrite']},
    'amber:kids': {'at': 0, 'accounts': <String>[]},
  };

  test('el acompañante es el del propio usuario', () {
    expect(FluxerCompanions.companionUserIn(data, 'amber:main', 'negrite'), 'main-negrite');
  });

  test('otro usuario sin acompañante en ese servidor no coge el de nadie', () {
    expect(FluxerCompanions.companionUserIn(data, 'amber:kids', 'negrite'), isNull);
    expect(FluxerCompanions.companionUserIn(data, 'otro:cliente', 'negrite'), isNull);
  });

  test('un servidor que no es acompañante suyo no se junta', () {
    expect(FluxerCompanions.companionUserIn(data, 'amber:main', 'servidor-de-otro'), isNull);
  });

  group('comprobar la sesión guardada sin pedir otra', () {
    Dio dioWith(_FakeAdapter adapter) =>
        Dio(BaseOptions(validateStatus: (_) => true))..httpClientAdapter = adapter;

    test('pide el propio usuario con las cabeceras de Jellyfin y de Emby', () async {
      final adapter = _FakeAdapter(200);
      final status = await FluxerCompanions.sessionStatus(dioWith(adapter), 'https://negritej.fluxer.video/', 'u1', 'tok');
      expect(status, 200);
      expect(adapter.last!.uri.toString(), 'https://negritej.fluxer.video/Users/u1');
      expect(adapter.last!.headers['Authorization'], 'MediaBrowser Token="tok"');
      expect(adapter.last!.headers['X-Emby-Token'], 'tok');
      expect(FluxerCompanions.sessionRejected(status), isFalse);
    });

    test('401 o 403: la sesión ya no vale y hay que pedir otra', () async {
      for (final code in [401, 403]) {
        final status = await FluxerCompanions.sessionStatus(dioWith(_FakeAdapter(code)), 'https://x', 'u', 't');
        expect(FluxerCompanions.sessionRejected(status), isTrue);
      }
    });

    test('sin red o servidor caído no cuenta como sesión rechazada', () async {
      final status = await FluxerCompanions.sessionStatus(dioWith(_FakeAdapter(0, fail: true)), 'https://x', 'u', 't');
      expect(status, isNull);
      expect(FluxerCompanions.sessionRejected(status), isFalse);
      expect(FluxerCompanions.sessionRejected(500), isFalse);
    });
  });
}
