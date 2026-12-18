// FluxerPlayer: no enseña los vídeos con un aviso para otras aplicaciones, los
// que cumplen a la vez dos cosas: se llaman «fluxer…» y su archivo es
// «blank….mkv». Se quitan de las respuestas del servidor, así que no salen en
// ninguna pantalla. Una colección «fluxer…» con solo vídeos de esos, tampoco.
// Y en la lista de bibliotecas no salen colecciones ni listas de reproducción,
// que no son bibliotecas.

import 'package:dio/dio.dart';

class FluxerHiddenVideos extends Interceptor {
  FluxerHiddenVideos(this._getItem, {this.children});

  /// La ficha completa: las listas no siempre traen el archivo.
  final Future<Map<String, dynamic>> Function(String id) _getItem;

  /// Lo que hay dentro de una colección.
  final Future<List<Object?>> Function(String id)? children;

  final _hidden = <String>{};
  final _checks = <String, Future<bool>>{};

  static final _file = RegExp(r'^blank.*\.mkv$', caseSensitive: false);
  static final _itemsPath = RegExp(r'/Items/?$', caseSensitive: false);
  static final _viewsPath = RegExp(r'/(User)?Views/?$', caseSensitive: false);
  static const _types = {'Movie', 'Video', 'Episode', 'MusicVideo', 'Trailer'};

  static bool _named(Map item) => '${item['Name'] ?? ''}'.trim().toLowerCase().startsWith('fluxer');

  static bool _video(Map item) => _types.contains(item['Type']) || item['MediaType'] == 'Video';

  static bool _collection(Map item) => item['Type'] == 'BoxSet';

  /// Null si [item] no trae el archivo.
  static bool? _blankFile(Map item) {
    final sources = item['MediaSources'];
    final paths = [
      item['Path'],
      if (sources is List)
        for (final source in sources)
          if (source is Map) source['Path'],
    ].whereType<String>().where((path) => path.isNotEmpty);
    if (paths.isEmpty) return null;
    return paths.any((path) => _file.hasMatch(path.split(RegExp(r'[/\\]')).last));
  }

  /// Los ya conocidos los quita el propio servidor: así las páginas de una
  /// biblioteca y su total siguen cuadrando.
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_hidden.isNotEmpty && options.method == 'GET' && _itemsPath.hasMatch(options.uri.path)) {
      final query = options.queryParameters;
      final key = query.keys.firstWhere((k) => k.toLowerCase() == 'excludeitemids', orElse: () => 'ExcludeItemIds');
      final before = query[key];
      options.queryParameters = {
        ...query,
        key: {
          if (before is Iterable) ...before.map((id) => '$id') else if (before != null) ...'$before'.split(','),
          ..._hidden,
        }.join(','),
      };
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(Response response, ResponseInterceptorHandler handler) async {
    if (response.requestOptions.method == 'GET') {
      try {
        final data = response.data;
        if (_viewsPath.hasMatch(response.requestOptions.uri.path) && data is Map && data['Items'] is List) {
          final list = data['Items'] as List;
          final before = list.length;
          list.removeWhere((view) => view is Map && const {'boxsets', 'playlists'}.contains('${view['CollectionType'] ?? ''}'.toLowerCase()));
          final total = data['TotalRecordCount'];
          if (total is int && total >= before - list.length) data['TotalRecordCount'] = total - (before - list.length);
        }
        await _clean(data);
      } catch (_) {
        // Nunca deja sin respuesta a la pantalla.
      }
    }
    handler.next(response);
  }

  Future<void> _clean(Object? data) async {
    if (data is List) {
      await _cleanList(data);
      // Recomendaciones: una lista de grupos, cada uno con sus títulos.
      for (final group in data) {
        if (group is Map && group['Items'] is List) await _clean(group);
      }
    } else if (data is Map) {
      for (final key in const ['Items', 'SearchHints']) {
        final list = data[key];
        if (list is! List) continue;
        final removed = await _cleanList(list);
        final total = data['TotalRecordCount'];
        if (removed > 0 && total is int && total >= removed) data['TotalRecordCount'] = total - removed;
      }
    }
  }

  Future<int> _cleanList(List list) async {
    final hide = <Object>{};
    for (final item in List.of(list)) {
      if (item is Map && _named(item) && (_video(item) || _collection(item)) && await _isHidden(item)) hide.add(item['Id'] ?? item['ItemId']);
    }
    if (hide.isEmpty) return 0;
    final before = list.length;
    list.removeWhere((item) => item is Map && hide.contains(item['Id'] ?? item['ItemId']));
    return before - list.length;
  }

  Future<bool> _isHidden(Map item) async {
    final id = (item['Id'] ?? item['ItemId'])?.toString();
    if (id == null || id.isEmpty) return false;
    if (_hidden.contains(id)) return true;
    final hidden = _collection(item) ? await (_checks[id] ??= _checkCollection(id)) : _blankFile(item) ?? await (_checks[id] ??= _check(id));
    if (hidden) _hidden.add(id);
    return hidden;
  }

  /// Oculta si tiene algo y todo es de lo que se oculta.
  Future<bool> _checkCollection(String id) async {
    final children = this.children;
    if (children == null) return false;
    try {
      final items = (await children(id)).whereType<Map>().toList();
      if (items.isEmpty) return false;
      for (final item in items) {
        if (!_named(item) || !_video(item) || !await _isHidden(item)) return false;
      }
      return true;
    } catch (_) {
      _checks.remove(id)?.ignore();
      return false;
    }
  }

  Future<bool> _check(String id) async {
    try {
      return _blankFile(await _getItem(id)) ?? false;
    } catch (_) {
      _checks.remove(id)?.ignore(); // Se vuelve a mirar la próxima vez.
      return false;
    }
  }
}
