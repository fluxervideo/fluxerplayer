import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/fluxer_hidden_videos.dart';

class _Server implements HttpClientAdapter {
  Object body = const {};
  final uris = <Uri>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    uris.add(options.uri);
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      'content-type': ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Server server;
  late Dio dio;
  late List<String> asked;
  final files = {'1': '/pelis/blank.mkv', '2': r'D:\pelis\Blank 2.mkv', '3': '/pelis/fluxer.mkv', '4': '/pelis/blank.mkv'};

  Map<String, Object> movie(String id, String name) => {'Id': id, 'Name': name, 'Type': 'Movie'};
  final collections = {'c1': ['1'], 'c2': ['1', '3'], 'c3': ['1', '4'], 'c4': <String>[]};

  setUp(() {
    asked = [];
    server = _Server();
    dio = Dio(BaseOptions(baseUrl: 'http://s'))
      ..httpClientAdapter = server
      ..interceptors.add(FluxerHiddenVideos((id) async {
        asked.add(id);
        return {'Id': id, 'Path': files[id]};
      }, children: (id) async => [
            for (final child in collections[id] ?? const <String>[]) movie(child, child == '4' ? 'Otra' : 'fluxer'),
          ]));
  });

  List<String> ids(dynamic list) => [for (final item in list as List) item['Id'] as String];

  test('only videos that meet both conditions are hidden', () async {
    server.body = {
      'Items': [movie('1', 'fluxer'), movie('2', 'Fluxer aviso'), movie('3', 'fluxer'), movie('4', 'Otra')],
      'TotalRecordCount': 40,
    };
    final data = (await dio.get('/Users/u/Items')).data;
    expect(ids(data['Items']), ['3', '4']);
    expect(data['TotalRecordCount'], 38);
    expect(asked, ['1', '2', '3']);
  });

  test('a «fluxer» collection is hidden only if everything in it is hidden', () async {
    Map<String, Object> box(String id, String name) => {'Id': id, 'Name': name, 'Type': 'BoxSet'};
    server.body = {
      'Items': [box('c1', 'FluxerPlayer'), box('c2', 'Fluxer'), box('c3', 'fluxer'), box('c4', 'fluxer'), box('c5', 'Otra')],
      'TotalRecordCount': 5,
    };
    final data = (await dio.get('/Users/u/Items')).data;
    expect(ids(data['Items']), ['c2', 'c3', 'c4', 'c5']);
    expect(data['TotalRecordCount'], 4);
  });

  test('collections and playlists are not listed as libraries', () async {
    Map<String, Object> view(String id, String type) => {'Id': id, 'Name': id, 'Type': 'CollectionFolder', 'CollectionType': type};
    server.body = {'Items': [view('pelis', 'movies'), view('colecciones', 'boxsets'), view('series', 'tvshows'), view('listas', 'playlists')], 'TotalRecordCount': 4};
    for (final path in ['/UserViews', '/Users/u/Views']) {
      final data = (await dio.get(path)).data;
      expect(ids(data['Items']), ['pelis', 'series']);
      expect(data['TotalRecordCount'], 2);
    }
    // En lo demás, una colección de verdad sí sale.
    server.body = {'Items': [view('colecciones', 'boxsets')]};
    expect(ids((await dio.get('/Users/u/Items')).data['Items']), ['colecciones']);
  });

  test('later pages ask the server to leave them out, keeping other exclusions', () async {
    server.body = {'Items': [movie('1', 'fluxer')], 'TotalRecordCount': 1};
    await dio.get('/Items');
    await dio.get('/Items', queryParameters: {'excludeItemIds': '9', 'StartIndex': 99});
    expect(server.uris.last.queryParameters, {'excludeItemIds': '9,1', 'StartIndex': '99'});
    await dio.get('/Items/5');
    expect(server.uris.last.queryParameters, isEmpty);
    expect(asked, ['1']);
  });

  test('latest, recommendations and search are cleaned too', () async {
    server.body = [movie('1', 'fluxer'), movie('4', 'Otra')];
    expect(ids((await dio.get('/Items/Latest')).data), ['4']);
    server.body = [
      {'Items': [movie('1', 'fluxer'), movie('4', 'Otra')]},
    ];
    expect(ids((await dio.get('/Movies/Recommendations')).data[0]['Items']), ['4']);
    server.body = {
      'SearchHints': [
        {'ItemId': '1', 'Name': 'fluxer', 'Type': 'Movie'},
      ],
      'TotalRecordCount': 1,
    };
    expect((await dio.get('/Search/Hints')).data['SearchHints'], isEmpty);
  });

  test('a failed check shows the list and is tried again', () async {
    var fail = true;
    dio.interceptors
      ..clear()
      ..add(FluxerHiddenVideos((id) async => fail ? throw Exception() : {'Path': files[id]}));
    server.body = [movie('1', 'fluxer')];
    expect((await dio.get('/Items/Latest')).data, hasLength(1));
    fail = false;
    expect((await dio.get('/Items/Latest')).data, isEmpty);
  });
}
