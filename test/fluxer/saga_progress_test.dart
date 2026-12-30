import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/fluxer/sagas/fluxer_saga_progress.dart';
import 'package:server_core/server_core.dart';

class _Client extends Mock implements MediaServerClient {}

class _Items extends Mock implements ItemsApi {}

void main() {
  MediaServerClient client(List<Map<String, dynamic>>? watched) {
    final client = _Client();
    final items = _Items();
    when(() => client.itemsApi).thenReturn(items);
    when(() => items.getItems(
          includeItemTypes: any(named: 'includeItemTypes'),
          recursive: any(named: 'recursive'),
          filters: any(named: 'filters'),
          fields: any(named: 'fields'),
          enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
        )).thenAnswer((_) async => watched == null ? throw Exception('sin red') : {'Items': watched});
    return client;
  }

  test('lo visto de cada saga, sumando los servidores', () async {
    final progress = (await FluxerSagaProgress.load([
      client([
        {'Type': 'Movie', 'ProviderIds': {'Tmdb': '603'}},
        {'Type': 'Movie', 'ProviderIds': {'Imdb': 'tt1'}},
      ]),
      client([
        {'Type': 'Series', 'ProviderIds': {'tmdb': '604'}},
        {'Type': 'Movie'},
      ]),
    ]))!;
    expect(progress.percentOf({'FluxerSagaKeys': ['movie:603', 'movie:604']}), 50);
    expect(progress.percentOf({'FluxerSagaKeys': ['movie:603', 'series:604']}), 100);
    expect(progress.percentOf({'FluxerSagaKeys': ['movie:1']}), 0);
    // Con un Hub que aún no lo manda, sin barra.
    expect(progress.percentOf({'FluxerSagaKeys': null}), isNull);
    expect(progress.percentOf({}), isNull);
  });

  test('si un servidor no responde, no se inventa', () async {
    expect(await FluxerSagaProgress.load([client(const []), client(null)]), isNull);
  });
}
