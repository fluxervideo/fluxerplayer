import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/fluxer/hub/fluxer_media_bar.dart';
import 'package:server_core/server_core.dart';

class _Client extends Mock implements MediaServerClient {}

class _Items extends Mock implements ItemsApi {}

_Client server(String url, Map<String, Object>? items) {
  final client = _Client();
  final api = _Items();
  when(() => client.baseUrl).thenReturn(url);
  when(() => client.itemsApi).thenReturn(api);
  when(
    () => api.getItems(
      ids: any(named: 'ids'),
      fields: any(named: 'fields'),
      enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
      enableImageTypes: any(named: 'enableImageTypes'),
    ),
  ).thenAnswer((_) async {
    if (items == null) throw Exception('caído');
    return {
      'Items': [
        for (final MapEntry(:key, :value) in items.entries) <String, dynamic>{'Id': key, 'BackdropImageTags': value},
      ],
    };
  });
  return client;
}

Map<String, dynamic> copy(String url, String id) => {'server_url': url, 'item_id': id};

void main() {
  final data = {
    'ids': ['a1', 'a3'],
    'items': [
      {'items': [copy('https://b.example', 'b1')]},
      {'items': [copy('https://a.example/', 'a1'), copy('https://b.example', 'b2')]},
      {'items': [copy('https://sin-sesion.example', 'x')]},
      {'items': [copy('https://a.example', 'a3')]},
    ],
  };

  Future<List<String>> titles(_Client a, _Client b, Map<String, dynamic> data) async {
    final refs = fluxerTrendingRefs(data, a, (url) => url == 'https://b.example' ? b : null);
    final items = await fluxerTrendingItemsOf(refs, a, fields: '', maxItems: 40);
    return [for (final it in items) '${fluxerMediaBarOwner(it) == a ? 'a' : 'b'}:${it['Id']}'];
  }

  final okA = {'a3': ['t'], 'a1': ['t']};

  test('junta los servidores en el orden del Hub, cada título con el suyo', () async {
    final a = server('https://a.example', okA);
    expect(await titles(a, server('https://b.example', {'b1': ['t']}), data), ['b:b1', 'a:a1', 'a:a3']);
  });

  test('un acompañante caído o un título sin fondo no dejan la barra vacía', () async {
    final a = server('https://a.example', {'a1': ['t'], 'a3': <String>[]});
    expect(await titles(a, server('https://b.example', null), data), ['a:a1']);
  });

  test('si falla el servidor de la app, no hay lista nueva', () async {
    final b = server('https://b.example', {'b1': ['t']});
    await expectLater(titles(server('https://a.example', null), b, data), throwsException);
  });

  test('con un Hub que solo manda ids, como antes', () async {
    final a = server('https://a.example', okA);
    final b = server('https://b.example', {});
    expect(await titles(a, b, {'ids': ['a1', 'a3']}), ['a:a1', 'a:a3']);
    expect(await titles(a, b, {'ids': ['a3'], 'items': []}), ['a:a3']);
  });
}
