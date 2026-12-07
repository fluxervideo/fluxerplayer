import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/preference/preference_constants.dart';
import 'package:moonfin/ui/screens/home/home_row_card_image.dart';
import 'package:server_core/server_core.dart' show ImageApi;

class _Images implements ImageApi {
  @override
  String getPrimaryImageUrl(String itemId, {int? maxWidth, int? maxHeight, String? tag}) => 'server/$itemId';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  String? url(Map<String, dynamic> extra) => resolveRowImageUrl(
        AggregatedItem(id: '1', serverId: 's', rawData: {
          'Id': '1',
          'Type': 'Movie',
          'ImageTags': {'Primary': 't'},
          ...extra,
        }),
        _Images(),
        200,
        ImageType.poster,
        false,
        1,
      );

  test('la saga sale con la portada elegida en el Hub; sin ella, la de su película', () {
    expect(url({'FluxerSaga': true, 'FluxerSagaPoster': 'https://image.tmdb.org/t/p/w500/b.jpg'}),
        'https://image.tmdb.org/t/p/w500/b.jpg');
    expect(url({'FluxerSaga': true}), 'server/1');
  });
}
