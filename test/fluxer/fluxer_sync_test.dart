import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/fluxer_sync.dart';

void main() {
  test('the profile goes up whole', () {
    final profile = {'visualTheme': 'x', 'homeRowsStyle': 'carousel'};
    expect(fluxerFilterProfile(profile), profile);
  });

  test('only settings read from the Hub are applied', () {
    expect(fluxerIsFromHub({'homeRowsStyle': 'carousel'}), isFalse);
    expect(fluxerIsFromHub({'homeRowsStyle': 'carousel', '__fluxerHub': true}), isTrue);
  });
}
