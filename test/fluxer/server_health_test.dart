import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/hub/fluxer_server_health.dart';

void main() {
  tearDown(FluxerServerHealth.reset);

  test('un servidor que no contesta queda apartado; el activo nunca', () {
    FluxerServerHealth.markDown('tercero', 'http://127.0.0.1:1', activeServerId: 'principal');
    FluxerServerHealth.markDown('principal', 'http://127.0.0.1:1', activeServerId: 'principal');
    expect(FluxerServerHealth.isDown('tercero'), isTrue);
    expect(FluxerServerHealth.isDown('principal'), isFalse);
  });

  test('al arrancar: los que contestan, listos; los que no, apartados', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => r.response
      ..statusCode = 401
      ..close());
    final gateway = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    gateway.listen((r) => r.response
      ..statusCode = 502
      ..close());
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = closed.port;
    await closed.close();

    await FluxerServerHealth.checkAtStartup([
      (id: 'principal', name: 'Principal', address: 'http://127.0.0.1:${server.port}'),
      (id: 'segundo', name: 'segundo', address: 'http://127.0.0.1:${server.port}/'),
      (id: 'tercero', name: 'Tercero', address: 'http://127.0.0.1:$deadPort'),
      (id: 'cuarto', name: 'Cuarto', address: 'http://127.0.0.1:${gateway.port}'),
    ], activeServerId: 'principal');
    await server.close(force: true);
    await gateway.close(force: true);

    final states = {for (final s in FluxerServerHealth.startup.value) s.id: s.state};
    expect(states, {
      'principal': FluxerServerState.ready,
      'segundo': FluxerServerState.ready,
      'tercero': FluxerServerState.down,
      'cuarto': FluxerServerState.down,
    });
    expect(FluxerServerHealth.isDown('tercero'), isTrue);
    expect(FluxerServerHealth.isDown('segundo'), isFalse);
  });
}
