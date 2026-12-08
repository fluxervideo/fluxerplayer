// FluxerPlayer: Copias que son el mismo archivo visto desde dos servidores (el
// de la cuenta y un acompañante). Se queda la del acompañante.

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import 'fluxer_companions.dart';
import 'fluxer_direct_paths.dart';

class FluxerSameFile {
  FluxerSameFile._();

  /// [items] sin las copias repetidas. Hace falta haber pedido `Path`.
  static List<AggregatedItem> drop(List<AggregatedItem> items) {
    if (items.length < 2) return items;
    final keep = keptIndexes(items, [for (final item in items) item.rawData]);
    return keep.length == items.length ? items : [for (final i in keep) items[i]];
  }

  /// Los índices de [items] que se quedan, según sus datos en [details].
  static List<int> keptIndexes(List<AggregatedItem> items, List<Map<String, dynamic>?> details) {
    final companions = FluxerCompanions.serverIds;
    final factory = GetIt.instance.isRegistered<MediaServerClientFactory>()
        ? GetIt.instance<MediaServerClientFactory>()
        : null;
    return keptAmong(
      details,
      isCompanion: (i) => companions.contains(items[i].serverId),
      isDirect: (i, path) {
        final baseUrl = factory?.getClientIfExists(items[i].serverId)?.baseUrl;
        return baseUrl != null && FluxerDirectPaths.urlFor(baseUrl, path) != null;
      },
    );
  }

  @visibleForTesting
  static List<int> keptAmong(
    List<Map<String, dynamic>?> details, {
    required bool Function(int index) isCompanion,
    required bool Function(int index, String path) isDirect,
  }) {
    final names = <String>{};
    final folders = <String>{};
    final tails = <String>{};
    final sizes = <int>{};
    for (var i = 0; i < details.length; i++) {
      if (!isCompanion(i)) continue;
      for (final source in _sources(details[i])) {
        if (_size(source) case final size?) sizes.add(size);
      }
      for (final path in _paths(details[i])) {
        final parts = _parts(path);
        names.add(parts.last);
        folders.addAll(parts);
        if (_tail(parts) case final tail?) tails.add(tail);
      }
    }
    final all = [for (var i = 0; i < details.length; i++) i];
    if (names.isEmpty && sizes.isEmpty) return all;

    bool repeated(int i) {
      final raw = details[i];
      if (raw == null || isCompanion(i)) return false;
      final own = _ownPath(raw);
      final size = _ownSize(raw, own);
      if (size != null && sizes.contains(size)) return true;
      if (own == null) return false;
      final parts = _parts(own);
      if (isDirect(i, own)) {
        if (names.contains(parts.last)) return true;
        // La serie entera en un servidor y el episodio suelto en el otro.
        if (raw['Type'] == 'Series' && folders.contains(parts.last)) return true;
      }
      // Sin tamaños que comparar: la misma carpeta y el mismo archivo.
      return (size == null || sizes.isEmpty) && raw['Type'] != 'Series' && tails.contains(_tail(parts));
    }

    return [
      for (final i in all)
        if (!repeated(i)) i,
    ];
  }

  static Iterable<Map> _sources(Map<String, dynamic>? raw) =>
      (raw?['MediaSources'] as List? ?? const []).whereType<Map>();

  static int? _size(Map source) => switch (source['Size']) {
        final num size when size > 1000000 => size.toInt(),
        _ => null,
      };

  static Iterable<String> _paths(Map<String, dynamic>? raw) => {
        if (raw?['Path'] case final String path) path,
        for (final source in _sources(raw))
          if (source['Path'] case final String path) path,
      };

  // Con varias versiones, la primera no siempre es la de este título.
  static String? _ownPath(Map<String, dynamic> raw) => _paths(raw).firstOrNull;

  static int? _ownSize(Map<String, dynamic> raw, String? own) {
    final sources = _sources(raw).toList();
    final source = sources.where((s) => s['Path'] != null && s['Path'] == own).firstOrNull ??
        (sources.length == 1 ? sources.first : null);
    return source == null ? null : _size(source);
  }

  /// ¿Es [companion], de un acompañante, el mismo archivo que [own]?
  static bool matches(Map<String, dynamic> own, Map<String, dynamic> companion) {
    final path = own['Path'];
    if (path is! String) return false;
    return keptAmong(
      [own, companion],
      isCompanion: (i) => i == 1,
      isDirect: (_, path) => FluxerDirectPaths.isListed(path),
    ).length == 1;
  }

  static List<String> partsOf(String path) => _parts(path);

  /// «Uno» de `…/Uno (2011) [imdb=…].mkv`.
  static String titleOf(String path) =>
      path.split(RegExp(r'[/\\]')).last.split(RegExp(r' \(\d{4}\)| \[')).first.replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,4}$'), '').trim();

  static List<String> _parts(String path) =>
      path.toLowerCase().split(RegExp(r'[/\\]')).where((part) => part.isNotEmpty).toList();

  static String? _tail(List<String> parts) =>
      parts.length < 5 ? null : parts.sublist(parts.length - 4).join('/');
}
