import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/hub/fluxer_events.dart';

void main() {
  test('las claves no van al Hub', () {
    expect(
      FluxerEvents.hide('GET https://emby.x/Items/1/Images/Primary?api_key=abc123&maxWidth=300 failed'),
      'GET https://emby.x/Items/1/Images/Primary?api_key=***&maxWidth=300 failed',
    );
    expect(FluxerEvents.hide('X-Emby-Token: abc123'), 'X-Emby-Token: ***');
    expect(FluxerEvents.hide('Authorization: Bearer abc.def'), 'Authorization: ***');
    expect(FluxerEvents.hide('MediaBrowser Client="FluxerPlayer", Token="abc123"'), 'MediaBrowser Client="FluxerPlayer", Token="***"');
    expect(FluxerEvents.hide('SocketException: Connection refused (OS Error)'), 'SocketException: Connection refused (OS Error)');
  });
}
