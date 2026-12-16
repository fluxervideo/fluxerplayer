import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Conecta a un puerto cerrado, como FluxerDirect, y devuelve lo que se escapa
/// de la zona y si el stream avisó del fallo.
Future<(List<Object>, bool)> _connect({required bool ignoreReady}) async {
  final escaped = <Object>[];
  var retried = false;
  await runZonedGuarded(() async {
    final channel = WebSocketChannel.connect(Uri.parse('ws://127.0.0.1:1/app'));
    if (ignoreReady) channel.ready.ignore();
    channel.stream.listen((_) {}, onError: (_) => retried = true, cancelOnError: true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }, (e, _) => escaped.add(e));
  return (escaped, retried);
}

void main() {
  test('sin atender ready, el corte sale como error de la app', () async {
    final (escaped, retried) = await _connect(ignoreReady: false);
    expect(escaped, isNotEmpty);
    expect(retried, isTrue);
  });

  test('atendido, solo avisa el stream y se reintenta', () async {
    final (escaped, retried) = await _connect(ignoreReady: true);
    expect(escaped, isEmpty);
    expect(retried, isTrue);
  });
}
