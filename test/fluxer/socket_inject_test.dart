import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/services/socket_handler.dart';
import 'package:moonfin/data/services/websocket_message_parser.dart';
import 'package:server_core/server_core.dart';

void main() {
  test('an order from the Hub reaches the same listeners as the server ones', () async {
    final handler = SocketHandler();
    final got = <ServerWebSocketMessage>[];
    final sub = handler.events.listen(got.add);

    final message = WebSocketMessageParser.parseJson({
      'MessageType': 'Playstate',
      'Data': {'Command': 'Seek', 'SeekPositionTicks': 100},
    })!;
    handler.inject(message);
    await Future<void>.delayed(Duration.zero);

    expect(got.single, isA<PlaystateMessage>());
    expect((got.single as PlaystateMessage).seekPositionTicks, 100);
    await sub.cancel();
    handler.dispose();
  });
}
