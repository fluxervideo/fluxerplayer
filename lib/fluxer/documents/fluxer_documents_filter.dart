// FluxerPlayer: filtro «Con PDF» de las bibliotecas. El Hub da la lista de
// películas y series con algún documento (por id de TMDb) y aquí se buscan en
// cada servidor, para pedir la biblioteca solo con esos ids.
//
// Enganches: el view model de la biblioteca (library_browse_view_model.dart)
// y la casilla de «Ordenar y filtrar» (library_browse_screen.dart).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:server_core/server_core.dart';

import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';

class FluxerDocumentsFilter {
  FluxerDocumentsFilter._();

  /// Casilla marcada o no, por biblioteca.
  static Preference<bool> preference(String libraryKey) => Preference(
    key: 'fluxer_library_documents_filter_$libraryKey',
    defaultValue: false,
  );

  /// Solo en servidores de Fluxer.
  static bool get available => FluxerServers.activeIsFluxer;

  static const _ttl = Duration(minutes: 10);
  static const _batch = 100;
  static const _indexPage = 1000;

  static ({DateTime at, Future<Set<String>> keys})? _titles;
  static final Map<String, ({DateTime at, Future<List<String>> ids})> _ids = {};

  /// Ids en [client] de las películas y series con PDF. Vacío si el Hub no
  /// responde o no hay ninguna.
  static Future<List<String>> itemIds(MediaServerClient client) {
    final scope = '${client.baseUrl}|${client.userId}';
    final held = _ids[scope];
    if (held != null && DateTime.now().difference(held.at) < _ttl) {
      return held.ids;
    }
    final ids = _read(client);
    _ids[scope] = (at: DateTime.now(), ids: ids);
    unawaited(
      ids.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_ids[scope]?.ids, ids)) _ids.remove(scope);
        },
      ),
    );
    return ids;
  }

  /// «Movie.123» / «Series.456» de lo que tiene PDF.
  static Future<Set<String>> _keys() {
    final held = _titles;
    if (held != null && DateTime.now().difference(held.at) < _ttl) {
      return held.keys;
    }
    Future<Set<String>> read() async {
      final data = await FluxerHubClient.instance.documentTitles().timeout(
        const Duration(seconds: 10),
      );
      if (data == null) throw StateError('Hub sin respuesta');
      return {
        for (final (field, type) in const [
          ('movie', 'Movie'),
          ('series', 'Series'),
        ])
          for (final id in (data[field] as List?) ?? const []) '$type.$id',
      };
    }

    final keys = read();
    _titles = (at: DateTime.now(), keys: keys);
    unawaited(
      keys.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_titles?.keys, keys)) _titles = null;
        },
      ),
    );
    return keys;
  }

  static Future<List<String>> _read(MediaServerClient client) async {
    final Set<String> wanted;
    try {
      wanted = await _keys();
    } catch (e) {
      debugPrint('[FluxerDocumentsFilter] Hub: $e');
      rethrow;
    }
    if (wanted.isEmpty) return const [];

    final found = <String>{};
    void take(List page) {
      for (final raw in page) {
        if (raw is! Map || raw['Id'] == null) continue;
        final key = _key(raw);
        if (key != null && wanted.contains(key)) {
          found.add(raw['Id'].toString());
        }
      }
    }

    if (client.serverType == ServerType.emby) {
      // Emby filtra por id de TMDb (sin el tipo).
      final tmdb = {for (final key in wanted) 'tmdb.${key.split('.').last}'}
          .toList();
      final pages = await Future.wait([
        for (var i = 0; i < tmdb.length; i += _batch)
          client.itemsApi.getItems(
            recursive: true,
            includeItemTypes: const ['Movie', 'Series'],
            collapseBoxSetItems: false,
            anyProviderIdEquals: tmdb.skip(i).take(_batch).join(','),
            fields: 'ProviderIds',
            imageTypeLimit: 0,
            limit: _batch * 4,
            enableTotalRecordCount: false,
          ),
      ]);
      for (final page in pages) {
        take(page['Items'] as List? ?? const []);
      }
    } else {
      // Jellyfin no hace caso a ese filtro: se lee toda la lista una vez.
      for (var start = 0; ; start += _indexPage) {
        final response = await client.itemsApi.getItems(
          recursive: true,
          includeItemTypes: const ['Movie', 'Series'],
          collapseBoxSetItems: false,
          fields: 'ProviderIds',
          imageTypeLimit: 0,
          startIndex: start,
          limit: _indexPage,
          enableTotalRecordCount: false,
        );
        final page = response['Items'] as List? ?? const [];
        take(page);
        if (page.length < _indexPage) break;
      }
    }
    return found.toList();
  }

  static String? _key(Map raw) {
    final type = raw['Type'];
    if (type != 'Movie' && type != 'Series') return null;
    if (raw['ProviderIds'] case final Map ids) {
      for (final MapEntry(:key, :value) in ids.entries) {
        if (key.toString().toLowerCase() == 'tmdb' &&
            value != null &&
            value.toString().isNotEmpty) {
          return '$type.$value';
        }
      }
    }
    return null;
  }
}
